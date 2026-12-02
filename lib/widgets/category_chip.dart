import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Compact category badge with an optional count and a selected state.
///
/// Matches the reference project's chip: 2dp radius, hairline border, inverted
/// fill when active, and a 48dp tall hit area around the 26dp painted badge.
class CategoryChip extends StatelessWidget {
  const CategoryChip({
    super.key,
    required this.label,
    this.count,
    this.isSelected = false,
    this.onTap,
    this.icon,
  });

  final String label;
  final int? count;
  final bool isSelected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? TroveColors.onSurface
                : TroveColors.surfaceContainer,
            borderRadius: TroveRadius.borderSm,
            border: Border.all(
              color: isSelected
                  ? TroveColors.onSurface
                  : TroveColors.structuralLine,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 13,
                  color: isSelected
                      ? TroveColors.surfaceContainerLowest
                      : TroveColors.secondary,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TroveTypography.labelMd.copyWith(
                  color: isSelected
                      ? TroveColors.surfaceContainerLowest
                      : TroveColors.onSurface,
                ),
              ),
              if (count != null && count! > 0) ...[
                const SizedBox(width: 4),
                Text(
                  count.toString(),
                  style: TroveTypography.labelSm.copyWith(
                    color: isSelected
                        ? TroveColors.surfaceContainerLowest.withValues(
                            alpha: 0.7,
                          )
                        : TroveColors.secondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Horizontally scrolling chip row with a leading "All" chip.
class CategoryChipRow extends StatelessWidget {
  const CategoryChipRow({
    super.key,
    required this.categories,
    required this.counts,
    required this.selectedKey,
    required this.onSelected,
    required this.totalCount,
  });

  final List<({String key, String label, IconData icon})> categories;
  final Map<String, int> counts;
  final String? selectedKey;
  final ValueChanged<String?> onSelected;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          CategoryChip(
            label: 'All',
            count: totalCount,
            isSelected: selectedKey == null,
            onTap: () => onSelected(null),
          ),
          for (final category in categories) ...[
            const SizedBox(width: 8),
            CategoryChip(
              label: category.label,
              icon: category.icon,
              count: counts[category.key],
              isSelected: selectedKey == category.key,
              onTap: () => onSelected(category.key),
            ),
          ],
        ],
      ),
    );
  }
}
