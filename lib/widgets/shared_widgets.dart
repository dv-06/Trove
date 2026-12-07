import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Search field styled as a recessed archival card, matching the reference
/// project's field: hairline border, leading glyph, no filled Material input.
class TroveSearchField extends StatelessWidget {
  const TroveSearchField({
    super.key,
    required this.controller,
    this.onSubmit,
    this.onChanged,
    this.hint = 'Search documents',
    this.onClear,
  });

  final TextEditingController controller;
  final VoidCallback? onSubmit;
  final ValueChanged<String>? onChanged;
  final String hint;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderXl,
        border: Border.all(color: TroveColors.controlBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.search, size: 21, color: TroveColors.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: (_) => onSubmit?.call(),
              textInputAction: TextInputAction.search,
              style: TroveTypography.bodyMd.copyWith(
                color: TroveColors.onSurface,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TroveTypography.bodyMd.copyWith(
                  color: TroveColors.secondary,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                isDense: true,
              ),
            ),
          ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              if (value.text.isEmpty) return const SizedBox(width: 4);
              return IconButton(
                onPressed: onClear,
                tooltip: 'Clear search',
                icon: const Icon(Icons.close, size: 18),
                iconSize: 18,
                color: TroveColors.secondary,
                style: IconButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Plain card used for grouped settings and detail rows.
class TroveCard extends StatelessWidget {
  const TroveCard({super.key, required this.children, this.padding});

  final List<Widget> children;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

/// Small uppercase caption that heads a section, in the mono label face.
class TroveSectionLabel extends StatelessWidget {
  const TroveSectionLabel(this.label, {super.key, this.trailing});

  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label.toUpperCase(),
              style: TroveTypography.labelSm.copyWith(
                color: TroveColors.secondary,
                letterSpacing: 0.9,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class TroveLoadingState extends StatelessWidget {
  const TroveLoadingState({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: TroveColors.primary,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 16),
              Text(
                message!,
                style: TroveTypography.bodySm.copyWith(
                  color: TroveColors.secondary,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TroveErrorState extends StatelessWidget {
  const TroveErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: TroveColors.errorContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.error_outline,
                size: 24,
                color: TroveColors.error,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: TroveTypography.bodyMd.copyWith(
                color: TroveColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              TextButton(
                onPressed: onRetry,
                child: Text(
                  'Try again',
                  style: TroveTypography.bodyMd.copyWith(
                    color: TroveColors.primary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TroveEmptyState extends StatelessWidget {
  const TroveEmptyState({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.folder_open_outlined,
    this.leading,
    this.action,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? leading;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading ??
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: TroveColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(icon, size: 26, color: TroveColors.secondary),
                ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TroveTypography.headlineSm.copyWith(
                color: TroveColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                style: TroveTypography.bodyMd.copyWith(
                  color: TroveColors.secondary,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}
