import 'dart:io';

import 'package:flutter/services.dart';

/// The two directories Android gives this application.
///
/// Obtained from the platform directly (`Context.getFilesDir()` /
/// `Context.getCacheDir()`) rather than through a plugin, so the storage
/// decision stays visible:
///
/// * **files** — internal storage owned by the app. Survives restarts, is
///   excluded from the media scanner, and needs no permission. TROVE puts its
///   database, PDFs and thumbnails here.
/// * **cache** — the same internal storage, but Android may reclaim it under
///   storage pressure. Only temporary scan pages live here.
class PlatformPaths {
  PlatformPaths._();

  static const MethodChannel _channel = MethodChannel(
    'com.trove.trove/intents',
  );

  static ({String files, String cache})? _cached;

  static Future<({String files, String cache})> resolve() async {
    final cached = _cached;
    if (cached != null) return cached;

    try {
      final result = await _channel
          .invokeMapMethod<String, Object?>('appStoragePaths');
      final files = result?['files'] as String?;
      final cache = result?['cache'] as String?;
      if (files != null && cache != null) {
        final resolved = (files: files, cache: cache);
        _cached = resolved;
        return resolved;
      }
    } on PlatformException {
      // Fall through to the fallback below.
    } on MissingPluginException {
      // Tests and desktop runs have no Android context.
    }

    // Non-Android fallback: a throwaway directory under the system temp root.
    final fallback = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}trove_desktop',
    );
    await fallback.create(recursive: true);
    final resolved = (files: fallback.path, cache: fallback.path);
    _cached = resolved;
    return resolved;
  }
}
