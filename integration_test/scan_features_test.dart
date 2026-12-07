import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:trove/core/scan_filters.dart';
import 'package:trove/core/theme.dart';
import 'package:trove/data/pdf/pdf_generator.dart';
import 'package:trove/data/platform/image_tools.dart';
import 'package:trove/data/platform/pdf_preview.dart';
import 'package:trove/data/storage/storage_paths.dart';
import 'package:trove/screens/corner_edit_screen.dart';

/// On-device tests for automatic page detection and the four page filters.
///
/// These exercise the real Android bridge (`BitmapFactory`, the luminance
/// detector, `Matrix.setPolyToPoly`, `Bitmap.compress`) and Android's
/// `PdfRenderer`, which cannot run on the host. Run with:
/// `flutter test integration_test/scan_features_test.dart -d <device>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory session;

  setUpAll(() async {
    session = Directory(
      await TroveStoragePaths.scanSessionDirectory('scan_features'),
    );
    await session.create(recursive: true);
  });

  testWidgets('detects a full-page document', (tester) async {
    final source = await _writePage(session, 'full', rotation: 0);
    final corners = await ImageTools.detectDocumentCorners(sourcePath: source);

    expect(corners, isNotNull);
    expect(corners, hasLength(8));

    // The synthetic page occupies 6.67%…93.33% of the frame.
    _expectCorner(corners!, 0, 0.0667, 0.0667);
    _expectCorner(corners, 1, 0.9333, 0.0667);
    _expectCorner(corners, 2, 0.9333, 0.9333);
    _expectCorner(corners, 3, 0.0667, 0.9333);
  });

  testWidgets('detects a slightly rotated document', (tester) async {
    const degrees = 8.0;
    final radians = degrees * math.pi / 180;
    final source = await _writePage(
      session,
      'rotated',
      rotation: radians,
      insetX: 100,
      insetY: 100,
    );
    final corners = await ImageTools.detectDocumentCorners(sourcePath: source);

    expect(corners, isNotNull);
    expect(corners, hasLength(8));

    final expected = _rotatedPageCorners(
      900,
      1200,
      radians,
      insetX: 100,
      insetY: 100,
    );
    for (var index = 0; index < 4; index++) {
      _expectCorner(
        corners!,
        index,
        expected[index * 2] / 900,
        expected[index * 2 + 1] / 1200,
        0.05,
      );
    }
  });

  testWidgets('a missing image reports no corners instead of throwing', (
    tester,
  ) async {
    final corners = await ImageTools.detectDocumentCorners(
      sourcePath: '${session.path}${Platform.pathSeparator}missing.jpg',
    );
    expect(corners, isNull);
  });

  testWidgets('all four filters produce usable page images', (tester) async {
    final source = await _writePage(session, 'filters', rotation: 0);

    Uint8List? original;
    for (final filter in ScanFilter.values) {
      final output =
          '${session.path}${Platform.pathSeparator}filter_${filter.key}.jpg';
      final written = await ImageTools.rectifyQuad(
        sourcePath: source,
        outputPath: output,
        corners: const <double>[0, 0, 1, 0, 1, 1, 0, 1],
        filter: filter.key,
      );
      expect(written, isNotNull, reason: '${filter.label} should be written');

      final bytes = await File(written!).readAsBytes();
      expect(bytes.length, greaterThan(256));
      expect(
        String.fromCharCodes(bytes.take(2)),
        '\u00ff\u00d8',
        reason: '${filter.label} is a JPEG',
      );

      if (filter == ScanFilter.original) {
        original = bytes;
      } else {
        expect(bytes, isNot(original), reason: '${filter.label} is filtered');
      }

      if (filter == ScanFilter.grayscale) {
        await _expectGrayscale(bytes);
      } else if (filter == ScanFilter.blackWhite) {
        await _expectBlackAndWhite(bytes);
      } else if (filter == ScanFilter.enhanced) {
        await _expectEnhanced(bytes, original!);
      }
    }
  });

  testWidgets('filter previews are generated for the editor', (tester) async {
    final source = await _writePage(session, 'preview', rotation: 0);
    final output =
        '${session.path}${Platform.pathSeparator}preview_grayscale.jpg';

    final written = await ImageTools.filterPreview(
      sourcePath: source,
      outputPath: output,
      filter: ScanFilter.grayscale.key,
      width: 480,
    );
    expect(written, isNotNull);
    final bytes = await File(written!).readAsBytes();
    await _expectGrayscale(bytes);
  });

  testWidgets('previews a filter when the source needs no downscale', (
    tester,
  ) async {
    // A small capture is decoded without the extra createScaledBitmap step,
    // which used to hand an immutable bitmap to the filter.
    final source = await _writePage(
      session,
      'small',
      rotation: 0,
      width: 480,
      height: 640,
      insetX: 30,
      insetY: 40,
    );
    final output =
        '${session.path}${Platform.pathSeparator}preview_small_bw.jpg';

    final written = await ImageTools.filterPreview(
      sourcePath: source,
      outputPath: output,
      filter: ScanFilter.blackWhite.key,
      width: 900,
    );
    expect(written, isNotNull);
    await _expectBlackAndWhite(await File(written!).readAsBytes());
  });

  testWidgets('a multi-page PDF keeps one filter per page', (tester) async {
    final source = await _writePage(session, 'multipage', rotation: 0);

    final pages = <Uint8List>[];
    for (final filter in <ScanFilter>[
      ScanFilter.grayscale,
      ScanFilter.blackWhite,
    ]) {
      final output =
          '${session.path}${Platform.pathSeparator}multi_${filter.key}.jpg';
      final written = await ImageTools.rectifyQuad(
        sourcePath: source,
        outputPath: output,
        corners: const <double>[0, 0, 1, 0, 1, 1, 0, 1],
        filter: filter.key,
      );
      expect(written, isNotNull);
      pages.add(await File(written!).readAsBytes());
    }

    final pdf = await PdfGenerator.buildPdf(pages);
    final target = '${session.path}${Platform.pathSeparator}multi_filter.pdf';
    await File(target).writeAsBytes(pdf, flush: true);

    expect(await PdfPreviewService.pageCount(target), 2);

    // Verify the rendered PDF pages reflect each page's chosen filter.
    final rendered0 = await PdfPreviewService.renderPage(
      target,
      index: 0,
      width: 480,
    );
    final rendered1 = await PdfPreviewService.renderPage(
      target,
      index: 1,
      width: 480,
    );
    expect(rendered0, isNotNull);
    expect(rendered1, isNotNull);
    await _expectGrayscale(await File(rendered0!).readAsBytes());
    // PdfRenderer downscales the A4 page to 480px with anti-aliasing at glyph
    // edges; verify the rendered page remains neutral and overwhelmingly B&W.
    await _expectBlackAndWhiteRendered(await File(rendered1!).readAsBytes());
  });

  testWidgets('detects and straightens a perspective-distorted document', (
    tester,
  ) async {
    const quad = <double>[180, 140, 720, 140, 830, 1080, 70, 1080];
    final source = await _writePolygonPage(session, 'trapezoid', quad);
    final corners = await ImageTools.detectDocumentCorners(sourcePath: source);

    expect(corners, isNotNull);
    expect(corners, hasLength(8));
    for (var index = 0; index < 4; index++) {
      _expectCorner(
        corners!,
        index,
        quad[index * 2] / 900,
        quad[index * 2 + 1] / 1200,
        0.045,
      );
    }

    final rectified = '${session.path}${Platform.pathSeparator}rectified_trap.jpg';
    final written = await ImageTools.rectifyQuad(
      sourcePath: source,
      outputPath: rectified,
      corners: corners!,
    );
    expect(written, isNotNull);

    // After perspective correction, corners should align to bright paper, not
    // the dark desk outside the trapezoid.
    final image = await _decode(await File(written!).readAsBytes());
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final bytes = data!.buffer.asUint8List();
    final sampleOffset = (20 * image.width + 20) * 4;
    expect(bytes[sampleOffset], greaterThan(200));
    image.dispose();
  });

  testWidgets('handles uneven lighting and shadow without flooding B&W', (
    tester,
  ) async {
    final source = await _writeShadowedPage(session, 'shadowed');
    final corners = await ImageTools.detectDocumentCorners(sourcePath: source);

    expect(corners, isNotNull);
    _expectCorner(corners!, 0, 60 / 900, 80 / 1200, 0.05);
    _expectCorner(corners, 1, 840 / 900, 80 / 1200, 0.05);
    _expectCorner(corners, 2, 840 / 900, 1120 / 1200, 0.05);
    _expectCorner(corners, 3, 60 / 900, 1120 / 1200, 0.05);

    final bwPath = '${session.path}${Platform.pathSeparator}shadowed_bw.jpg';
    final written = await ImageTools.rectifyQuad(
      sourcePath: source,
      outputPath: bwPath,
      corners: corners,
      filter: ScanFilter.blackWhite.key,
    );
    expect(written, isNotNull);

    final bwBytes = await File(written!).readAsBytes();
    await _expectBlackAndWhite(bwBytes);

    // Verify the shadowed right half's paper background stays mostly white.
    final image = await _decode(bwBytes);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    final rgba = data!.buffer.asUint8List();
    var whiteCount = 0;
    var samples = 0;
    for (var y = image.height ~/ 4; y < image.height * 3 ~/ 4; y += 8) {
      for (var x = image.width * 2 ~/ 3; x < image.width - 20; x += 8) {
        final offset = (y * image.width + x) * 4;
        if (rgba[offset] >= 240) whiteCount++;
        samples++;
      }
    }
    expect(whiteCount / samples, greaterThan(0.75));
    image.dispose();
  });

  testWidgets('detects a document with dark border and near-full frame', (
    tester,
  ) async {
    final bordered = await _writePage(
      session,
      'bordered',
      rotation: 0,
      borderWidth: 10,
      borderColor: const ui.Color(0xFF1E1E1E),
    );
    final borderedCorners = await ImageTools.detectDocumentCorners(
      sourcePath: bordered,
    );
    expect(borderedCorners, isNotNull);
    _expectCorner(borderedCorners!, 0, 60 / 900, 80 / 1200, 0.045);
    _expectCorner(borderedCorners, 2, 840 / 900, 1120 / 1200, 0.045);

    final nearFull = await _writePage(
      session,
      'near_full',
      rotation: 0,
      insetX: 30,
      insetY: 40,
    );
    final nearFullCorners = await ImageTools.detectDocumentCorners(
      sourcePath: nearFull,
    );
    expect(nearFullCorners, isNotNull);
    _expectCorner(nearFullCorners!, 0, 30 / 900, 40 / 1200, 0.045);
    _expectCorner(nearFullCorners, 2, 870 / 900, 1160 / 1200, 0.045);
  });

  testWidgets('blank uniform image returns null safely', (tester) async {
    final blank = await _writeBlank(session, 'blank');
    final corners = await ImageTools.detectDocumentCorners(sourcePath: blank);
    expect(corners, isNull);
  });

  testWidgets('respects EXIF 90-degree orientation across detect, preview, rectify', (
    tester,
  ) async {
    // Draw a landscape raw image (1200x900) containing a portrait page once
    // rotated 90 degrees clockwise.
    final rawPng = await _writePage(
      session,
      'exif_raw',
      rotation: 0,
      width: 1200,
      height: 900,
      insetX: 90,
      insetY: 70,
    );
    final rawJpg = '${session.path}${Platform.pathSeparator}exif_plain.jpg';
    await ImageTools.rectifyQuad(
      sourcePath: rawPng,
      outputPath: rawJpg,
      corners: const <double>[0, 0, 1, 0, 1, 1, 0, 1],
      maxWidth: 1200,
    );
    final exifPath = '${session.path}${Platform.pathSeparator}exif_rot90.jpg';
    final plainBytes = await File(rawJpg).readAsBytes();
    await File(exifPath).writeAsBytes(
      _withExifOrientation90(plainBytes),
      flush: true,
    );

    final corners = await ImageTools.detectDocumentCorners(
      sourcePath: exifPath,
    );
    expect(corners, isNotNull);

    // Upright dimensions are 900x1200 (swapped from raw 1200x900).
    final previewPath =
        '${session.path}${Platform.pathSeparator}exif_preview.jpg';
    final preview = await ImageTools.filterPreview(
      sourcePath: exifPath,
      outputPath: previewPath,
      filter: ScanFilter.grayscale.key,
      width: 600,
    );
    expect(preview, isNotNull);
    final previewImg = await _decode(await File(preview!).readAsBytes());
    expect(previewImg.height, greaterThan(previewImg.width));
    previewImg.dispose();

    final rectPath = '${session.path}${Platform.pathSeparator}exif_rect.jpg';
    final rectified = await ImageTools.rectifyQuad(
      sourcePath: exifPath,
      outputPath: rectPath,
      corners: corners!,
      filter: ScanFilter.enhanced.key,
    );
    expect(rectified, isNotNull);
    final rectImg = await _decode(await File(rectified!).readAsBytes());
    expect(rectImg.height, greaterThan(rectImg.width));
    rectImg.dispose();
  });

  testWidgets('editor pre-fills detected corners and stays adjustable', (
    tester,
  ) async {
    final source = await _writePage(session, 'editor', rotation: 0);

    await tester.pumpWidget(
      MaterialApp(
        theme: TroveTheme.light,
        home: CornerEditScreen(
          imagePath: source,
          sessionDirectory: session.path,
          pageNumber: 42,
        ),
      ),
    );

    // Wait for the aspect-ratio decode and the platform detector to finish;
    // the handles only exist once both have produced a layout.
    for (
      var attempt = 0;
      attempt < 60 && _cornerHandles().evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.textContaining('edges'), findsWidgets);
    expect(find.text('Use this page'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);
    expect(find.text('B&W'), findsOneWidget);
    expect(find.text('Enhanced'), findsOneWidget);
    expect(_cornerHandles(), findsNWidgets(4));

    await tester.drag(_cornerHandles().first, const Offset(18, 12));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

Finder _cornerHandles() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('corner-handle-'),
);

/// Draws a light page on a dark desk with text-like lines and writes it as PNG.
Future<String> _writePage(
  Directory directory,
  String name, {
  required double rotation,
  double insetX = 60,
  double insetY = 80,
  int width = 900,
  int height = 1200,
  double borderWidth = 2,
  ui.Color borderColor = const ui.Color(0xFFC9C4BA),
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF383838),
  );
  canvas.save();
  if (rotation != 0) {
    canvas.translate(width / 2, height / 2);
    canvas.rotate(rotation);
    canvas.translate(-width / 2, -height / 2);
  }

  final page = ui.Rect.fromLTWH(
    insetX,
    insetY,
    width - insetX * 2,
    height - insetY * 2,
  );
  canvas.drawRect(page, ui.Paint()..color = const ui.Color(0xFFFDFCF8));
  canvas.drawRect(
    page,
    ui.Paint()
      ..color = borderColor
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = borderWidth,
  );

  final ink = ui.Paint()..color = const ui.Color(0xFF2B2B2B);
  for (var line = 0; line < 21; line++) {
    final top = insetY + 60 + line * 40.0;
    if (top + 9 >= height - insetY - 20) break;
    final right = line.isEven ? width - insetX - 55 : width - insetX - 125;
    if (right <= insetX + 55) continue;
    canvas.drawRect(
      ui.Rect.fromLTRB(insetX + 55, top, right, top + 9),
      ink,
    );
  }
  canvas.restore();

  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${directory.path}${Platform.pathSeparator}$name.png');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file.path;
}

Future<String> _writePolygonPage(
  Directory directory,
  String name,
  List<double> quad, {
  int width = 900,
  int height = 1200,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF343434),
  );
  final path = ui.Path()
    ..moveTo(quad[0], quad[1])
    ..lineTo(quad[2], quad[3])
    ..lineTo(quad[4], quad[5])
    ..lineTo(quad[6], quad[7])
    ..close();
  canvas.drawPath(path, ui.Paint()..color = const ui.Color(0xFFFDFCF8));

  canvas.save();
  canvas.clipPath(path);
  final ink = ui.Paint()..color = const ui.Color(0xFF2B2B2B);
  for (var line = 0; line < 18; line++) {
    final top = 210 + line * 44.0;
    canvas.drawRect(ui.Rect.fromLTRB(220, top, 680, top + 9), ink);
  }
  canvas.restore();

  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${directory.path}${Platform.pathSeparator}$name.png');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file.path;
}

