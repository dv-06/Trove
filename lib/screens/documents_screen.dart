import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/categories.dart';
import '../core/theme.dart';
import '../data/platform/android_intents.dart';
import '../models/document.dart';
import '../state/library_controller.dart';
import '../widgets/app_header.dart';
import '../widgets/category_chip.dart';
import '../widgets/dialogs.dart';
import '../widgets/document_card.dart';
import '../widgets/shared_widgets.dart';
import 'document_detail_screen.dart';
import 'scan/scan_capture_screen.dart';

/// The document library: search, category filters and the stored PDFs.
class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final library = context.read<LibraryController>();
      if (library.status == LibraryStatus.idle) {
        unawaited(library.initialize());
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      context.read<LibraryController>().search(value);
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    context.read<LibraryController>().clearSearch();
  }

  Future<void> _openScan() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ScanCaptureScreen()),
    );
    if (!mounted) return;
    await context.read<LibraryController>().refresh();
  }

  Future<void> _import() async {
    final library = context.read<LibraryController>();
    try {
      final document = await library.importFromDevice();
      if (!mounted || document == null) return;
      showTroveSnack(context, 'Imported “${document.name}”.');
    } catch (error) {
      if (!mounted) return;
      showTroveSnack(context, 'Import failed. $error', isError: true);
    }
  }

  Future<void> _open(TroveDocument document) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DocumentDetailScreen(documentId: document.id),
      ),
    );
    if (!mounted) return;
    await context.read<LibraryController>().refresh();
  }

  Future<void> _rename(TroveDocument document) async {
    final newName = await showRenameDialog(
      context,
      currentName: document.name,
    );
    if (newName == null || !mounted) return;
    try {
      await context.read<LibraryController>().rename(document, newName);
      if (!mounted) return;
      showTroveSnack(context, 'Renamed to “$newName”.');
    } catch (error) {
      if (!mounted) return;
      showTroveSnack(context, 'Rename failed. $error', isError: true);
    }
  }

  Future<void> _changeCategory(TroveDocument document) async {
    final category = await showCategoryPicker(
      context,
      selectedKey: document.category,
    );
    if (category == null || !mounted) return;
    try {
      await context
          .read<LibraryController>()
          .moveToCategory(document, category);
      if (!mounted) return;
      showTroveSnack(
        context,
        'Filed under ${TroveCategories.labelFor(category)}.',
      );
    } catch (error) {
      if (!mounted) return;
      showTroveSnack(context, 'Category change failed. $error', isError: true);
    }
  }

  Future<void> _delete(TroveDocument document) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete “${document.name}”?',
      message:
          'This removes the PDF from local storage and the record from the '
          'SQLite database. It cannot be undone.',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<LibraryController>().delete(document);
      if (!mounted) return;
      showTroveSnack(context, 'Document deleted.');
    } catch (error) {
      if (!mounted) return;
      showTroveSnack(context, 'Delete failed. $error', isError: true);
    }
  }

  Future<void> _share(TroveDocument document) async {
    final result = await AndroidIntents.shareFile(document.filePath);
    if (!mounted || result.handled) return;
    showTroveSnack(
      context,
      result.message ?? 'Sharing is unavailable.',
      isError: true,
    );
  }

  Future<void> _forgetMissing(TroveDocument document) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove the entry for “${document.name}”?',
      message:
          'The file is no longer on disk. This only removes the leftover '
          'database row.',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    await context.read<LibraryController>().forgetMissingEntry(document);
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final documents = library.documents;

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      appBar: TroveAppHeader(
        actions: [
          IconButton(
            onPressed: _import,
            tooltip: 'Import a document',
            icon: const Icon(Icons.upload_file_outlined, size: 20),
          ),
          IconButton(
            onPressed: _openScan,
            tooltip: 'Scan a document',
            icon: const Icon(Icons.document_scanner_outlined, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: RefreshIndicator(
          color: TroveColors.primary,
          onRefresh: library.refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      'Documents',
                      style: TroveTypography.headlineLg.copyWith(
                        fontSize: 30,
                        color: TroveColors.onSurface,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Text(
                      library.totalDocuments == 0
                          ? 'EMPTY'
                          : '${library.totalDocuments} STORED'.toUpperCase(),
                      style: TroveTypography.labelSm.copyWith(
                        color: TroveColors.secondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Every file below is a PDF in this app\'s private storage.',
                style: TroveTypography.bodyMd.copyWith(
                  color: TroveColors.secondary,
                ),
              ),
              const SizedBox(height: 14),
              TroveSearchField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                onSubmit: () => context.read<LibraryController>().search(
                  _searchController.text,
                ),
                onClear: _clearSearch,
                hint: 'Search by name, category or pages',
              ),
              const SizedBox(height: 4),
              CategoryChipRow(
                categories: [
                  for (final category in TroveCategories.all)
                    (
                      key: category.key,
                      label: category.label,
                      icon: category.icon,
                    ),
                ],
                counts: library.categoryCounts,
                selectedKey: library.categoryFilter,
                totalCount: library.totalDocuments,
                onSelected: library.filterByCategory,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    library.isFiltered
                        ? '${documents.length} RESULT'
                              '${documents.length == 1 ? '' : 'S'}'
                        : '${documents.length} DOCUMENT'
                              '${documents.length == 1 ? '' : 'S'}',
                    style: TroveTypography.labelSm.copyWith(
                      color: TroveColors.secondary,
                    ),
                  ),
                  const Spacer(),
                  if (library.isFiltered)
                    GestureDetector(
                      onTap: () {
                        _clearSearch();
                        library.filterByCategory(null);
                      },
                      child: Text(
                        'RESET',
                        style: TroveTypography.labelSm.copyWith(
                          color: TroveColors.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (library.status == LibraryStatus.error)
                TroveErrorState(
                  message: library.error ?? 'The library could not be read.',
                  onRetry: library.refresh,
                )
              else if (library.status == LibraryStatus.loading &&
                  documents.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: TroveLoadingState(message: 'Reading local storage'),
                )
              else if (documents.isEmpty && library.isFiltered)
                TroveEmptyState(
                  icon: Icons.search_off,
                  title: 'Nothing matches',
                  subtitle:
                      'No stored document matches this search and category '
                      'combination.',
                  action: OutlinedButton(
                    onPressed: () {
                      _clearSearch();
                      library.filterByCategory(null);
                    },
                    child: const Text('Clear filters'),
                  ),
                )
              else if (documents.isEmpty)
                TroveEmptyState(
                  icon: Icons.folder_open_outlined,
                  title: 'No documents yet',
                  subtitle:
                      'Scan a page and TROVE writes a PDF into private storage '
                      'and records it in SQLite.',
                  action: FilledButton.icon(
                    onPressed: _openScan,
                    icon: const Icon(
                      Icons.document_scanner_outlined,
                      size: 18,
                    ),
                    label: const Text('Scan a document'),
                  ),
                )
              else
                for (final document in documents)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: TroveDocumentCard(
                      document: document,
                      fileMissing: !library.fileExists(document),
                      onTap: () => _open(document),
                      onRename: () => _rename(document),
                      onChangeCategory: () => _changeCategory(document),
                      onShare: () => _share(document),
                      onDelete: () => _delete(document),
                      onForgetMissing: () => _forgetMissing(document),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
