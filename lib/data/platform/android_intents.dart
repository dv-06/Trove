import 'package:flutter/services.dart';

/// The result of asking another Android app to show one of our files.
class IntentResult {
  const IntentResult({required this.handled, this.message});

  final bool handled;
  final String? message;

  static const IntentResult ok = IntentResult(handled: true);
}

/// A file the user picked through Android's Storage Access Framework.
///
/// [cachePath] is a copy made by the platform channel inside the app cache, so
/// Dart never has to deal with a `content://` URI.
class PickedDocument {
  const PickedDocument({
    required this.cachePath,
    required this.displayName,
    required this.mimeType,
  });

  final String cachePath;
  final String displayName;
  final String mimeType;

  bool get isPdf => mimeType == AndroidIntents.pdfMimeType;
}

/// Bridge to the small Kotlin helper in `MainActivity.kt`.
///
/// TROVE never re-implements document viewing or sharing: it hands a
/// FileProvider `content://` URI to the Android intent system and lets whichever
/// app the user has installed handle it. That keeps the APK small and is a
/// direct demonstration of implicit intents, package visibility and content URI
/// permission grants.
class AndroidIntents {
  AndroidIntents._();

  static const MethodChannel _channel = MethodChannel(
    'com.trove.trove/intents',
  );

  static const String pdfMimeType = 'application/pdf';

  /// `ACTION_VIEW` — open the PDF in the user's chosen reader.
  static Future<IntentResult> openFile(String path) => _dispatch('openFile', path);

  /// `ACTION_SEND` — share the PDF through another app.
  static Future<IntentResult> shareFile(String path) =>
      _dispatch('shareFile', path);

  /// `ACTION_OPEN_DOCUMENT` — pick an existing PDF or image to import.
  ///
  /// Returns null when the user backs out of the system picker.
  static Future<PickedDocument?> pickDocument() async {
    try {
      final result = await _channel
          .invokeMapMethod<String, Object?>('pickDocument');
      if (result == null) return null;
      final path = result['path'] as String?;
      if (path == null || path.isEmpty) return null;
      return PickedDocument(
        cachePath: path,
        displayName: (result['name'] as String?) ?? 'Imported document',
        mimeType: (result['mimeType'] as String?) ?? pdfMimeType,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// `ACTION_VIEW` availability query, used to give a clear message instead of
  /// a silent no-op when no PDF reader is installed.
  static Future<bool> canOpenPdf() async {
    try {
      final result = await _channel.invokeMethod<bool>('canOpenPdf');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<IntentResult> _dispatch(String method, String path) async {
    try {
      final result = await _channel.invokeMethod<String>(
        method,
        <String, Object?>{'path': path, 'mimeType': pdfMimeType},
      );
      if (result == 'ok') return IntentResult.ok;
      return IntentResult(handled: false, message: result);
    } on PlatformException catch (error) {
      return IntentResult(
        handled: false,
        message: error.message ?? 'Android could not handle that file.',
      );
    } on MissingPluginException {
      return const IntentResult(
        handled: false,
        message: 'Opening files externally is only available on Android.',
      );
    }
  }
}
