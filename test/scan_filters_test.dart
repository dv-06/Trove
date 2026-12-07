import 'package:flutter_test/flutter_test.dart';
import 'package:trove/core/scan_filters.dart';

void main() {
  group('scan filters', () {
    test('exposes the four treatments in a stable order', () {
      expect(ScanFilter.values, <ScanFilter>[
        ScanFilter.original,
        ScanFilter.grayscale,
        ScanFilter.blackWhite,
        ScanFilter.enhanced,
      ]);
    });

    test('keys match the Android bitmap bridge identifiers', () {
      expect(ScanFilter.original.key, 'original');
      expect(ScanFilter.grayscale.key, 'grayscale');
      expect(ScanFilter.blackWhite.key, 'blackWhite');
      expect(ScanFilter.enhanced.key, 'enhanced');
    });

    test('every filter has a label and a readable description', () {
      for (final filter in ScanFilter.values) {
        expect(filter.label, isNotEmpty);
        expect(filter.description, isNotEmpty);
      }
      final labels = ScanFilter.values.map((filter) => filter.label).toSet();
      expect(labels, hasLength(ScanFilter.values.length));
    });

    test('unknown or missing keys fall back to the original', () {
      expect(ScanFilter.fromKey(null), ScanFilter.original);
      expect(ScanFilter.fromKey('sepia'), ScanFilter.original);
      expect(ScanFilter.fromKey('blackWhite'), ScanFilter.blackWhite);
      expect(ScanFilter.fromKey('enhanced'), ScanFilter.enhanced);
    });
  });
}
