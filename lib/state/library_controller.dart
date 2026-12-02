import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../core/formatting.dart';
import '../data/database/trove_database.dart';
import '../data/pdf/pdf_generator.dart';
import '../data/platform/image_tools.dart';
import 'package:path/path.dart' as p;
import '../data/platform/android_intents.dart';
import '../data/platform/pdf_preview.dart';
import '../data/storage/document_file_store.dart';
import '../data/storage/storage_paths.dart';
import '../models/document.dart';

enum LibraryStatus { idle, loading, ready, error }

/// The single source of truth for the document library.
///
/// Screens read documents, counts and errors from here and call the actions
/// below; nothing touches SQLite or the filesystem directly from the UI.
class LibraryController extends ChangeNotifier {
  LibraryController({
    TroveStoragePaths? paths,
    DocumentFileStore? fileStore,
  }) : _paths = paths,
       _fileStore = fileStore;

  TroveStoragePaths? _paths;
  DocumentFileStore? _fileStore;
  TroveDatabase? _database;
  DocumentDao? _dao;

  static const Uuid _uuid = Uuid();

  LibraryStatus _status = LibraryStatus.idle;
  String? _error;
  List<TroveDocument> _documents = const <TroveDocument>[];
  String _query = '';
  String? _categoryFilter;
  bool _isWorking = false;
  int _totalDocuments = 0;
  int _scannedDocuments = 0;
  int _importedDocuments = 0;
  int _totalPages = 0;
  int _documentBytes = 0;
  int _storageBytes = 0;
  Set<String> _missingFileIds = const <String>{};
  Map<String, int> _categoryCounts = const <String, int>{};

  LibraryStatus get status => _status;
  String? get error => _error;
  bool get isWorking => _isWorking;
  bool get isReady => _status == LibraryStatus.ready;
  String get query => _query;
  String? get categoryFilter => _categoryFilter;
  bool get isSearching => _query.trim().isNotEmpty;
  bool get isFiltered => isSearching || _categoryFilter != null;
  List<TroveDocument> get documents => _documents;
  int get totalDocuments => _totalDocuments;
  int get scannedDocuments => _scannedDocuments;
  int get importedDocuments => _importedDocuments;
  int get totalPages => _totalPages;
  int get documentBytes => _documentBytes;
  int get storageBytes => _storageBytes;
  int get missingFileCount => _missingFileIds.length;
  Map<String, int> get categoryCounts => _categoryCounts;
  Set<String> get missingFileIds => _missingFileIds;

  List<TroveDocument> get recentDocuments =>
      _documents.take(4).toList(growable: false);

  bool fileExists(TroveDocument document) =>
      !_missingFileIds.contains(document.id);

  Future<bool> _ensureOpen() async {
    if (_dao != null) return true;
    try {
      final paths = _paths ?? await TroveStoragePaths.forApplication();
      final store = _fileStore ?? DocumentFileStore(paths);
      await store.ensureReady();
      _paths = paths;
      _fileStore = store;
      _database = await TroveDatabase.open(paths: paths);
      _dao = DocumentDao(_database!);
      return true;
    } catch (error) {
      _error = 'Local storage could not be opened. $error';
      _status = LibraryStatus.error;
      notifyListeners();
      return false;
    }
  }

  /// Loads the library the first time a screen needs it.
  Future<void> initialize() async {
    if (_status == LibraryStatus.loading) return;
    await refresh();
  }

  Future<void> refresh() async {
    if (_status != LibraryStatus.ready) {
      _status = LibraryStatus.loading;
      _error = null;
      notifyListeners();
    }
    if (!await _ensureOpen()) return;
    try {
      await _reload();
      _status = LibraryStatus.ready;
      _error = null;
    } catch (error) {
      _status = LibraryStatus.error;
      _error = 'The document library could not be read. $error';
    }
    notifyListeners();
  }

  Future<void> _reload() async {
    final dao = _dao!;
    final query = _query.trim();
    _documents = query.isEmpty
        ? await dao.list(category: _categoryFilter)
        : await dao.search(
            escapedPattern: escapeLikePattern(query),
            category: _categoryFilter,
          );
    _totalDocuments = await dao.count();
    _scannedDocuments = await dao.countBySource(DocumentSource.scanned);
    _importedDocuments = await dao.countBySource(DocumentSource.imported);
    _totalPages = await dao.totalPages();
    _documentBytes = await dao.totalBytes();
    _categoryCounts = await dao.countsByCategory();
    _missingFileIds = await _findMissingFiles(_documents);
    _storageBytes = await _paths!.usedBytes();
  }