Future<String> _writeShadowedPage(
  Directory directory,
  String name, {
  int width = 900,
  int height = 1200,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF4A4A4A),
  );
  const page = ui.Rect.fromLTWH(60, 80, 780, 1040);
  canvas.drawRect(page, ui.Paint()..color = const ui.Color(0xFFFDFCF8));

  final ink = ui.Paint()..color = const ui.Color(0xFF222222);
  for (var line = 0; line < 20; line++) {
    final top = 140 + line * 44.0;
    canvas.drawRect(ui.Rect.fromLTRB(120, top, 780, top + 10), ink);
  }

  // Cast a strong shadow across the right half of the entire frame.
  canvas.drawRect(
    ui.Rect.fromLTWH(width / 2, 0, width / 2, height.toDouble()),
    ui.Paint()..color = const ui.Color(0x99000000),
  );

  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${directory.path}${Platform.pathSeparator}$name.png');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file.path;
}

Future<String> _writeBlank(
  Directory directory,
  String name, {
  int width = 480,
  int height = 640,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFCCCCCC),
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final file = File('${directory.path}${Platform.pathSeparator}$name.png');
  await file.writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return file.path;
}

Uint8List _withExifOrientation90(Uint8List jpegBytes) {
  if (jpegBytes.length < 2 || jpegBytes[0] != 0xFF || jpegBytes[1] != 0xD8) {
    throw ArgumentError('Expected JPEG bytes');
  }
  const exifSegment = <int>[
    0xFF, 0xE1, // APP1
    0x00, 0x22, // length = 34 bytes
    0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif\0\0"
    0x4D, 0x4D, // Big-endian TIFF
    0x00, 0x2A, // Magic 42
    0x00, 0x00, 0x00, 0x08, // IFD0 offset = 8
    0x00, 0x01, // 1 entry
    0x01, 0x12, // Tag Orientation
    0x00, 0x03, // Type SHORT
    0x00, 0x00, 0x00, 0x01, // Count 1
    0x00, 0x06, 0x00, 0x00, // Value 6 (ROTATE_90)
    0x00, 0x00, 0x00, 0x00, // Next IFD = 0
  ];
  final builder = BytesBuilder(copy: false)
    ..add(jpegBytes.sublist(0, 2))
    ..add(exifSegment)
    ..add(jpegBytes.sublist(2));
  return builder.toBytes();
}

