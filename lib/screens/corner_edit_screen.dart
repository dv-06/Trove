import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../core/scan_filters.dart';
import '../core/theme.dart';
import '../data/platform/image_tools.dart';

/// Crop, perspective correction and page filters for one captured page.
///
/// Four handles define the corners of the paper. The corners are placed
/// automatically by the Android edge detector; if detection cannot find a page
/// the handles start at the safe inset and the user drags them instead. A
/// filter chosen here is applied to the full-resolution straightened image
/// before it is written, so the PDF stores exactly what was previewed.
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
  /// Safe fallback inset used when detection does not find a page.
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
  bool _detecting = true;
  bool _detectionFailed = false;
  String? _error;

  ScanFilter _filter = ScanFilter.original;
  String? _previewPath;
  ScanFilter? _previewFilter;
  bool _previewBusy = false;
  int _previewToken = 0;

  /// Unique per visit, so re-capturing a page number never overwrites a page
  /// that is already queued in the scan session.
  late final String _fileToken =
      '${widget.pageNumber}_${DateTime.now().microsecondsSinceEpoch}';

  @override
  void initState() {
    super.initState();
    unawaited(_readAspectRatio());
    unawaited(_detectCorners());
  }

  @override
  void dispose() {
    unawaited(_cleanupPreviews());
    super.dispose();
  }

  /// Only the aspect ratio is needed for layout; the full-resolution decode
  /// happens once, on the platform side that performs the warp. A decoder that
  /// never answers must not leave the editor spinning, so the read is capped.
  Future<void> _readAspectRatio() async {
    try {
      final ratio = await _decodeAspectRatio().timeout(
        const Duration(seconds: 4),
      );
      if (!mounted) return;
      setState(() => _aspectRatio = ratio);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        // A missing or unreadable file must not leave the screen spinning
        // forever; A4 proportions keep the editor usable for a retake.
        _aspectRatio ??= 1 / 1.4142;
        _error = 'The captured image could not be read. $error';
      });
    }
  }

  Future<double> _decodeAspectRatio() async {
    final bytes = await File(widget.imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1024);
    final frame = await codec.getNextFrame();
    final ratio = frame.image.width / frame.image.height;
    frame.image.dispose();
    codec.dispose();
    return ratio;
  }

  /// Asks Android for the document quad. Returns the full-frame fallback when
  /// the platform bridge is unavailable, so the screen always stays usable.
  Future<void> _detectCorners() async {
    if (_busy) return;
    setState(() {
      _detecting = true;
      _detectionFailed = false;
      _error = null;
    });

    List<double>? detected;
    try {
      detected = await ImageTools.detectDocumentCorners(
        sourcePath: widget.imagePath,
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      detected = null;
    }

    if (!mounted) return;
    if (_isUsableQuad(detected)) {
      setState(() {
        _detecting = false;
        _detectionFailed = false;
        _corners = List<double>.of(detected!);
      });
    } else {
      setState(() {
        _detecting = false;
        _detectionFailed = true;
      });
    }
  }

  bool _isUsableQuad(List<double>? quad) {
    if (quad == null || quad.length != 8) return false;
    for (final value in quad) {
      if (!value.isFinite || value < 0 || value > 1) return false;
    }
    return _quadArea(quad) > 0.02 && _isConvexQuad(quad);
  }

  bool _isConvexQuad(List<double> quad) {
    var sign = 0.0;
    for (var index = 0; index < 4; index++) {
      final a = index * 2;
      final b = ((index + 1) % 4) * 2;
      final c = ((index + 2) % 4) * 2;
      final cross =
          (quad[b] - quad[a]) * (quad[c + 1] - quad[b + 1]) -
          (quad[b + 1] - quad[a + 1]) * (quad[c] - quad[b]);
      if (cross.abs() < 1e-6) return false;
      if (sign == 0.0) {
        sign = cross;
      } else if ((cross > 0) != (sign > 0)) {
        return false;
      }
    }
    return true;
  }

  double _quadArea(List<double> quad) {
    var area = 0.0;
    for (var index = 0; index < 4; index++) {
      final next = (index + 1) % 4;
      area +=
          quad[index * 2] * quad[next * 2 + 1] -
          quad[next * 2] * quad[index * 2 + 1];
    }
    return area.abs() / 2;
  }

  void _resetCorners() {
    if (_busy) return;
    setState(() => _corners = List<double>.of(_defaultCorners));
  }

  void _moveCorner(int index, Offset delta, Size size) {
    final next = List<double>.of(_corners);
    next[index * 2] =
        (_corners[index * 2] + delta.dx / size.width).clamp(0.0, 1.0);
    next[index * 2 + 1] =
        (_corners[index * 2 + 1] + delta.dy / size.height).clamp(0.0, 1.0);
    // A fresh list is essential: the painter compares corners by value, and
    // mutating the old list in place would leave the overlay behind.
    setState(() => _corners = next);
  }

  /// Builds a screen-sized filtered copy so the preview is cheap on a
  /// low-end phone. The full-resolution filter is applied on accept.
  Future<void> _setFilter(ScanFilter filter) async {
    if (_busy || filter == _filter) return;

    final previous = _previewPath;
    final token = ++_previewToken;
    setState(() {
      _filter = filter;
      _previewPath = null;
      _previewFilter = null;
      _previewBusy = filter != ScanFilter.original;
      _error = null;
    });
    if (previous != null) {
      unawaited(File(previous).delete().then((_) {}, onError: (Object _) {}));
    }
    if (filter == ScanFilter.original) return;

    try {
      final directory = Directory(widget.sessionDirectory);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      final output = p.join(
        widget.sessionDirectory,
        'preview_${_fileToken}_${token}_${filter.key}.jpg',
      );
      final written = await ImageTools.filterPreview(
        sourcePath: widget.imagePath,
        outputPath: output,
        filter: filter.key,
      );
      if (!mounted || token != _previewToken) {
        if (written != null && written != widget.imagePath) {
          unawaited(
            File(written).delete().then((_) {}, onError: (Object _) {}),
          );
        }
        return;
      }
      setState(() {
        _previewBusy = false;
        if (written != null) {
          _previewPath = written;
          _previewFilter = filter;
        } else {
          _error =
              'The ${filter.label} preview could not be built. The filter '
              'will still be applied when you save.';
        }
      });
    } catch (error) {
      if (!mounted || token != _previewToken) return;
      setState(() {
        _previewBusy = false;
        _error =
            'The ${filter.label} preview could not be built. The filter will '
            'still be applied when you save. $error';
      });
    }
  }

  Future<void> _accept() async {
    if (_busy) return;
    if (!_isConvexQuad(_corners) || _quadArea(_corners) < 0.005) {
      setState(() {
        _error = 'Adjust the four corners so the edges do not cross.';
      });
      return;
    }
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
        'page_$_fileToken.jpg',
      );
      // Android warps the quad into a rectangle, applies the chosen filter at
      // full resolution and writes the JPEG directly, so neither a
      // full-resolution page nor a filtered copy enters the Dart heap.
      final written = await ImageTools.rectifyQuad(
        sourcePath: widget.imagePath,
        outputPath: target,
        corners: _corners,
        filter: _filter.key,
      );
      if (!mounted) return;
      if (written == null) {
        setState(() {
          _busy = false;
          _error = 'The page could not be straightened. Try a sharper photo.';
        });
        return;
      }
      await _cleanupPreviews();
      if (!mounted) return;
      Navigator.of(context).pop(written);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'The page could not be corrected. $error';
      });
    }
  }

  /// Removes the temporary preview JPEGs for this page.
  Future<void> _cleanupPreviews() async {
    try {
      final directory = Directory(widget.sessionDirectory);
      if (!await directory.exists()) return;
      final prefix = 'preview_${_fileToken}_';
      await for (final entry in directory.list()) {
        if (entry is File && p.basename(entry.path).startsWith(prefix)) {
          await entry.delete().then((_) {}, onError: (Object _) {});
        }
      }
    } catch (_) {
      // Previews are cache; failing to delete one must never block a scan.
    }
  }

  String get _statusText {
    if (_detecting) return 'Looking for the page edges…';
    if (_detectionFailed) {
      return 'No clear page edge found. Drag the four corners to the paper.';
    }
    return 'Page edges detected. Drag a corner to correct them.';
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
          IconButton(
            onPressed: (_busy || _detecting) ? null : _detectCorners,
            tooltip: 'Detect page edges',
            icon: _detecting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: TroveColors.inversePrimary,
                    ),
                  )
                : const Icon(Icons.auto_fix_high_outlined, size: 20),
          ),
          TextButton(
            onPressed: _busy ? null : _resetCorners,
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
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: _pageImage(),
                                ),
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _QuadPainter(corners: _corners),
                                  ),
                                ),
                                for (var index = 0; index < 4; index++)
                                  Positioned(
                                    left:
                                        _corners[index * 2] * canvas.width - 22,
                                    top:
                                        _corners[index * 2 + 1] *
                                            canvas.height -
                                        22,
                                    child: GestureDetector(
                                      key: ValueKey<String>(
                                        'corner-handle-$index',
                                      ),
                                      behavior: HitTestBehavior.opaque,
                                      onPanUpdate: (details) => _moveCorner(
                                        index,
                                        details.delta,
                                        canvas,
                                      ),
                                      child: const _CornerHandle(),
                                    ),
                                  ),
                                if (_previewBusy)
                                  Positioned(
                                    left: 0,
                                    right: 0,
                                    bottom: 12,
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.6,
                                          ),
                                          borderRadius: TroveRadius.borderSm,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.6,
                                                color: TroveColors.primaryFixed,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'Building preview',
                                              style: TroveTypography.labelSm
                                                  .copyWith(
                                                    color: TroveColors
                                                        .inverseOnSurface,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
                    'FILTER',
                    style: TroveTypography.labelSm.copyWith(
                      color: TroveColors.inverseOnSurface.withValues(
                        alpha: 0.72,
                      ),
                      letterSpacing: 0.9,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: ScanFilter.values.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final filter = ScanFilter.values[index];
                        return _FilterOption(
                          filter: filter,
                          selected: filter == _filter,
                          onTap: _busy ? null : () => _setFilter(filter),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _statusText,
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

  Widget _pageImage() {
    final preview = _previewFilter == _filter ? _previewPath : null;
    final path = preview ?? widget.imagePath;
    return Image.file(
      File(path),
      fit: BoxFit.fill,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stack) => const ColoredBox(
        color: TroveColors.inverseSurface,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            size: 32,
            color: TroveColors.primaryFixed,
          ),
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

class _FilterOption extends StatelessWidget {
  const _FilterOption({
    required this.filter,
    required this.selected,
    required this.onTap,
  });

  final ScanFilter filter;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '${filter.label} filter. ${filter.description}',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected
                ? TroveColors.brandAccent
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: TroveRadius.borderSm,
            border: Border.all(
              color: selected
                  ? TroveColors.brandAccent
                  : TroveColors.onSurfaceVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                filter.icon,
                size: 15,
                color: selected
                    ? TroveColors.onPrimary
                    : TroveColors.inverseOnSurface,
              ),
              const SizedBox(width: 6),
              Text(
                filter.label,
                style: TroveTypography.labelMd.copyWith(
                  color: selected
                      ? TroveColors.onPrimary
                      : TroveColors.inverseOnSurface,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CornerHandle extends StatelessWidget {
  const _CornerHandle();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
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
        Offset(
          corners[index * 2] * size.width,
          corners[index * 2 + 1] * size.height,
        ),
    ];

    final quad = Path()..addPolygon(points, true);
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
  bool shouldRepaint(_QuadPainter oldDelegate) =>
      !listEquals(oldDelegate.corners, corners);
}