  /// A row whose file was deleted outside the app is still shown, but marked,
  /// so the user can remove the entry instead of seeing a broken tap.
  Future<Set<String>> _findMissingFiles(List<TroveDocument> documents) async {
    final missing = <String>{};
    for (final document in documents) {
      if (!await File(document.filePath).exists()) {
        missing.add(document.id);
      }
    }
    return missing;
  }

  Future<void> search(String value) async {
    if (_query == value) return;
    _query = value;
    if (_status != LibraryStatus.ready) {
      await refresh();
      return;
    }
    try {
      await _reload();
      notifyListeners();
    } catch (error) {
      _error = 'Search failed. $error';
      notifyListeners();
    }
  }

  Future<void> clearSearch() => search('');

  Future<void> filterByCategory(String? categoryKey) async {
    if (_categoryFilter == categoryKey) {
      _categoryFilter = null;
    } else {
      _categoryFilter = categoryKey;
    }
    if (_status != LibraryStatus.ready) {
      await refresh();
      return;
    }
    try {
      await _reload();
      notifyListeners();
    } catch (error) {
      _error = 'The category filter could not be applied. $error';
      notifyListeners();
    }
  }

  /// Commits a finished scan: builds the PDF and thumbnail on a background
  /// isolate, writes both files, then records the metadata row.
  Future<TroveDocument> createScannedDocument({
    required List<String> pageImagePaths,
    required String name,
    required String category,
  }) async {
    if (!await _ensureOpen()) {
      throw StateError(_error ?? 'Local storage is unavailable.');
    }
    if (pageImagePaths.isEmpty) {
      throw ArgumentError('A scan needs at least one page.');
    }

    _setWorking(true);
    try {
      final pageBytes = <List<int>>[];
      for (final path in pageImagePaths) {
        pageBytes.add(await File(path).readAsBytes());
      }
      final pages = pageBytes.map((bytes) => Uint8List.fromList(bytes)).toList();

      final pdfBytes = await PdfGenerator.buildPdf(pages);

      final id = _uuid.v4();
      final safeName = await _uniqueName(
        name.trim().isEmpty ? 'Untitled scan' : name.trim(),
      );
      final filePath = await _fileStore!.writePdf(
        id: id,
        displayName: safeName,
        bytes: pdfBytes,
      );
      final thumbnailPath = await ImageTools.writeThumbnail(
        sourcePath: pageImagePaths.first,
        outputPath: p.join(_paths!.thumbnailsDirectory, '$id.jpg'),
      );

      final now = DateTime.now();
      final document = TroveDocument(
        id: id,
        name: safeName,
        filePath: filePath,
        category: category,
        createdAt: now,
        updatedAt: now,
        pageCount: pages.length,
        sizeBytes: await _fileStore!.sizeOf(filePath),
        source: DocumentSource.scanned,
        thumbnailPath: thumbnailPath,
      );
      await _dao!.insert(document);
      await _reload();
      notifyListeners();
      return document;
    } finally {
      _setWorking(false);
    }
  }

  /// Import path: a PDF or image chosen through the Storage Access Framework.
  ///
  /// The picked copy lives in the cache directory. A PDF is moved into private
  /// storage unchanged and its page count is read with Android's PdfRenderer;
  /// an image is wrapped in a one-page PDF first.
  Future<TroveDocument?> importFromDevice() async {
    if (!await _ensureOpen()) return null;

    final picked = await AndroidIntents.pickDocument();
    if (picked == null) return null;

    _setWorking(true);
    final tempFile = File(picked.cachePath);
    try {
      final bytes = await tempFile.readAsBytes();
      final id = _uuid.v4();
      final displayName = _baseName(picked.displayName);
      final uniqueName = await _uniqueName(displayName);

      late final Uint8List pdfBytes;
      late final int pageCount;
      String? thumbnailPath;

      if (picked.isPdf) {
        pdfBytes = bytes;
        pageCount = await PdfPreviewService.pageCount(tempFile.path) ?? 1;
        // Android renders page 1 into the cache; keep a copy beside the PDF so
        // the library card has a preview without re-rendering on every scroll.
        final rendered = await PdfPreviewService.renderPage(
          tempFile.path,
          index: 0,
          width: 480,
        );
        if (rendered != null) {
          thumbnailPath = await _fileStore!.copyThumbnailFrom(
            id: id,
            sourcePath: rendered,
          );
        }
      } else {
        pdfBytes = await PdfGenerator.buildPdf(<Uint8List>[bytes]);
        pageCount = 1;
        thumbnailPath = await _fileStore!.copyThumbnailFrom(
          id: id,
          sourcePath: await ImageTools.writeThumbnail(
                sourcePath: tempFile.path,
                outputPath: p.join(_paths!.thumbnailsDirectory, '$id.jpg'),
              ) ??
              '',
        );
      }

      final filePath = await _fileStore!.writePdf(
        id: id,
        displayName: uniqueName,
        bytes: pdfBytes,
      );

      final now = DateTime.now();
      final document = TroveDocument(
        id: id,
        name: uniqueName,
        filePath: filePath,
        category: 'others',
        createdAt: now,
        updatedAt: now,
        pageCount: pageCount,
        sizeBytes: await _fileStore!.sizeOf(filePath),
        source: DocumentSource.imported,
        thumbnailPath: thumbnailPath,
      );
      await _dao!.insert(document);
      await _reload();
      notifyListeners();
      return document;
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      _setWorking(false);
    }
  }