List<double> _rotatedPageCorners(
  double width,
  double height,
  double radians, {
  double insetX = 60,
  double insetY = 80,
}) {
  final centreX = width / 2;
  final centreY = height / 2;
  final points = <double>[
    insetX,
    insetY,
    width - insetX,
    insetY,
    width - insetX,
    height - insetY,
    insetX,
    height - insetY,
  ];
  final cos = math.cos(radians);
  final sin = math.sin(radians);
  final rotated = <double>[];
  for (var index = 0; index < 4; index++) {
    final dx = points[index * 2] - centreX;
    final dy = points[index * 2 + 1] - centreY;
    rotated
      ..add(centreX + dx * cos - dy * sin)
      ..add(centreY + dx * sin + dy * cos);
  }
  return rotated;
}

void _expectCorner(
  List<double> corners,
  int index,
  double x,
  double y, [
  double tolerance = 0.035,
]) {
  expect(
    corners[index * 2],
    closeTo(x, tolerance),
    reason: 'corner $index x',
  );
  expect(
    corners[index * 2 + 1],
    closeTo(y, tolerance),
    reason: 'corner $index y',
  );
}

Future<ui.Image> _decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

Future<void> _expectGrayscale(Uint8List bytes) async {
  final image = await _decode(bytes);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixels = data!.buffer.asUint8List();
  for (var index = 0; index < pixels.length; index += 4 * 211) {
    // JPEG round-trips can move a neutral channel by a unit or two.
    expect(pixels[index], closeTo(pixels[index + 1], 2));
    expect(pixels[index + 1], closeTo(pixels[index + 2], 2));
  }
  image.dispose();
}

