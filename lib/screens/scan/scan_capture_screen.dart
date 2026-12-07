import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/platform/camera_permission.dart';
import '../../data/storage/storage_paths.dart';
import '../corner_edit_screen.dart';
import 'scan_session_screen.dart';

/// Camera capture for the scanner.
///
/// Handles the whole Android camera contract: a runtime permission request, an
/// explicit preview lifecycle (the camera is released whenever the app leaves
/// the foreground, because Android can revoke it while backgrounded), and a
/// preview sized to the screen without distortion.
class ScanCaptureScreen extends StatefulWidget {
  const ScanCaptureScreen({super.key});

  @override
  State<ScanCaptureScreen> createState() => _ScanCaptureScreenState();
}

class _ScanCaptureScreenState extends State<ScanCaptureScreen>
    with WidgetsBindingObserver {
  final CameraPermissionService _permissions = const CameraPermissionService();

  CameraAccess? _access;
  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  int _cameraIndex = 0;
  bool _isStarting = true;
  bool _isCapturing = false;
  bool _torchOn = false;
  String? _cameraError;
  String? _sessionId;
  final List<String> _pages = <String>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_prepare());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _controller = null;
    // Anything not committed to the library is a temporary capture.
    unawaited(_cleanupSessionIfUnused());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // Release the camera so another app can use it, and so Android does not
      // kill the session for holding it in the background.
      if (controller != null) {
        _controller = null;
        unawaited(controller.dispose());
        if (mounted) setState(() {});
      }
      return;
    }
    if (state == AppLifecycleState.resumed && _access == CameraAccess.granted) {
      if (_controller == null) unawaited(_startCamera());
    }
  }

  Future<void> _prepare() async {
    var access = await _permissions.status();
    if (access != CameraAccess.granted) {
      access = await _permissions.request();
    }
    if (!mounted) return;
    setState(() => _access = access);
    if (access == CameraAccess.granted) {
      await _startCamera();
    } else {
      setState(() => _isStarting = false);
    }
  }

  Future<void> _startCamera() async {
    setState(() {
      _isStarting = true;
      _cameraError = null;
    });
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        throw CameraException('no-camera', 'No camera was reported by Android.');
      }
      // Prefer the back camera, which is what documents are scanned with.
      _cameraIndex = _cameras.indexWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
      );
      if (_cameraIndex < 0) _cameraIndex = 0;

      final controller = CameraController(
        _cameras[_cameraIndex],
        ResolutionPreset.max,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      if (_torchOn) {
        await controller.setFlashMode(FlashMode.torch);
      }
      setState(() {
        _controller = controller;
        _isStarting = false;
      });
    } on CameraException catch (error) {
      if (!mounted) return;
      setState(() {
        _isStarting = false;
        _cameraError = error.description ?? error.code;
      });
    }
  }

  Future<String> _ensureSessionDirectory() async {
    _sessionId ??= 'scan_${DateTime.now().millisecondsSinceEpoch}';
    final directory = await TroveStoragePaths.scanSessionDirectory(_sessionId!);
    await Directory(directory).create(recursive: true);
    return directory;
  }

  Future<void> _cleanupSessionIfUnused() async {
    final session = _sessionId;
    if (session == null) return;
    final directory = Directory(
      await TroveStoragePaths.scanSessionDirectory(session),
    );
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }
    setState(() => _isCapturing = true);
    try {
      final file = await controller.takePicture();
      final sessionDirectory = await _ensureSessionDirectory();
      if (!mounted) {
        unawaited(
          File(file.path).delete().then((_) {}, onError: (Object _) {}),
        );
        return;
      }
      String? corrected;
      try {
        corrected = await Navigator.of(context).push<String>(
          MaterialPageRoute<String>(
            builder: (_) => CornerEditScreen(
              imagePath: file.path,
              sessionDirectory: sessionDirectory,
              pageNumber: _pages.length + 1,
            ),
          ),
        );
      } finally {
        if (corrected != file.path) {
          unawaited(
            File(file.path).delete().then((_) {}, onError: (Object _) {}),
          );
        }
      }
      if (!mounted) return;
      if (corrected != null && corrected.isNotEmpty) {
        setState(() => _pages.add(corrected!));
      }
    } on CameraException catch (error) {
      if (!mounted) return;
      _showMessage(error.description ?? 'The photo could not be taken.');
    } finally {
      if (mounted) setState(() => _isCapturing = false);
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) return;
    final next = !_torchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (!mounted) return;
      setState(() => _torchOn = next);
    } on CameraException {
      if (!mounted) return;
      _showMessage('Flash is not available on this camera.');
    }
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2) return;
    _cameraIndex = (_cameraIndex + 1) % _cameras.length;
    final previous = _controller;
    _controller = null;
    await previous?.dispose();
    await _startCamera();
  }

  Future<void> _openReview() async {
    if (_pages.isEmpty) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ScanSessionScreen(pageImagePaths: List.of(_pages)),
      ),
    );
    if (!mounted) return;
    if (saved == true) {
      // The pages became a PDF; the temporary images are no longer needed.
      await _cleanupSessionIfUnused();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: TroveColors.inverseSurface,
          content: Text(
            message,
            style: TroveTypography.bodySm.copyWith(
              color: TroveColors.inverseOnSurface,
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final access = _access;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: access == null
            ? const Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: TroveColors.onPrimary,
                ),
              )
            : access != CameraAccess.granted
            ? _PermissionGate(
                access: access,
                onRetry: _prepare,
                onOpenSettings: () async {
                  await _permissions.openSettings();
                  if (!mounted) return;
                  await _prepare();
                },
                onCancel: () => Navigator.of(context).maybePop(),
                message: access == CameraAccess.permanentlyDenied
                    ? 'Camera access was denied permanently. Enable it in '
                          'Android settings to scan documents.'
                    : 'TROVE needs the camera to photograph a page. The photos '
                          'never leave this device.',
              )
            : _cameraBody(),
      ),
    );
  }

  Widget _cameraBody() {
    final controller = _controller;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (controller != null && controller.value.isInitialized)
          Center(child: CameraPreview(controller))
        else if (_isStarting)
          const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(
                  strokeWidth: 2,
                  color: TroveColors.onPrimary,
                ),
                SizedBox(height: 14),
                Text(
                  'Starting camera',
                  style: TextStyle(
                    fontFamily: TroveTypography.sans,
                    color: TroveColors.onPrimary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          )
        else
          Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.videocam_off_outlined,
                    color: TroveColors.primaryFixed,
                    size: 32,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _cameraError ?? 'The camera could not be started.',
                    textAlign: TextAlign.center,
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.primaryFixed,
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _startCamera,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: TroveColors.onPrimary,
                      side: const BorderSide(color: TroveColors.onPrimary),
                    ),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          ),
        // Framing guide: a document is not a square, so the guide is a page
        // proportioned rectangle rather than a full-bleed overlay.
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 96, 28, 190),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: TroveColors.onPrimary.withValues(alpha: 0.55),
                  width: 1.5,
                ),
                borderRadius: TroveRadius.borderSm,
              ),
            ),
          ),
        ),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Row(
            children: [
              _OverlayButton(
                icon: Icons.close,
                tooltip: 'Close scanner',
                onPressed: () async {
                  if (_pages.isNotEmpty) {
                    final discard = await _confirmDiscard();
                    if (!discard || !mounted) return;
                  }
                  if (!mounted) return;
                  unawaited(Navigator.of(context).maybePop());
                },
              ),
              const Spacer(),
              _OverlayButton(
                icon: _torchOn
                    ? Icons.flash_on_outlined
                    : Icons.flash_off_outlined,
                tooltip: _torchOn ? 'Turn flash off' : 'Turn flash on',
                onPressed: _toggleTorch,
              ),
              if (_cameras.length > 1) ...[
                const SizedBox(width: 8),
                _OverlayButton(
                  icon: Icons.cameraswitch_outlined,
                  tooltip: 'Switch camera',
                  onPressed: _switchCamera,
                ),
              ],
            ],
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + bottomInset),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0),
                  Colors.black.withValues(alpha: 0.72),
                ],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_pages.isNotEmpty) ...[
                  SizedBox(
                    height: 54,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _pages.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        return _PageThumb(
                          path: _pages[index],
                          index: index,
                          onTap: () => _previewPage(index),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _pages.isEmpty
                            ? 'Frame the page and capture'
                            : '${_pages.length} page'
                                  '${_pages.length == 1 ? '' : 's'} captured',
                        style: TroveTypography.bodySm.copyWith(
                          color: TroveColors.onPrimary.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_pages.isNotEmpty)
                      TextButton(
                        onPressed: _openReview,
                        style: TextButton.styleFrom(
                          foregroundColor: TroveColors.onPrimary,
                          backgroundColor: TroveColors.onPrimary.withValues(
                            alpha: 0.14,
                          ),
                          minimumSize: const Size(0, 44),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: Text(
                          'Review (${_pages.length})',
                          style: TroveTypography.bodyMd.copyWith(
                            color: TroveColors.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 48),
                    const Spacer(),
                    _ShutterButton(
                      busy: _isCapturing,
                      onPressed: _isCapturing ? null : _capture,
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 48,
                      child: _pages.isEmpty
                          ? const SizedBox.shrink()
                          : TextButton(
                              onPressed: _undoLastPage,
                              style: TextButton.styleFrom(
                                foregroundColor: TroveColors.onPrimary,
                                minimumSize: const Size(48, 48),
                                padding: EdgeInsets.zero,
                              ),
                              child: const Icon(Icons.undo, size: 20),
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _previewPage(int index) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Image.file(File(_pages[index]), fit: BoxFit.contain),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Page ${index + 1}',
                  style: TroveTypography.bodySm.copyWith(
                    color: TroveColors.onPrimary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _undoLastPage() {
    if (_pages.isEmpty) return;
    final removed = _pages.removeLast();
    // Delete the file only after the state change, so a failed delete cannot
    // leave the list pointing at a path that no longer exists.
    unawaited(
      File(removed).delete().then((_) {}, onError: (Object _) {}),
    );
    setState(() {});
  }

  Future<bool> _confirmDiscard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard this scan?'),
        content: const Text(
          'The captured pages have not been saved to a PDF yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep scanning'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TroveColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return result ?? false;
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Capture page',
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: TroveColors.onPrimary, width: 3),
          ),
          padding: const EdgeInsets.all(5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: busy ? TroveColors.primaryFixedDim : TroveColors.onPrimary,
            ),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: TroveColors.primary,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _OverlayButton extends StatelessWidget {
  const _OverlayButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 20),
      style: IconButton.styleFrom(
        backgroundColor: Colors.black.withValues(alpha: 0.35),
        foregroundColor: TroveColors.onPrimary,
        disabledForegroundColor: TroveColors.onPrimary.withValues(alpha: 0.4),
        minimumSize: const Size(44, 44),
      ),
    );
  }
}

class _PageThumb extends StatelessWidget {
  const _PageThumb({
    required this.path,
    required this.index,
    required this.onTap,
  });

  final String path;
  final int index;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 42,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: TroveRadius.borderSm,
              border: Border.all(
                color: TroveColors.onPrimary.withValues(alpha: 0.6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.file(
              File(path),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const ColoredBox(
                color: TroveColors.inverseSurface,
                child: Icon(
                  Icons.broken_image_outlined,
                  size: 16,
                  color: TroveColors.primaryFixed,
                ),
              ),
            ),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: TroveColors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                '${index + 1}',
                style: TroveTypography.labelSm.copyWith(
                  color: TroveColors.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionGate extends StatelessWidget {
  const _PermissionGate({
    required this.access,
    required this.message,
    required this.onRetry,
    required this.onOpenSettings,
    required this.onCancel,
  });

  final CameraAccess access;
  final String message;
  final Future<void> Function() onRetry;
  final Future<void> Function() onOpenSettings;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: TroveColors.surface,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: TroveColors.surfaceContainer,
              borderRadius: BorderRadius.circular(28),
            ),
            child: const Icon(
              Icons.photo_camera_outlined,
              size: 26,
              color: TroveColors.primary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Camera permission',
            style: TroveTypography.headlineSm.copyWith(
              color: TroveColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TroveTypography.bodyMd.copyWith(
              color: TroveColors.secondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          if (access == CameraAccess.permanentlyDenied)
            FilledButton(
              onPressed: onOpenSettings,
              child: const Text('Open Android settings'),
            )
          else
            FilledButton(
              onPressed: onRetry,
              child: const Text('Allow camera'),
            ),
          const SizedBox(height: 8),
          TextButton(onPressed: onCancel, child: const Text('Not now')),
        ],
      ),
    );
  }
}
