import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'storage_paths.dart';

/// Owns the PDF files on disk: create, read, rename, delete.
///
/// The database stores only what this class returns, so a rename here is the
/// single source of truth for the filename. Every operation reports a typed
/// [FileSystemException] upward instead of swallowing it, and callers decide
/// whether the failure is recoverable.
class DocumentFileStore {
  DocumentFileStore(this.paths);

  final TroveStoragePaths paths;

  Future<void> ensureReady() => paths.ensureDirectories();

  /// Filesystem-safe slug for a document name, e.g. "Electricity bill / Aug"
  /// becomes `electricity-bill-aug`.
  static String slugify(String value) {
    final lower = value.toLowerCase();
    final buffer = StringBuffer();
    var lastWasDash = false;
    for (final rune in lower.runes) {
      final char = String.fromCharCode(rune);
      final isAlphaNumeric =
          (rune >= 0x30 && rune <= 0x39) || (rune >= 0x61 && rune <= 0x7A);
      if (isAlphaNumeric) {
        buffer.write(char);
        lastWasDash = false;
      } else if (!lastWasDash && buffer.isNotEmpty) {
        buffer.write('-');
        lastWasDash = true;
      }
    }
    var slug = buffer.toString();
    while (slug.endsWith('-')) {
      slug = slug.substring(0, slug.length - 1);
    }
    if (slug.isEmpty) slug = 'document';
    if (slug.length > 48) {
      slug = slug.substring(0, 48);
      while (slug.endsWith('-')) {
        slug = slug.substring(0, slug.length - 1);
      }
    }
    return slug;
  }

  /// `<slug>-<shortId>.pdf` — unique per document, readable in a file manager.
  String fileNameFor({required String id, required String displayName}) {
    final shortId = id.length >= 8 ? id.substring(0, 8) : id;
    return '${slugify(displayName)}-$shortId.pdf';
  }

  Future<String> writePdf({
    required String id,
    required String displayName,
    required Uint8List bytes,
  }) async {
    await ensureReady();
    final file = File(
      p.join(paths.documentsDirectory, fileNameFor(id: id, displayName: displayName)),
    );
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Renames the PDF on disk to match a new display name.
  ///
  /// The id-based suffix keeps two documents with the same name from colliding;
  /// if the target already exists the file keeps its old path and the caller
  /// still updates the display name, so a rename never destroys data.
  Future<String> renamePdf({
    required String id,
    required String currentPath,
    required String displayName,
  }) async {
    final current = File(currentPath);
    if (!await current.exists()) return currentPath;

    final target = File(
      p.join(paths.documentsDirectory, fileNameFor(id: id, displayName: displayName)),
    );
    if (p.equals(target.path, current.path)) return currentPath;
    if (await target.exists()) return currentPath;

    final renamed = await current.rename(target.path);
    return renamed.path;
  }

  /// Copies a rendered page image (PNG from Android's PdfRenderer) into
  /// TROVE's thumbnail directory. Used for imported PDFs, whose preview comes
  /// from the platform renderer rather than from a generated page image.
  Future<String?> copyThumbnailFrom({
    required String id,
    required String sourcePath,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) return null;
    await ensureReady();
    final extension = p.extension(sourcePath).isEmpty
        ? '.png'
        : p.extension(sourcePath);
    final target = File(p.join(paths.thumbnailsDirectory, '$id$extension'));
    final copied = await source.copy(target.path);
    return copied.path;
  }

  Future<void> deletePdf(String filePath) async {
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> deleteThumbnail(String? thumbnailPath) async {
    if (thumbnailPath == null || thumbnailPath.isEmpty) return;
    final file = File(thumbnailPath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<bool> exists(String filePath) => File(filePath).exists();

  Future<int> sizeOf(String filePath) async {
    final file = File(filePath);
    if (!await file.exists()) return 0;
    return file.length();
  }

  /// Removes every stored PDF, thumbnail and the SQLite file. Used by
  /// Settings → Clear local data.
  Future<void> deleteEverything() async {
    for (final directory in <Directory>[
      Directory(paths.documentsDirectory),
      Directory(paths.thumbnailsDirectory),
    ]) {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    }
    for (final name in <String>[
      paths.databaseFile,
      '${paths.databaseFile}-wal',
      '${paths.databaseFile}-shm',
      '${paths.databaseFile}-journal',
    ]) {
      final file = File(name);
      if (await file.exists()) {
        await file.delete();
      }
    }
    await ensureReady();
  }
}
