import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:trove/data/pdf/pdf_generator.dart';
import 'package:trove/data/storage/document_file_store.dart';
import 'package:trove/data/storage/storage_paths.dart';

/// A real PNG produced by the engine, so the PDF writer has to embed genuine
/// image bytes rather than a stub.
Future<Uint8List> pageImage({int width = 320, int height = 420}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..color = const ui.Color(0xFFFBF9F5),
  );
  canvas.drawRect(
    ui.Rect.fromLTWH(8, 8, width - 16.0, height - 16.0),
    ui.Paint()
      ..color = const ui.Color(0xFF974221)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 6,
  );
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('builds a PDF from page images', () async {
    final pdf = await PdfGenerator.buildPdf(<Uint8List>[await pageImage()]);

    expect(pdf.length, greaterThan(500));
    // Every PDF starts with the %PDF- header and ends with the EOF marker.
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(String.fromCharCodes(pdf).contains('%%EOF'), isTrue);
  });

  test('a multi-page document is larger than a single-page one', () async {
    final page = await pageImage();
    final single = await PdfGenerator.buildPdf(<Uint8List>[page]);
    final triple = await PdfGenerator.buildPdf(
      <Uint8List>[page, page, page],
    );

    expect(triple.length, greaterThan(single.length));
  });

  test('rejects an empty page list', () async {
    expect(
      () => PdfGenerator.buildPdf(const <Uint8List>[]),
      throwsA(isA<ArgumentError>()),
    );
  });

  group('file names', () {
    test('slugify produces filesystem-safe names', () {
      expect(
        DocumentFileStore.slugify('Electricity Bill / August'),
        'electricity-bill-august',
      );
      expect(DocumentFileStore.slugify('  Marksheet 2026  '), 'marksheet-2026');
      expect(DocumentFileStore.slugify('!!!'), 'document');
      expect(DocumentFileStore.slugify('Café résumé'), 'caf-r-sum');
    });

    test('a long name is truncated without a trailing dash', () {
      final slug = DocumentFileStore.slugify('a' * 80);
      expect(slug.length, 48);
      expect(slug.endsWith('-'), isFalse);
    });

    test('file name combines the slug with a stable id prefix', () {
      final store = DocumentFileStore(
        TroveStoragePaths(rootDirectory: '/tmp/trove'),
      );
      expect(
        store.fileNameFor(
          id: '3f2a9c10-aaaa-bbbb-cccc-000000000000',
          displayName: 'Rent Agreement',
        ),
        'rent-agreement-3f2a9c10.pdf',
      );
    });

    test('two documents with the same name get different files', () {
      final store = DocumentFileStore(
        TroveStoragePaths(rootDirectory: '/tmp/trove'),
      );
      final first = store.fileNameFor(id: 'aaaaaaaa-1', displayName: 'Bill');
      final second = store.fileNameFor(id: 'bbbbbbbb-2', displayName: 'Bill');
      expect(first, isNot(second));
    });
  });
}
