import 'package:flutter/material.dart';

import '../core/categories.dart';
import '../core/theme.dart';

/// Returns the new name, or null when the user cancels.
Future<String?> showRenameDialog(
  BuildContext context, {
  required String currentName,
  String title = 'Rename document',
}) async {
  final controller = TextEditingController(text: currentName);
  controller.selection = TextSelection(
    baseOffset: 0,
    extentOffset: currentName.length,
  );

  final result = await showDialog<String>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              onSubmitted: (value) => Navigator.of(context).pop(value),
              style: TroveTypography.bodyMd.copyWith(
                color: TroveColors.onSurface,
              ),
              decoration: const InputDecoration(hintText: 'Document name'),
            ),
            const SizedBox(height: 10),
            Text(
              'The PDF file on disk is renamed too.',
              style: TroveTypography.bodySm.copyWith(
                color: TroveColors.secondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Save'),
          ),
        ],
      );
    },
  );

  controller.dispose();
  final trimmed = result?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

/// Bottom sheet listing the six categories. Returns the chosen key.
Future<String?> showCategoryPicker(
  BuildContext context, {
  required String selectedKey,
}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: TroveColors.surfaceContainerLowest,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (context) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: TroveColors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'File under',
                style: TroveTypography.headlineSm.copyWith(
                  color: TroveColors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Categories live in the database, so this is one UPDATE.',
                style: TroveTypography.bodySm.copyWith(
                  color: TroveColors.secondary,
                ),
              ),
              const SizedBox(height: 8),
              for (final category in TroveCategories.all)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: Icon(
                    category.icon,
                    size: 20,
                    color: category.key == selectedKey
                        ? TroveColors.primary
                        : TroveColors.secondary,
                  ),
                  title: Text(
                    category.label,
                    style: TroveTypography.bodyMd.copyWith(
                      color: TroveColors.onSurface,
                      fontWeight: category.key == selectedKey
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                  subtitle: Text(
                    category.description,
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.secondary,
                    ),
                  ),
                  trailing: category.key == selectedKey
                      ? const Icon(
                          Icons.check,
                          size: 18,
                          color: TroveColors.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(context).pop(category.key),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// Destructive confirmation. Returns true only when the user confirms.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  String cancelLabel = 'Cancel',
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelLabel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: TroveColors.error),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

void showTroveSnack(BuildContext context, String message, {bool isError = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: isError ? TroveColors.error : TroveColors.inverseSurface,
        content: Text(
          message,
          style: TroveTypography.bodySm.copyWith(
            color: isError ? TroveColors.onError : TroveColors.inverseOnSurface,
          ),
        ),
      ),
    );
}
