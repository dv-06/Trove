import 'package:flutter_test/flutter_test.dart';
import 'package:trove/core/formatting.dart';
import 'package:trove/models/document.dart';

void main() {
  group('escapeLikePattern', () {
    test('escapes the three characters SQL LIKE treats specially', () {
      expect(escapeLikePattern('100%'), r'100\%');
      expect(escapeLikePattern('a_b'), r'a\_b');
      expect(escapeLikePattern(r'back\slash'), r'back\\slash');
      expect(escapeLikePattern('plain'), 'plain');
    });
  });

  group('formatBytes', () {
    test('scales through bytes, kilobytes and megabytes', () {
      expect(formatBytes(512), '512 B');
      expect(formatBytes(2048), '2.0 KB');
      expect(formatBytes(5 * 1024 * 1024), '5.0 MB');
    });
  });

  group('formatPageCount', () {
    test('singular and plural', () {
      expect(formatPageCount(1), '1 page');
      expect(formatPageCount(7), '7 pages');
    });
  });

  group('formatRelativeDate', () {
    test('today, yesterday and older dates', () {
      final now = DateTime.now();
      expect(formatRelativeDate(now), 'Today');
      expect(
        formatRelativeDate(now.subtract(const Duration(days: 1))),
        'Yesterday',
      );
      expect(
        formatRelativeDate(now.subtract(const Duration(days: 3))),
        '3 days ago',
      );
      expect(
        formatRelativeDate(DateTime(2024, 3, 4)),
        contains('2024'),
      );
    });
  });

  group('TroveDocument serialisation', () {
    final document = TroveDocument(
      id: 'doc-1',
      name: 'Electricity bill',
      filePath: '/data/documents/electricity-bill.pdf',
      category: 'finance',
      createdAt: DateTime(2026, 1, 2, 3, 4, 5),
      updatedAt: DateTime(2026, 1, 3, 4, 5, 6),
      pageCount: 3,
      sizeBytes: 4096,
      source: DocumentSource.imported,
      thumbnailPath: '/data/thumbnails/doc-1.jpg',
    );

    test('survives a map round trip', () {
      final restored = TroveDocument.fromMap(document.toMap());
      expect(restored.id, document.id);
      expect(restored.name, document.name);
      expect(restored.filePath, document.filePath);
      expect(restored.category, document.category);
      expect(restored.createdAt, document.createdAt);
      expect(restored.updatedAt, document.updatedAt);
      expect(restored.pageCount, document.pageCount);
      expect(restored.sizeBytes, document.sizeBytes);
      expect(restored.source, DocumentSource.imported);
      expect(restored.thumbnailPath, document.thumbnailPath);
    });

    test('copyWith keeps the id and creation date', () {
      final renamed = document.copyWith(name: 'Renamed');
      expect(renamed.id, document.id);
      expect(renamed.createdAt, document.createdAt);
      expect(renamed.name, 'Renamed');
    });

    test('tolerates rows written by an older schema', () {
      final minimal = TroveDocument.fromMap(<String, Object?>{
        'id': 'legacy',
        'name': 'Legacy row',
        'file_path': '/data/legacy.pdf',
      });
      expect(minimal.category, 'others');
      expect(minimal.pageCount, 1);
      expect(minimal.source, DocumentSource.scanned);
      expect(minimal.thumbnailPath, isNull);
    });
  });
}
