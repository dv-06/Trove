import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/categories.dart';
import '../core/formatting.dart';
import '../core/theme.dart';
import '../data/platform/android_intents.dart';
import '../models/document.dart';
import '../state/library_controller.dart';
import '../widgets/dialogs.dart';
import '../widgets/shared_widgets.dart';
import 'pdf_viewer_screen.dart';

/// One document: what it is, where it lives and every action that can change it.
class DocumentDetailScreen extends StatelessWidget {
  const DocumentDetailScreen({super.key, required this.documentId});

  final String documentId;

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    TroveDocument? document;
    for (final candidate in library.documents) {
      if (candidate.id == documentId) {
        document = candidate;
        break;
      }
    }

    if (document == null) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back, size: 20),
          ),
          title: const Text('Document'),
        ),
        body: const TroveEmptyState(
          icon: Icons.search_off,
          title: 'This document is gone',
          subtitle: 'It was deleted or the library was cleared.',
        ),
      );
    }

    final doc = document;
    final missing = !library.fileExists(doc);
    final category = TroveCategories.byKey(doc.category);

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, size: 20),
        ),
        title: Text(
          doc.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TroveTypography.headlineSm.copyWith(
            color: TroveColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () => _share(context, doc),
            tooltip: 'Share PDF',
            icon: const Icon(Icons.ios_share, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _PreviewPanel(document: doc, missing: missing),
            const SizedBox(height: 14),
            if (missing)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: TroveColors.errorContainer,
                  borderRadius: TroveRadius.borderLg,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.link_off,
                      size: 18,
                      color: TroveColors.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'The PDF for this document is no longer in local '
                        'storage. The metadata row is still here.',
                        style: TroveTypography.bodySm.copyWith(
                          color: TroveColors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (missing) const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: missing
                        ? null
                        : () => _openViewer(context, doc),
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: const Text('Open PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: missing
                        ? null
                        : () => _openExternally(context, doc),
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Open in app'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const TroveSectionLabel('Metadata'),
            TroveCard(
              children: [
                _MetaRow(
                  label: 'Name',
                  value: doc.name,
                  onTap: () => _rename(context, doc),
                  action: 'Rename',
                ),
                _MetaRow(
                  label: 'Category',
                  value: category.label,
                  icon: category.icon,
                  onTap: () => _changeCategory(context, doc),
                  action: 'Change',
                ),
                _MetaRow(
                  label: 'Pages',
                  value: formatPageCount(doc.pageCount),
                  mono: true,
                ),
                _MetaRow(
                  label: 'File size',
                  value: formatBytes(doc.sizeBytes),
                  mono: true,
                ),
                _MetaRow(
                  label: 'Origin',
                  value: doc.source.label,
                ),
                _MetaRow(
                  label: 'Created',
                  value: formatDateTime(doc.createdAt),
                  mono: true,
                ),
                _MetaRow(
                  label: 'Modified',
                  value: formatDateTime(doc.updatedAt),
                  mono: true,
                  isLast: true,
                ),
              ],
            ),
            const SizedBox(height: 20),
            const TroveSectionLabel('Stored at'),
            TroveCard(
              padding: const EdgeInsets.all(12),
              children: [
                SelectableText(
                  doc.filePath,
                  style: TroveTypography.labelMd.copyWith(
                    color: TroveColors.secondary,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'App-private internal storage · no storage permission needed',
                  style: TroveTypography.bodySm.copyWith(
                    color: TroveColors.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _delete(context, doc),
              style: OutlinedButton.styleFrom(
                foregroundColor: TroveColors.error,
                side: const BorderSide(color: TroveColors.error),
              ),
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete document'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openViewer(BuildContext context, TroveDocument document) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PdfViewerScreen(
          filePath: document.filePath,
          title: document.name,
        ),
      ),
    );
  }

  Future<void> _openExternally(
    BuildContext context,
    TroveDocument document,
  ) async {
    final result = await AndroidIntents.openFile(document.filePath);
    if (!context.mounted || result.handled) return;
    showTroveSnack(
      context,
      result.message ?? 'No installed app can open PDFs.',
      isError: true,
    );
  }

  Future<void> _share(BuildContext context, TroveDocument document) async {
    final result = await AndroidIntents.shareFile(document.filePath);
    if (!context.mounted || result.handled) return;
    showTroveSnack(
      context,
      result.message ?? 'Sharing is unavailable.',
      isError: true,
    );
  }

  Future<void> _rename(BuildContext context, TroveDocument document) async {
    final newName = await showRenameDialog(
      context,
      currentName: document.name,
    );
    if (newName == null || !context.mounted) return;
    try {
      await context.read<LibraryController>().rename(document, newName);
      if (!context.mounted) return;
      showTroveSnack(context, 'Renamed to “$newName”.');
    } catch (error) {
      if (!context.mounted) return;
      showTroveSnack(context, 'Rename failed. $error', isError: true);
    }
  }

  Future<void> _changeCategory(
    BuildContext context,
    TroveDocument document,
  ) async {
    final category = await showCategoryPicker(
      context,
      selectedKey: document.category,
    );
    if (category == null || !context.mounted) return;
    await context.read<LibraryController>().moveToCategory(document, category);
    if (!context.mounted) return;
    showTroveSnack(
      context,
      'Filed under ${TroveCategories.labelFor(category)}.',
    );
  }

  Future<void> _delete(BuildContext context, TroveDocument document) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete “${document.name}”?',
      message:
          'The PDF and its thumbnail are removed from storage and the row is '
          'deleted from SQLite. This cannot be undone.',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await context.read<LibraryController>().delete(document);
      if (!context.mounted) return;
      Navigator.of(context).pop();
      showTroveSnack(context, 'Document deleted.');
    } catch (error) {
      if (!context.mounted) return;
      showTroveSnack(context, 'Delete failed. $error', isError: true);
    }
  }
}

class _PreviewPanel extends StatelessWidget {
  const _PreviewPanel({required this.document, required this.missing});

  final TroveDocument document;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    final thumbnail = document.thumbnailPath;
    final hasThumb = !missing &&
        thumbnail != null &&
        File(thumbnail).existsSync();

    return Container(
      height: 260,
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: hasThumb
          ? Stack(
              fit: StackFit.expand,
              children: [
                Image.file(
                  File(thumbnail),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (context, error, stack) =>
                      _Placeholder(missing: missing),
                ),
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: TroveColors.inverseSurface.withValues(alpha: 0.85),
                      borderRadius: TroveRadius.borderSm,
                    ),
                    child: Text(
                      'PAGE 1 OF ${document.pageCount}',
                      style: TroveTypography.labelSm.copyWith(
                        color: TroveColors.inverseOnSurface,
                      ),
                    ),
                  ),
                ),
              ],
            )
          : _Placeholder(missing: missing),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.missing});

  final bool missing;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            missing ? Icons.link_off : Icons.picture_as_pdf_outlined,
            size: 32,
            color: missing ? TroveColors.error : TroveColors.secondary,
          ),
          const SizedBox(height: 8),
          Text(
            missing ? 'PDF missing from storage' : 'No preview available',
            style: TroveTypography.bodySm.copyWith(
              color: missing ? TroveColors.error : TroveColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({
    required this.label,
    required this.value,
    this.icon,
    this.onTap,
    this.action,
    this.mono = false,
    this.isLast = false,
  });

  final String label;
  final String value;
  final IconData? icon;
  final VoidCallback? onTap;
  final String? action;
  final bool mono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : const Border(
                  bottom: BorderSide(
                    color: TroveColors.surfaceContainerHighest,
                  ),
                ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 84,
              child: Text(
                label.toUpperCase(),
                style: TroveTypography.labelSm.copyWith(
                  color: TroveColors.secondary,
                ),
              ),
            ),
            if (icon != null) ...[
              Icon(icon, size: 15, color: TroveColors.secondary),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: mono
                    ? TroveTypography.labelMd.copyWith(
                        color: TroveColors.onSurface,
                      )
                    : TroveTypography.bodyMd.copyWith(
                        color: TroveColors.onSurface,
                      ),
              ),
            ),
            if (action != null)
              Text(
                action!,
                style: TroveTypography.labelSm.copyWith(
                  color: TroveColors.primary,
                ),
              )
            else if (onTap != null)
              const Icon(
                Icons.chevron_right,
                size: 18,
                color: TroveColors.secondary,
              ),
          ],
        ),
      ),
    );
  }
}
