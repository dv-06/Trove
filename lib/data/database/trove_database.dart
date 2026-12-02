import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../models/document.dart';
import '../storage/storage_paths.dart';

/// Opens and owns the SQLite database.
///
/// Schema version 1 is a single `documents` table. Binary content is never
/// stored here — only the file path — so the database stays small and quick to
/// back up or rebuild.
class TroveDatabase {
  TroveDatabase._(this._db);

  static const int schemaVersion = 1;
  static const String documentsTable = 'documents';

  final Database _db;

  Database get raw => _db;

  static Future<TroveDatabase> open({
    TroveStoragePaths? paths,
    String? overridePath,
    bool singleInstance = true,
  }) async {
    late final String databasePath;
    if (overridePath != null) {
      databasePath = overridePath;
    } else {
      final resolved = paths ?? await TroveStoragePaths.forApplication();
      await resolved.ensureDirectories();
      databasePath = resolved.databaseFile;
    }

    final db = await openDatabase(
      databasePath,
      version: schemaVersion,
      singleInstance: singleInstance,
      onConfigure: (db) async {
        // Foreign keys are off by default in SQLite; enable them explicitly so
        // the schema behaves the same in tests and at runtime.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $documentsTable (
            id TEXT PRIMARY KEY,
            name TEXT NOT NULL,
            file_path TEXT NOT NULL,
            category TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            page_count INTEGER NOT NULL DEFAULT 1,
            size_bytes INTEGER NOT NULL DEFAULT 0,
            source TEXT NOT NULL DEFAULT 'scanned',
            thumbnail_path TEXT
          )
        ''');
        // Indexes back the two list queries the UI runs constantly: "most
        // recent first" and "filter by category".
        await db.execute(
          'CREATE INDEX idx_documents_updated_at '
          'ON $documentsTable (updated_at DESC)',
        );
        await db.execute(
          'CREATE INDEX idx_documents_category ON $documentsTable (category)',
        );
      },
    );

    return TroveDatabase._(db);
  }

  Future<void> close() => _db.close();
}

/// Every metadata read and write TROVE performs.
class DocumentDao {
  DocumentDao(this._db);

  final TroveDatabase _db;

  Database get _raw => _db.raw;

  Future<void> insert(TroveDocument document) async {
    await _raw.insert(
      TroveDatabase.documentsTable,
      document.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> update(TroveDocument document) async {
    await _raw.update(
      TroveDatabase.documentsTable,
      document.toMap(),
      where: 'id = ?',
      whereArgs: <Object?>[document.id],
    );
  }

  Future<void> deleteById(String id) async {
    await _raw.delete(
      TroveDatabase.documentsTable,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
  }

  Future<void> deleteAll() async {
    await _raw.delete(TroveDatabase.documentsTable);
  }

  Future<TroveDocument?> findById(String id) async {
    final rows = await _raw.query(
      TroveDatabase.documentsTable,
      where: 'id = ?',
      whereArgs: <Object?>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TroveDocument.fromMap(rows.first);
  }

  /// Newest first. `limit` is used by the dashboard's Recent list.
  Future<List<TroveDocument>> list({int? limit, String? category}) async {
    final rows = await _raw.query(
      TroveDatabase.documentsTable,
      where: category == null ? null : 'category = ?',
      whereArgs: category == null ? null : <Object?>[category],
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(TroveDocument.fromMap).toList(growable: false);
  }

  /// Local search over the stored metadata: name, category, origin and page
  /// count. The pattern is escaped by the caller so `%` and `_` typed by the
  /// user match literally.
  Future<List<TroveDocument>> search({
    required String escapedPattern,
    String? category,
  }) async {
    final like = '%$escapedPattern%';
    final where = StringBuffer(
      "(name LIKE ? ESCAPE '\\' OR category LIKE ? ESCAPE '\\' "
      "OR source LIKE ? ESCAPE '\\' OR CAST(page_count AS TEXT) LIKE ? "
      "ESCAPE '\\')",
    );
    final args = <Object?>[like, like, like, like];
    if (category != null) {
      where.write(' AND category = ?');
      args.add(category);
    }
    final rows = await _raw.query(
      TroveDatabase.documentsTable,
      where: where.toString(),
      whereArgs: args,
      orderBy: 'updated_at DESC',
    );
    return rows.map(TroveDocument.fromMap).toList(growable: false);
  }

  Future<int> count() async {
    final result = await _raw.rawQuery(
      'SELECT COUNT(*) AS c FROM ${TroveDatabase.documentsTable}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> countBySource(DocumentSource source) async {
    final result = await _raw.rawQuery(
      'SELECT COUNT(*) AS c FROM ${TroveDatabase.documentsTable} '
      'WHERE source = ?',
      <Object?>[source.key],
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> totalPages() async {
    final result = await _raw.rawQuery(
      'SELECT SUM(page_count) AS s FROM ${TroveDatabase.documentsTable}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  Future<int> totalBytes() async {
    final result = await _raw.rawQuery(
      'SELECT SUM(size_bytes) AS s FROM ${TroveDatabase.documentsTable}',
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Category key → document count. Categories with no documents are absent.
  Future<Map<String, int>> countsByCategory() async {
    final rows = await _raw.rawQuery(
      'SELECT category, COUNT(*) AS c FROM ${TroveDatabase.documentsTable} '
      'GROUP BY category',
    );
    return <String, int>{
      for (final row in rows)
        (row['category'] as String? ?? 'others'): (row['c'] as int?) ?? 0,
    };
  }

  /// Paths of every stored PDF, used to find files that no longer exist.
  Future<List<String>> allFilePaths() async {
    final rows = await _raw.query(
      TroveDatabase.documentsTable,
      columns: <String>['file_path'],
    );
    return rows
        .map((row) => row['file_path'] as String? ?? '')
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
  }

  /// Looks up the document that owns [filePath]; used to detect duplicates when
  /// importing a file that is already in the library.
  Future<TroveDocument?> findByFileName(String fileName) async {
    final rows = await _raw.query(
      TroveDatabase.documentsTable,
      where: "file_path LIKE ? ESCAPE '\\'",
      whereArgs: <Object?>['%${fileName.replaceAll('%', '\\%')}'],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return TroveDocument.fromMap(rows.first);
  }

  static String fileNameOf(String filePath) => p.basename(filePath);
}
