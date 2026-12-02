import 'dart:isolate';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// PDF construction.
///
/// Assembly runs on a background isolate: a ten-page scan is several megabytes
/// of image data, and that work must not block the UI thread while the save
/// button shows its spinner.
class PdfGenerator {
  PdfGenerator._();

  /// Turns one JPEG per page into a single PDF.
  ///
  /// Each page is placed on an A4 sheet, scaled to fit without cropping, so a
  /// phone photo keeps its aspect ratio regardless of orientation.
  static Future<Uint8List> buildPdf(List<Uint8List> pages) {
    if (pages.isEmpty) {
      throw ArgumentError.value(pages, 'pages', 'A PDF needs at least one page');
    }
    return Isolate.run(() => _buildPdfSync(pages));
  }
}

Future<Uint8List> _buildPdfSync(List<Uint8List> pages) async {
  final document = pw.Document(
    title: 'TROVE scan',
    producer: 'TROVE',
    creator: 'TROVE',
  );

  for (final bytes in pages) {
    final image = pw.MemoryImage(bytes);
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (context) => pw.Container(
          color: PdfColors.white,
          child: pw.Padding(
            padding: const pw.EdgeInsets.all(8),
            child: pw.Center(
              child: pw.Image(image, fit: pw.BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  return Uint8List.fromList(await document.save());
}
