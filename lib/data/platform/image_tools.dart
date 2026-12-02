import 'package:flutter/services.dart';

/// Bitmap work that Android does better than Dart: perspective correction and
/// thumbnail scaling.
///
/// Both operations run through `android.graphics` on the platform side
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
  /// to [outputPath]. Returns the written path, or null on failure.
  static Future<String?> rectifyQuad({
    required String sourcePath,
    required String outputPath,
    required List<double> corners,
    int maxWidth = 1700,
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