  /// Renames the document and its PDF file on disk.
  Future<TroveDocument> rename(TroveDocument document, String newName) async {
    if (!await _ensureOpen()) {
      throw StateError(_error ?? 'Local storage is unavailable.');
    }
    final trimmed = newName.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('A document name cannot be empty.');
    }

    _setWorking(true);
    try {
      final uniqueName = await _uniqueName(trimmed, ignoreId: document.id);
      final newPath = await _fileStore!.renamePdf(
        id: document.id,
        currentPath: document.filePath,
        displayName: uniqueName,
      );
      final updated = document.copyWith(
        name: uniqueName,
        filePath: newPath,
        updatedAt: DateTime.now(),
      );
      await _dao!.update(updated);
      await _reload();
      notifyListeners();
      return updated;
    } finally {
      _setWorking(false);
    }
  }

  Future<TroveDocument> moveToCategory(
    TroveDocument document,
    String categoryKey,
  ) async {
    if (!await _ensureOpen()) {
      throw StateError(_error ?? 'Local storage is unavailable.');
    }
    final updated = document.copyWith(
      category: categoryKey,
      updatedAt: DateTime.now(),
    );
    await _dao!.update(updated);
    await _reload();
    notifyListeners();
    return updated;
  }

  /// Deletes the PDF, its thumbnail and the database row.
  Future<void> delete(TroveDocument document) async {
    if (!await _ensureOpen()) {
      throw StateError(_error ?? 'Local storage is unavailable.');
    }
    _setWorking(true);
    try {
      await _fileStore!.deletePdf(document.filePath);
      await _fileStore!.deleteThumbnail(document.thumbnailPath);
      await _dao!.deleteById(document.id);
      await _reload();
      notifyListeners();
    } finally {
      _setWorking(false);
    }
  }

  /// Drops a row whose file has gone missing, without touching the filesystem.
  Future<void> forgetMissingEntry(TroveDocument document) async {
    await _dao!.deleteById(document.id);
    await _reload();
    notifyListeners();
  }

  /// Settings → Clear local data. Removes every file and row, then reopens an
  /// empty database so the app stays usable.
  Future<void> clearAll() async {
    if (!await _ensureOpen()) {
      throw StateError(_error ?? 'Local storage is unavailable.');
    }
    _setWorking(true);
    try {
      await _dao!.deleteAll();
      await _database!.close();
      _database = null;
      _dao = null;
      await _fileStore!.deleteEverything();
      _query = '';
      _categoryFilter = null;
      _setWorking(false);
      await refresh();
    } catch (error) {
      _error = 'Local data could not be cleared. $error';
      _setWorking(false);
      notifyListeners();
      rethrow;
    }
  }

  Future<int> storageUsedBytes() async {
    if (_paths == null) return 0;
    return _paths!.usedBytes();
  }

  @override
  void dispose() {
    // Closing the handle releases the SQLite connection when the app (or a
    // test) tears the controller down.
    final database = _database;
    _database = null;
    _dao = null;
    if (database != null) {
      unawaited(database.close());
    }
    super.dispose();
  }

  void _setWorking(bool value) {
    if (_isWorking == value) return;
    _isWorking = value;
    notifyListeners();
  }

  /// Keeps names unique so two documents never look identical in the library.
  Future<String> _uniqueName(String candidate, {String? ignoreId}) async {
    final dao = _dao!;
    final existing = await dao.list();
    final taken = existing
        .where((document) => document.id != ignoreId)
        .map((document) => document.name.toLowerCase())
        .toSet();
    if (!taken.contains(candidate.toLowerCase())) return candidate;

    var index = 2;
    while (taken.contains('$candidate ($index)'.toLowerCase())) {
      index += 1;
    }
    return '$candidate ($index)';
  }

  String _baseName(String value) {
    final trimmed = value.trim();
    if (trimmed.toLowerCase().endsWith('.pdf')) {
      return trimmed.substring(0, trimmed.length - 4);
    }
    return trimmed.isEmpty ? 'Imported document' : trimmed;
  }
}
