import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/categories.dart';
import '../../core/theme.dart';
import '../../state/library_controller.dart';
import '../../widgets/dialogs.dart';
import '../../widgets/shared_widgets.dart';

/// Final step of a scan: name the document, choose a category, preview the
/// pages and commit one PDF to storage.
class ScanSessionScreen extends StatefulWidget {
  const ScanSessionScreen({super.key, required this.pageImagePaths});

  final List<String> pageImagePaths;

  @override
  State<ScanSessionScreen> createState() => _ScanSessionScreenState();
}

class _ScanSessionScreenState extends State<ScanSessionScreen> {
  late final TextEditingController _nameController;
  late final List<String> _pages;
  String _category = TroveCategories.personal.key;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pages = List.of(widget.pageImagePaths);
    final stamp = DateFormat('d MMM HH:mm').format(DateTime.now());
    _nameController = TextEditingController(text: 'Scan $stamp');
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_pages.isEmpty) {
      setState(() => _error = 'Add at least one page before saving.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final document = await context
          .read<LibraryController>()
          .createScannedDocument(
            pageImagePaths: _pages,
            name: _nameController.text,
            category: _category,
          );
      if (!mounted) return;
      showTroveSnack(
        context,
        'Saved “${document.name}” · '
        '${document.pageCount == 1 ? '1 page' : '${document.pageCount} pages'}.',
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The PDF could not be saved. $error';
      });
    }
  }

  void _removePage(int index) {
    setState(() => _pages.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final selectedCategory = TroveCategories.byKey(_category);

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      appBar: AppBar(
        leading: IconButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          tooltip: 'Back to camera',
          icon: const Icon(Icons.arrow_back, size: 20),
        ),
        title: Text(
          'New scan',
          style: TroveTypography.headlineSm.copyWith(
            color: TroveColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                '${_pages.length} PAGE${_pages.length == 1 ? '' : 'S'}',
                style: TroveTypography.labelSm.copyWith(
                  color: TroveColors.secondary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  const TroveSectionLabel('Pages'),
                  SizedBox(
                    height: 168,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _pages.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) => _PageTile(
                        path: _pages[index],
                        index: index,
                        onRemove: _saving ? null : () => _removePage(index),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const TroveSectionLabel('Name'),
                  TextField(
                    controller: _nameController,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.words,
                    style: TroveTypography.bodyMd.copyWith(
                      color: TroveColors.onSurface,
                    ),
                    decoration: const InputDecoration(
                      hintText: 'Document name',
                    ),
                  ),
                  const SizedBox(height: 18),
                  const TroveSectionLabel('Category'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category in TroveCategories.all)
                        _CategoryOption(
                          label: category.label,
                          icon: category.icon,
                          selected: category.key == _category,
                          onTap: _saving
                              ? null
                              : () => setState(() => _category = category.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selectedCategory.description,
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.secondary,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: TroveColors.errorContainer,
                        borderRadius: TroveRadius.borderLg,
                      ),
                      child: Text(
                        _error!,
                        style: TroveTypography.bodySm.copyWith(
                          color: TroveColors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: TroveColors.surfaceContainerLowest,
                      borderRadius: TroveRadius.borderLg,
                      border: Border.all(color: TroveColors.structuralLine),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.picture_as_pdf_outlined,
                          size: 18,
                          color: TroveColors.secondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Saving writes one multi-page PDF to app storage '
                            'and one row to the SQLite library.',
                            style: TroveTypography.bodySm.copyWith(
                              color: TroveColors.secondary,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: TroveColors.surfaceContainerLowest,
                border: Border(
                  top: BorderSide(color: TroveColors.structuralLine),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.of(context).pop(false),
                      child: const Text('Keep scanning'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: TroveColors.onPrimary,
                              ),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(_saving ? 'Building PDF' : 'Save PDF'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({
    required this.path,
    required this.index,
    required this.onRemove,
  });

  final String path;
  final int index;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: TroveRadius.borderLg,
                border: Border.all(color: TroveColors.structuralLine),
                color: TroveColors.surfaceContainer,
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.file(
                File(path),
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stack) => const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    size: 22,
                    color: TroveColors.secondary,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: TroveColors.inverseSurface.withValues(alpha: 0.8),
                borderRadius: TroveRadius.borderSm,
              ),
              child: Text(
                'P${index + 1}',
                style: TroveTypography.labelSm.copyWith(
                  color: TroveColors.inverseOnSurface,
                ),
              ),
            ),
          ),
          Positioned(
            right: 2,
            top: 2,
            child: IconButton(
              onPressed: onRemove,
              tooltip: 'Remove page ${index + 1}',
              icon: const Icon(Icons.close, size: 15),
              iconSize: 15,
              style: IconButton.styleFrom(
                backgroundColor: TroveColors.inverseSurface.withValues(
                  alpha: 0.75,
                ),
                foregroundColor: TroveColors.inverseOnSurface,
                minimumSize: const Size(32, 32),
                padding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryOption extends StatelessWidget {
  const _CategoryOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? TroveColors.onSurface : TroveColors.surfaceContainer,
          borderRadius: TroveRadius.borderSm,
          border: Border.all(
            color: selected ? TroveColors.onSurface : TroveColors.structuralLine,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected
                  ? TroveColors.surfaceContainerLowest
                  : TroveColors.secondary,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TroveTypography.labelMd.copyWith(
                color: selected
                    ? TroveColors.surfaceContainerLowest
                    : TroveColors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
