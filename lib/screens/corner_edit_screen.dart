import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../core/theme.dart';
import '../data/platform/image_tools.dart';

/// Crop and perspective correction for one captured page.
///
/// Four handles define the corners of the paper. Accepting the page warps that
/// quadrilateral into a straight rectangle (a homography over the pixel grid),
/// then writes a JPEG into the scan session directory and returns its path.
class CornerEditScreen extends StatefulWidget {
  const CornerEditScreen({
    super.key,
    required this.imagePath,
    required this.sessionDirectory,
    required this.pageNumber,
  });

  final String imagePath;
  final String sessionDirectory;
  final int pageNumber;

  @override
  State<CornerEditScreen> createState() => _CornerEditScreenState();
}

class _CornerEditScreenState extends State<CornerEditScreen> {
  /// Normalised page corners: TL, TR, BR, BL as (x, y) in 0..1.
  static const List<double> _defaultCorners = <double>[
    0.06,
    0.06,
    0.94,
    0.06,
    0.94,
    0.94,
    0.06,
    0.94,
  ];

  List<double> _corners = List<double>.of(_defaultCorners);
  double? _aspectRatio;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_readAspectRatio());
  }

  /// Only the aspect ratio is needed for layout; the full-resolution decode
  /// happens once, on the isolate that performs the warp.
  Future<void> _readAspectRatio() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1024);
      final frame = await codec.getNextFrame();
      final ratio = frame.image.width / frame.image.height;
      frame.image.dispose();
      codec.dispose();
      if (!mounted) return;
      setState(() => _aspectRatio = ratio);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'The captured image could not be read. $error');
    }
  }

  void _moveCorner(int index, Offset delta, Size size) {
    setState(() {
      final x = (_corners[index * 2] + delta.dx / size.width).clamp(0.0, 1.0);
      final y = (_corners[index * 2 + 1] + delta.dy / size.height).clamp(
        0.0,
        1.0,
      );
      _corners[index * 2] = x;
      _corners[index * 2 + 1] = y;
    });
  }

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final directory = Directory(widget.sessionDirectory);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      final target = p.join(
        widget.sessionDirectory,
        'page_${widget.pageNumber}.jpg',
      );
      // Android warps the quad into a rectangle and writes the JPEG directly,
      // so the full-resolution page never enters the Dart heap.
      final written = await ImageTools.rectifyQuad(
        sourcePath: widget.imagePath,
        outputPath: target,
        corners: _corners,
      );
      if (!mounted) return;
      if (written == null) {
        setState(() {
          _busy = false;
          _error = 'The page could not be straightened. Try a sharper photo.';
        });
        return;
      }
      Navigator.of(context).pop(written);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'The page could not be corrected. $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TroveColors.inverseSurface,
      appBar: AppBar(
        backgroundColor: TroveColors.inverseSurface,
        leading: IconButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          tooltip: 'Retake',
          icon: const Icon(Icons.close, size: 20),
        ),
        title: Text(
          'Page ${widget.pageNumber}',
          style: TroveTypography.headlineSm.copyWith(
            color: TroveColors.inverseOnSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => setState(
              () => _corners = List<double>.of(_defaultCorners),
            ),
            child: Text(
              'Reset',
              style: TroveTypography.bodyMd.copyWith(
                color: TroveColors.inversePrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: _aspectRatio == null
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: TroveColors.primaryFixed,
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final canvas = _fit(
                          constraints.biggest,
                          _aspectRatio!,
                        );
                        return Center(
                          child: SizedBox(
                            width: canvas.width,
                            height: canvas.height,
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: Image.file(
                                    File(widget.imagePath),
                                    fit: BoxFit.fill,
                                    filterQuality: FilterQuality.medium,
                                  ),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _QuadPainter(corners: _corners),
                                  ),
                                ),
                                for (var index = 0; index < 4; index++)
                                  Positioned(
                                    left:
                                        _corners[index * 2] * canvas.width - 16,
                                    top:
                                        _corners[index * 2 + 1] *
                                            canvas.height -
                                        16,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onPanUpdate: (details) => _moveCorner(
                                        index,
                                        details.delta,
                                        canvas,
                                      ),
                                      child: const _CornerHandle(),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: const BoxDecoration(
                color: TroveColors.inverseSurface,
                border: Border(
                  top: BorderSide(color: TroveColors.onSurfaceVariant),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Drag the four corners to the edge of the page. TROVE '
                    'straightens the sheet and keeps the rest as it is.',
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.inverseOnSurface.withValues(
                        alpha: 0.8,
                      ),
                      height: 1.4,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TroveTypography.bodySm.copyWith(
                        color: TroveColors.errorContainer,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: TroveColors.inverseOnSurface,
                          side: const BorderSide(
                            color: TroveColors.onSurfaceVariant,
                          ),
                        ),
                        icon: const Icon(Icons.replay, size: 18),
                        label: const Text('Retake'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _accept,
                          icon: _busy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: TroveColors.onPrimary,
                                  ),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: Text(
                            _busy ? 'Straightening' : 'Use this page',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Largest box with [aspect] that fits inside [available].
  Size _fit(Size available, double aspect) {
    var width = available.width;
    var height = width / aspect;
    if (height > available.height) {
      height = available.height;
      width = height * aspect;
    }
    return Size(width, height);
  }
}

class _CornerHandle extends StatelessWidget {
  const _CornerHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: Center(
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: TroveColors.brandAccent,
            shape: BoxShape.circle,
            border: Border.all(color: TroveColors.onPrimary, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 6,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuadPainter extends CustomPainter {
  const _QuadPainter({required this.corners});

  final List<double> corners;

  @override
  void paint(Canvas canvas, Size size) {
    final points = <Offset>[
      for (var index = 0; index < 4; index++)
        Offset(corners[index * 2] * size.width, corners[index * 2 + 1] * size.height),
    ];

    final quad = Path()
      ..addPolygon(points, true);
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(quad, Offset.zero);

    // Dim everything outside the selection so the page itself stays bright.
    canvas.drawPath(
      outside,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..style = PaintingStyle.fill
        ..blendMode = BlendMode.srcOver
        ..isAntiAlias = true,
    );

    canvas.drawPath(
      Path()..addPolygon(points, true),
      Paint()
        ..color = TroveColors.brandAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..isAntiAlias = true,
    );

    // Corner ticks: short guides that show where the straightened edges will
    // land once the quad is mapped to a rectangle.
    final tick = Paint()
      ..color = TroveColors.brandAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    const length = 16.0;
    for (var index = 0; index < 4; index++) {
      final next = points[(index + 1) % 4];
      final previous = points[(index + 3) % 4];
      void drawTick(Offset from, Offset to) {
        final delta = to - from;
        final distance = delta.distance;
        if (distance == 0) return;
        canvas.drawLine(from, from + delta / distance * length, tick);
      }

      drawTick(points[index], next);
      drawTick(points[index], previous);
    }
  }

  @override
  bool shouldRepaint(_QuadPainter oldDelegate) => oldDelegate.corners != corners;
}