Future<void> _expectBlackAndWhite(Uint8List bytes) async {
  final image = await _decode(bytes);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixels = data!.buffer.asUint8List();
  for (var index = 0; index < pixels.length; index += 4 * 211) {
    final value = pixels[index];
    // JPEG ringing near glyph edges is expected; ink and paper stay at the
    // ends of the range.
    expect(
      value <= 8 || value >= 247,
      isTrue,
      reason: 'B&W pixel $index=$value',
    );
  }
  image.dispose();
}

Future<void> _expectBlackAndWhiteRendered(Uint8List bytes) async {
  final image = await _decode(bytes);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixels = data!.buffer.asUint8List();
  var extreme = 0;
  var samples = 0;
  for (var index = 0; index < pixels.length; index += 4 * 47) {
    expect(pixels[index], closeTo(pixels[index + 1], 2));
    expect(pixels[index + 1], closeTo(pixels[index + 2], 2));
    final value = pixels[index];
    if (value <= 20 || value >= 235) extreme++;
    samples++;
  }
  expect(extreme / samples, greaterThan(0.90));
  image.dispose();
}

Future<void> _expectEnhanced(Uint8List bytes, Uint8List original) async {
  final image = await _decode(bytes);
  final originalImage = await _decode(original);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final originalData = await originalImage.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  expect(data!.lengthInBytes, originalData!.lengthInBytes);
  expect(
    data.buffer.asUint8List(),
    isNot(originalData.buffer.asUint8List()),
  );
  image.dispose();
  originalImage.dispose();
}
