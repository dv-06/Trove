import 'dart:io';

import 'package:flutter/material.dart';

import '../core/categories.dart';
import '../core/formatting.dart';
import '../core/theme.dart';
import '../models/document.dart';

/// A library row: page thumbnail, name, and one line of metadata.
///
/// The widget is presentation only — every action is a callback so the screen
/// decides what a tap or menu choice means.
class TroveDocumentCard extends StatelessWidget {
  const TroveDocumentCard({
    super.key,
    required this.document,
    this.onTap,
    this.onRename,
    this.onChangeCategory,
    this.onShare,
    this.onDelete,
    this.onForgetMissing,
    this.fileMissing = false,
    this.showMenu = true,
  });

  final TroveDocument document;
  final VoidCallback? onTap;
  final VoidCallback? onRename;
  final VoidCallback? onChangeCategory;
  final VoidCallback? onShare;
  final VoidCallback? onDelete;
  final VoidCallback? onForgetMissing;
  final bool fileMissing;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final meta = fileMissing
        ? 'File missing · tap to review'
        : '${TroveCategories.labelFor(document.category)} · '
              '${formatPageCount(document.pageCount)} · '
              '${formatBytes(document.sizeBytes)} · '
              '${formatRelativeDate(document.updatedAt)}';

    return Material(
      color: TroveColors.surfaceContainerLowest,
      borderRadius: TroveRadius.borderLg,
      child: InkWell(
        onTap: onTap,
        borderRadius: TroveRadius.borderLg,
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          decoration: BoxDecoration(
            borderRadius: TroveRadius.borderLg,
            border: Border.all(
              color: fileMissing
                  ? TroveColors.error.withValues(alpha: 0.4)
                  : TroveColors.structuralLine,
            ),
          ),
          child: Row(
            children: [
              _Thumbnail(document: document, fileMissing: fileMissing),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TroveTypography.bodyMd.copyWith(
                        color: TroveColors.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TroveTypography.bodySm.copyWith(
                        color: fileMissing
                            ? TroveColors.error
                            : TroveColors.secondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (document.source == DocumentSource.imported && !fileMissing)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: TroveColors.surfaceContainer,
                    borderRadius: TroveRadius.borderSm,
                    border: Border.all(color: TroveColors.structuralLine),
                  ),
                  child: Text(
                    'PDF',
                    style: TroveTypography.labelSm.copyWith(
                      color: TroveColors.secondary,
                    ),
                  ),
                ),
              if (showMenu)
                PopupMenuButton<String>(
                  tooltip: 'Document actions',
                  icon: const Icon(
                    Icons.more_vert,
                    size: 18,
                    color: TroveColors.secondary,
                  ),
                  onSelected: (value) {
                    switch (value) {
                      case 'rename':
                        onRename?.call();
                      case 'category':
                        onChangeCategory?.call();
                      case 'share':
                        onShare?.call();
                      case 'delete':
                        onDelete?.call();
                      case 'forget':
                        onForgetMissing?.call();
                    }
                  },
                  itemBuilder: (context) => fileMissing
                      ? const [
                          PopupMenuItem(
                            value: 'forget',
                            child: Text('Remove missing entry'),
                          ),
                        ]
                      : const [
                          PopupMenuItem(value: 'rename', child: Text('Rename')),
                          PopupMenuItem(
                            value: 'category',
                            child: Text('Change category'),
                          ),
                          PopupMenuItem(
                            value: 'share',
                            child: Text('Share PDF'),
                          ),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: TroveColors.secondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.document, required this.fileMissing});

  final TroveDocument document;
  final bool fileMissing;

  @override
  Widget build(BuildContext context) {
    final thumbnailPath = document.thumbnailPath;
    Widget child;
    if (!fileMissing &&
        thumbnailPath != null &&
        File(thumbnailPath).existsSync()) {
      child = Image.file(
        File(thumbnailPath),
        width: 46,
        height: 58,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        errorBuilder: (context, error, stack) => _placeholder(),
      );
    } else {
      child = _placeholder();
    }

    return Container(
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLow,
        borderRadius: TroveRadius.borderMd,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Widget _placeholder() {
    return SizedBox(
      width: 46,
      height: 58,
      child: Icon(
        fileMissing ? Icons.link_off : Icons.picture_as_pdf_outlined,
        size: 20,
        color: fileMissing ? TroveColors.error : TroveColors.secondary,
      ),
    );
  }
}

/// Large "document" tile used on the dashboard's recent strip.
class TroveRecentTile extends StatelessWidget {
  const TroveRecentTile({
    super.key,
    required this.document,
    required this.onTap,
  });

  final TroveDocument document;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      child: Material(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        child: InkWell(
          onTap: onTap,
          borderRadius: TroveRadius.borderLg,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: TroveRadius.borderLg,
              border: Border.all(color: TroveColors.structuralLine),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _RecentPagePreview(document: document),
                const SizedBox(height: 8),
                Text(
                  document.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TroveTypography.bodySm.copyWith(
                    color: TroveColors.onSurface,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  formatRelativeDate(document.updatedAt),
                  style: TroveTypography.labelSm.copyWith(
                    color: TroveColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentPagePreview extends StatelessWidget {
  const _RecentPagePreview({required this.document});

  final TroveDocument document;

  @override
  Widget build(BuildContext context) {
    final thumbnailPath = document.thumbnailPath;
    final hasThumb =
        thumbnailPath != null && File(thumbnailPath).existsSync();
    return Container(
      height: 96,
      width: double.infinity,
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainer,
        borderRadius: TroveRadius.borderMd,
      ),
      clipBehavior: Clip.antiAlias,
      child: hasThumb
          ? Image.file(
              File(thumbnailPath),
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (context, error, stack) => const Icon(
                Icons.picture_as_pdf_outlined,
                size: 22,
                color: TroveColors.secondary,
              ),
            )
          : const Icon(
              Icons.picture_as_pdf_outlined,
              size: 22,
              color: TroveColors.secondary,
            ),
    );
  }
}
