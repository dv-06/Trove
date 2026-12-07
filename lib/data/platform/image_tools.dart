import 'package:flutter/services.dart';

/// Bitmap work that Android does better than Dart: document edge detection,
/// perspective correction, page filters and thumbnail scaling.
///
/// Every operation runs through `android.graphics` on the platform side
/// (`BitmapFactory`, `Matrix.setPolyToPoly`, `Canvas.drawBitmap`,
/// `Bitmap.compress`), which keeps megabytes of pixels off the Dart heap and
/// produces JPEG output rather than a much larger PNG. Files are exchanged by
/// path, never as byte arrays.
class ImageTools {
  ImageTools._();

  static const MethodChannel _channel = MethodChannel(
    'com.trove.trove/intents',
  );

  /// Warps the quadrilateral [corners] (normalised 0..1, order TL, TR, BR, BL)
  /// of the image at [sourcePath] into a straight rectangle and writes a JPEG
  /// to [outputPath]. [filter] is applied after the warp, at full resolution,
  /// so the PDF receives the same treatment the editor previewed.
  /// Returns the written path, or null on failure.
  static Future<String?> rectifyQuad({
    required String sourcePath,
    required String outputPath,
    required List<double> corners,
    int maxWidth = 1700,
    String filter = 'original',
  }) async {
    assert(corners.length == 8, 'A quad needs four x/y pairs');
    try {
      return await _channel.invokeMethod<String>(
        'imageRectify',
        <String, Object?>{
          'sourcePath': sourcePath,
          'outputPath': outputPath,
          'corners': corners,
          'maxWidth': maxWidth,
          'filter': filter,
        },
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Detects the page in [sourcePath] and returns its four corners as
  /// normalised TL, TR, BR, BL x/y pairs, or null when no page could be found.
  /// Detection runs on a downscaled copy, never on the full-resolution photo.
  static Future<List<double>?> detectDocumentCorners({
    required String sourcePath,
  }) async {
    try {
      final values = await _channel.invokeMethod<List<Object?>>(
        'imageDetectDocument',
        <String, Object?>{'sourcePath': sourcePath},
      );
      if (values == null || values.length != 8) return null;
      return <double>[
        for (final value in values) (value as num).toDouble(),
      ];
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Writes a filtered, screen-sized JPEG of [sourcePath] to [outputPath] so
  /// the editor can preview a filter without processing the full page.
  static Future<String?> filterPreview({
    required String sourcePath,
    required String outputPath,
    required String filter,
    int width = 900,
  }) async {
    if (filter == 'original') return sourcePath;
    try {
      return await _channel.invokeMethod<String>(
        'imageFilterPreview',
        <String, Object?>{
          'sourcePath': sourcePath,
          'outputPath': outputPath,
          'filter': filter,
          'width': width,
        },
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Writes a JPEG thumbnail of [sourcePath] at [width] pixels wide to
  /// [outputPath]. Returns the written path, or null on failure.
  static Future<String?> writeThumbnail({
    required String sourcePath,
    required String outputPath,
    int width = 480,
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'imageThumbnail',
        <String, Object?>{
          'sourcePath': sourcePath,
          'outputPath': outputPath,
          'width': width,
        },
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
