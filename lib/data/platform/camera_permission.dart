import 'package:flutter/services.dart';

/// Camera permission state, flattened into the four cases the UI reacts to.
enum CameraAccess {
  granted,
  denied,
  permanentlyDenied,
  restricted,
}

/// Runtime camera permission, handled by Android directly.
///
/// TROVE declares `android.permission.CAMERA` in the manifest and asks for it
/// the first time the scanner opens. The request/response round trip goes
/// through a small MethodChannel instead of a plugin, because this is exactly
/// the OS behaviour the lab is about:
///
/// * `checkSelfPermission` reports the current grant,
/// * `requestPermissions` shows the system dialog and comes back through
///   `onRequestPermissionsResult`,
/// * `shouldShowRequestPermissionRationale` distinguishes "not asked yet" from
///   "denied for good", which is when the user must be sent to Settings.
///
/// No other runtime permission is needed: documents are written to app-private
/// internal storage, which needs no permission at any API level.
class CameraPermissionService {
  const CameraPermissionService();

  static const MethodChannel _channel = MethodChannel(
    'com.trove.trove/intents',
  );

  Future<CameraAccess> status() async {
    try {
      final value = await _channel.invokeMethod<String>('cameraPermissionStatus');
      return _parse(value);
    } on PlatformException {
      return CameraAccess.denied;
    } on MissingPluginException {
      // Not on Android (desktop test runs): behave as if permission is absent
      // so the UI still renders its explanatory state.
      return CameraAccess.denied;
    }
  }

  Future<CameraAccess> request() async {
    try {
      final value = await _channel.invokeMethod<String>('requestCameraPermission');
      return _parse(value);
    } on PlatformException {
      return CameraAccess.denied;
    } on MissingPluginException {
      return CameraAccess.denied;
    }
  }

  /// Opens this app's page in Android Settings so a permanently denied
  /// permission can be re-granted.
  Future<bool> openSettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openAppSettings');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  CameraAccess _parse(String? value) {
    switch (value) {
      case 'granted':
        return CameraAccess.granted;
      case 'permanentlyDenied':
        return CameraAccess.permanentlyDenied;
      case 'restricted':
        return CameraAccess.restricted;
      default:
        return CameraAccess.denied;
    }
  }
}
