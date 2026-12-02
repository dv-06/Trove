import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:trove/app.dart';
import 'package:trove/data/platform/image_tools.dart';
import 'package:trove/data/platform/pdf_preview.dart';
import 'package:trove/data/storage/document_file_store.dart';
import 'package:trove/data/storage/storage_paths.dart';
import 'package:trove/state/library_controller.dart';

/// On-device tests.
///
/// The SQLite plugin, the MethodChannel bridges (storage paths, bitmaps, PDF
/// rendering) and the real Android filesystem only exist on the device, so the
/// whole data layer and the dashboard are verified here rather than on the
/// host. Run with:
/// `flutter test integration_test/library_flow_test.dart -d <emulator>`
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late TroveStoragePaths paths;
  late DocumentFileStore fileStore;

  setUpAll(() async {
    paths = await TroveStoragePaths.forApplication();
    fileStore = DocumentFileStore(paths);

    // Start from a clean library so a failed previous run cannot leak in.
    await fileStore.deleteEverything();
  });

  testWidgets('platform channels report app storage and render PDFs', (
    tester,
  ) async {
    expect(Directory(paths.rootDirectory).existsSync(), isTrue);
    expect(paths.rootDirectory.contains('files'), isTrue);

    final count = await PdfPreviewService.pageCount(
      '${paths.rootDirectory}/does-not-exist.pdf',
    );
    expect(count, isNull);
  });

  testWidgets('scan → PDF → SQLite → search → rename → delete', (tester) async {
    // Prepare a real page image through the Android bitmap bridge.
    final prepared = await _preparePage();
    expect(File(prepared).existsSync(), isTrue);

    final library = LibraryController(paths: paths, fileStore: fileStore);
    await library.initialize();
    expect(library.status, LibraryStatus.ready);
    expect(library.totalDocuments, 0);

    final document = await library.createScannedDocument(
      pageImagePaths: <String>[prepared],
      name: 'Lab marksheet',
      category: 'education',
    );

    // The PDF exists, is non-empty and is readable by Android's PDF engine.
    expect(File(document.filePath).existsSync(), isTrue);
    expect(document.sizeBytes, greaterThan(0));
    expect(document.pageCount, 1);
    expect(await PdfPreviewService.pageCount(document.filePath), 1);

    // The thumbnail was written next to the PDF.
    expect(document.thumbnailPath, isNotNull);
    expect(File(document.thumbnailPath!).existsSync(), isTrue);

    // Metadata is queryable.
    expect(library.totalDocuments, 1);
    expect(library.scannedDocuments, 1);
    expect(library.categoryCounts['education'], 1);

    // Search across name, category and origin.
    await library.search('marksheet');
    expect(library.documents, hasLength(1));
    await library.search('education');
    expect(library.documents, hasLength(1));
    await library.search('scanned');
    expect(library.documents, hasLength(1));
    await library.search('no-such-document');
    expect(library.documents, isEmpty);
    await library.clearSearch();

    // Category filter.
    await library.filterByCategory('finance');
    expect(library.documents, isEmpty);
    await library.filterByCategory('education');
    expect(library.documents, hasLength(1));
    await library.filterByCategory('education');
    expect(library.documents, hasLength(1));

    // Rename moves the PDF on disk as well as the row.
    final renamed = await library.rename(document, 'Semester marksheet');
    expect(renamed.name, 'Semester marksheet');
    expect(renamed.filePath, isNot(document.filePath));
    expect(File(renamed.filePath).existsSync(), isTrue);
    expect(File(document.filePath).existsSync(), isFalse);

    // Duplicate names are disambiguated, never overwritten.
    final duplicate = await library.createScannedDocument(
      pageImagePaths: <String>[prepared],
      name: 'Semester marksheet',
      category: 'education',
    );
    expect(duplicate.name, 'Semester marksheet (2)');

    // Durability: a brand new controller sees the same library on reopen.
    library.dispose();
    final reopened = LibraryController(paths: paths, fileStore: fileStore);
    await reopened.initialize();
    expect(reopened.totalDocuments, 2);
    expect(
      reopened.documents.map((item) => item.name),
      containsAll(<String>['Semester marksheet', 'Semester marksheet (2)']),
    );

    // Delete removes the PDF, the thumbnail and the row.
    final target = reopened.documents.first;
    final targetPath = target.filePath;
    final thumbnailPath = target.thumbnailPath;
    await reopened.delete(target);
    expect(reopened.totalDocuments, 1);
    expect(File(targetPath).existsSync(), isFalse);
    if (thumbnailPath != null) {
      expect(File(thumbnailPath).existsSync(), isFalse);
    }

    reopened.dispose();
  });

  testWidgets('dashboard and library render the stored documents', (
    tester,
  ) async {
    final library = LibraryController(paths: paths, fileStore: fileStore);
    await library.initialize();

    await tester.pumpWidget(TroveApp(library: library));
    await tester.pumpAndSettle();

    expect(find.text('TROVE'), findsOneWidget);
    expect(find.text('Your archive'), findsOneWidget);
    expect(find.text('DOCUMENTS'), findsOneWidget);
    // One document is left from the previous test.
    expect(find.text('1'), findsWidgets);

    // Documents tab.
    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('Search by name, category or pages'), findsOneWidget);
    expect(find.text('Semester marksheet'), findsOneWidget);

    // Settings tab.
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Clear local data'), findsOneWidget);
    expect(find.text('OFFLINE BY DESIGN'), findsOneWidget);

    library.dispose();
  });
}

/// Copies a bundled asset into the cache and re-encodes it as JPEG through the
/// Android bitmap bridge, producing a page file shaped exactly like a scan.
Future<String> _preparePage() async {
  final session = Directory(
    await TroveStoragePaths.scanSessionDirectory('integration'),
  );
  await session.create(recursive: true);
  final source = File('${session.path}${Platform.pathSeparator}source.png');
  final data = await rootBundle.load('assets/branding/trove_icon.png');
  await source.writeAsBytes(data.buffer.asUint8List(), flush: true);

  final output = '${session.path}${Platform.pathSeparator}page_1.jpg';
  // A full-frame "correction" (corners at the edges) exercises the same native
  // path the scanner uses and guarantees JPEG output for the PDF writer.
  final written = await ImageTools.rectifyQuad(
    sourcePath: source.path,
    outputPath: output,
    corners: const <double>[0, 0, 1, 0, 1, 1, 0, 1],
  );
  return written ?? source.path;
}
