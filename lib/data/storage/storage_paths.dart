import 'dart:io';

import 'package:path/path.dart' as p;

import '../platform/platform_paths.dart';

/// Resolves every TROVE file under one app-private root.
///
/// [rootDirectory] sits inside Android's internal storage for this package
/// (`/data/user/0/com.trove.trove/files/trove`). It is owned by the app, is
/// invisible to other apps and to the media scanner, and needs no storage
/// permission at any API level — which is why TROVE asks for the camera only.
///
/// Layout:
/// ```
/// trove/
///   trove.sqlite        metadata (SQLite)
///   documents/          one PDF per document
///   thumbnails/         first-page JPEG used by the library cards
/// ```
/// Captured page images are written to the cache directory instead, because
/// they are a temporary scanning artefact, not user data.
class TroveStoragePaths {
  TroveStoragePaths({required String rootDirectory})
    : rootDirectory = p.normalize(p.absolute(rootDirectory));

  final String rootDirectory;

  String get databaseFile => p.join(rootDirectory, 'trove.sqlite');
  String get documentsDirectory => p.join(rootDirectory, 'documents');
  String get thumbnailsDirectory => p.join(rootDirectory, 'thumbnails');

  /// Temporary scan pages. Lives in the cache directory so Android may reclaim
  /// it under storage pressure.
  static Future<String> scanSessionDirectory(String sessionId) async {
    final paths = await PlatformPaths.resolve();
    return p.join(paths.cache, 'trove_scan', sessionId);
  }

  Future<void> ensureDirectories() async {
    for (final path in <String>[
      rootDirectory,
      documentsDirectory,
      thumbnailsDirectory,
    ]) {
      await Directory(path).create(recursive: true);
    }
  }

  static Future<TroveStoragePaths> forApplication() async {
    final paths = await PlatformPaths.resolve();
    return TroveStoragePaths(rootDirectory: p.join(paths.files, 'trove'));
  }

  /// Total bytes used by the TROVE root, including the SQLite file, its
  /// write-ahead log and every stored PDF and thumbnail.
  Future<int> usedBytes() async {
    var total = 0;
    final root = Directory(rootDirectory);
    if (!await root.exists()) return 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } on FileSystemException {
          // A file can disappear between listing and stat (or be unreadable);
          // storage accounting must never fail because of one entry.
        }
      }
    }
    return total;
  }
}
