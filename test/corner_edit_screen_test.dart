import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:trove/core/theme.dart';
import 'package:trove/screens/corner_edit_screen.dart';

/// Host-side checks for the manual fallback. The Android bridge does not exist
/// here, so detection reports failure and the editor must fall back to its
/// default corner inset instead of hanging or crashing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.trove.trove/intents');
  late Directory temp;
  late String pagePath;

  setUpAll(() async {
    // The bitmap bridge only exists on Android. Answer every request with a
    // failure so the Dart fallbacks are what these tests exercise.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);

    temp = await Directory.systemTemp.createTemp('trove_corner_test');
    pagePath = p.join(temp.path, 'page.png');
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 600, 800),
      Paint()..color = const Color(0xFF3A3A3A),
    );
    canvas.drawRect(
      const Rect.fromLTWH(40, 50, 520, 700),
      Paint()..color = const Color(0xFFF7F4EC),
    );
    final image = await recorder.endRecording().toImage(600, 800);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await File(pagePath).writeAsBytes(data!.buffer.asUint8List());
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    try {
      if (temp.existsSync()) await temp.delete(recursive: true);
    } catch (_) {
      // Windows keeps the previewed PNG open; the temp folder is disposable.
    }
  });

  testWidgets('falls back to the default corners when detection is absent', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TroveTheme.light,
        home: CornerEditScreen(
          imagePath: pagePath,
          sessionDirectory: temp.path,
          pageNumber: 7,
        ),
      ),
    );

    // The aspect ratio is read on the host codec; detection fails because no
    // platform channel is registered.
    await tester.pump();
    // The host image codec may never answer inside the test zone; the editor's
    // four-second guard then falls back to A4 proportions.
    await tester.pump(const Duration(seconds: 5));

    expect(
      find.textContaining('No clear page edge found'),
      findsOneWidget,
    );
    expect(find.text('Use this page'), findsOneWidget);
    expect(find.text('Original'), findsOneWidget);

    expect(_cornerHandles(), findsNWidgets(4));

    // Dragging a corner adjusts the quad and never throws.
    await tester.drag(_cornerHandles().first, const Offset(24, 18));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Reset restores the defaults.
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('filters remain switchable and Original returns the page', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TroveTheme.light,
        home: CornerEditScreen(
          imagePath: pagePath,
          sessionDirectory: temp.path,
          pageNumber: 8,
        ),
      ),
    );
    await tester.pump();
    // The host image codec may never answer inside the test zone; the editor's
    // four-second guard then falls back to A4 proportions.
    await tester.pump(const Duration(seconds: 5));

    await tester.tap(find.text('Grayscale'));
    await _flushRealAsync(tester);
    // No platform bridge: the preview fails, but the editor must stay usable
    // and the error must be explained rather than thrown.
    expect(tester.takeException(), isNull);
    expect(find.textContaining('preview could not be built'), findsOneWidget);

    await tester.tap(find.text('Original'));
    await _flushRealAsync(tester);
    expect(find.textContaining('preview could not be built'), findsNothing);

    await tester.tap(find.text('B&W'));
    await _flushRealAsync(tester);
    await tester.tap(find.text('Enhanced'));
    await _flushRealAsync(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('crossed corners are rejected cleanly before native rectify', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TroveTheme.light,
        home: CornerEditScreen(
          imagePath: pagePath,
          sessionDirectory: temp.path,
          pageNumber: 9,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    // Drag the top-left handle past the bottom-right area so the quad crosses.
    final canvasSize = tester.getSize(find.byType(LayoutBuilder));
    await tester.drag(
      _cornerHandles().first,
      Offset(canvasSize.width * 0.9, canvasSize.height * 0.9),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Use this page'));
    await tester.pump();

    expect(
      find.textContaining('edges do not cross'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a missing image path stays usable without throwing', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: TroveTheme.light,
        home: CornerEditScreen(
          imagePath: p.join(temp.path, 'does_not_exist.png'),
          sessionDirectory: temp.path,
          pageNumber: 10,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));

    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(find.text('Retake'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// Lets real (non-fake) I/O and decoder work complete, then draws the result.
Future<void> _flushRealAsync(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pump();
}

Finder _cornerHandles() => find.byWidgetPredicate(
  (widget) =>
      widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('corner-handle-'),
);
