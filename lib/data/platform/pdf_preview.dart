import 'package:flutter/services.dart';

/// Renders PDF pages with Android's own `android.graphics.pdf.PdfRenderer`.
///
/// The platform API is used instead of a bundled PDF engine: the file stays in
/// app-private storage, and Android writes each rendered page to a PNG in the
/// cache directory which Flutter then displays. It is the same code path the
/// system PDF viewer uses, needs no extra dependency, and keeps the APK small.
class PdfPreviewService {
  PdfPreviewService._();

  static const MethodChannel _channel = MethodChannel(
    'com.trove.trove/intents',
  );

  /// Number of pages, or null when the file is missing or unreadable.
  static Future<int?> pageCount(String path) async {
    try {
      return await _channel.invokeMethod<int>('pdfPageCount', <String, Object?>{
        'path': path,
      });
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Absolute path of the rendered page image, or null on failure.
  static Future<String?> renderPage(
    String path, {
    required int index,
    int width = 900,
  }) async {
    try {
      return await _channel.invokeMethod<String>(
        'pdfRenderPage',
        <String, Object?>{'path': path, 'index': index, 'width': width},
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
