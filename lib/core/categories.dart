import 'package:flutter/material.dart';

/// A document category.
///
/// The [key] is what is persisted in SQLite; the label and icon are purely
/// presentation, so renaming a label never invalidates stored rows.
class TroveCategory {
  const TroveCategory({
    required this.key,
    required this.label,
    required this.icon,
    required this.description,
  });

  final String key;
  final String label;
  final IconData icon;
  final String description;
}

class TroveCategories {
  TroveCategories._();

  static const TroveCategory personal = TroveCategory(
    key: 'personal',
    label: 'Personal',
    icon: Icons.person_outline,
    description: 'Letters, notes and everyday records.',
  );

  static const TroveCategory education = TroveCategory(
    key: 'education',
    label: 'Education',
    icon: Icons.school_outlined,
    description: 'Marksheets, certificates and coursework.',
  );

  static const TroveCategory finance = TroveCategory(
    key: 'finance',
    label: 'Finance',
    icon: Icons.receipt_long_outlined,
    description: 'Bills, receipts, invoices and statements.',
  );

  static const TroveCategory identity = TroveCategory(
    key: 'identity',
    label: 'Identity',
    icon: Icons.badge_outlined,
    description: 'IDs, licences and passports.',
  );

  static const TroveCategory work = TroveCategory(
    key: 'work',
    label: 'Work',
    icon: Icons.work_outline,
    description: 'Contracts, reports and office paperwork.',
  );

  static const TroveCategory others = TroveCategory(
    key: 'others',
    label: 'Others',
    icon: Icons.inventory_2_outlined,
    description: 'Anything that does not fit elsewhere.',
  );

  static const List<TroveCategory> all = <TroveCategory>[
    personal,
    education,
    finance,
    identity,
    work,
    others,
  ];

  static TroveCategory byKey(String? key) {
    for (final category in all) {
      if (category.key == key) return category;
    }
    return others;
  }

  static String labelFor(String? key) => byKey(key).label;

  static IconData iconFor(String? key) => byKey(key).icon;
}
