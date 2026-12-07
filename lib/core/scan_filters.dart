import 'package:flutter/material.dart';

/// The four page treatments available in the scanner editor.
///
/// [key] is the identifier understood by the Android bitmap bridge
/// (`MainActivity.applyFilter`), so Dart and Kotlin never disagree about what
/// "enhanced" means. The original is always available and is the default.
enum ScanFilter {
  original(
    'original',
    'Original',
    'The captured page, unchanged.',
    Icons.filter_none_outlined,
  ),
  grayscale(
    'grayscale',
    'Grayscale',
    'Neutral grey page with the colour cast removed.',
    Icons.filter_b_and_w_outlined,
  ),
  blackWhite(
    'blackWhite',
    'B&W',
    'Crisp black text on white paper.',
    Icons.contrast_outlined,
  ),
  enhanced(
    'enhanced',
    'Enhanced',
    'Stronger contrast for faint print and shadows.',
    Icons.auto_fix_high_outlined,
  );

  const ScanFilter(this.key, this.label, this.description, this.icon);

  final String key;
  final String label;
  final String description;
  final IconData icon;

  static ScanFilter fromKey(String? key) {
    for (final filter in values) {
      if (filter.key == key) return filter;
    }
    return original;
  }
}
