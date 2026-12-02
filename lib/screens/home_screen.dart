import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/formatting.dart';
import '../core/theme.dart';
import '../models/document.dart';
import '../state/library_controller.dart';
import '../state/trove_navigation.dart';
import '../widgets/app_header.dart';
import '../widgets/dialogs.dart';
import '../widgets/document_card.dart';
import '../widgets/shared_widgets.dart';
import 'document_detail_screen.dart';
import 'scan/scan_capture_screen.dart';

/// The dashboard: a one-screen answer to "what do I have, and what next?".
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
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

  Future<void> _startScan() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ScanCaptureScreen()),
    );
    if (!mounted) return;
    await context.read<LibraryController>().refresh();
  }

  Future<void> _importDocument() async {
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

  void _openLibrary() => context.read<TroveNavigation>().openDocuments();

  Future<void> _openDocument(TroveDocument document) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DocumentDetailScreen(documentId: document.id),
      ),
    );
    if (!mounted) return;
    await context.read<LibraryController>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final recent = library.recentDocuments;

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      appBar: const TroveAppHeader(),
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
              Text(
                'Your archive',
                style: TroveTypography.headlineLgMobile.copyWith(
                  color: TroveColors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Scan, file and find every paper that matters — '
                'stored on this device only.',
                style: TroveTypography.bodyMd.copyWith(
                  color: TroveColors.secondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              if (library.status == LibraryStatus.error)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: TroveErrorState(
                    message: library.error ?? 'The library could not be read.',
                    onRetry: library.refresh,
                  ),
                )
              else if (library.status == LibraryStatus.loading &&
                  library.totalDocuments == 0)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: TroveLoadingState(message: 'Opening local storage'),
                )
              else ...[
                _StatStrip(library: library),
                const SizedBox(height: 18),
                if (library.missingFileCount > 0) ...[
                  _MissingFilesBanner(count: library.missingFileCount),
                  const SizedBox(height: 12),
                ],
                _ScanActionCard(onTap: _startScan),
                const SizedBox(height: 8),
                _ActionRow(
                  icon: Icons.folder_open_outlined,
                  title: 'All documents',
                  subtitle: library.totalDocuments == 0
                      ? 'Nothing filed yet'
                      : '${library.totalDocuments} in the library',
                  onTap: _openLibrary,
                ),
                _ActionRow(
                  icon: Icons.upload_file_outlined,
                  title: 'Import a PDF or image',
                  subtitle: 'Copied into TROVE from the device',
                  onTap: _importDocument,
                ),
                const SizedBox(height: 20),
                if (library.totalDocuments == 0)
                  _EmptyArchive(onScan: _startScan, onImport: _importDocument)
                else ...[
                  TroveSectionLabel(
                    'Recent',
                    trailing: GestureDetector(
                      onTap: _openLibrary,
                      child: Text(
                        'SEE ALL',
                        style: TroveTypography.labelSm.copyWith(
                          color: TroveColors.primary,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 186,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: recent.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, index) {
                        final document = recent[index];
                        return TroveRecentTile(
                          document: document,
                          onTap: () => _openDocument(document),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Three counters: total documents, scanned pages, bytes on disk.
class _StatStrip extends StatelessWidget {
  const _StatStrip({required this.library});

  final LibraryController library;

  @override
  Widget build(BuildContext context) {
    final tiles = <Widget>[
      _StatTile(
        label: 'DOCUMENTS',
        value: '${library.totalDocuments}',
        icon: Icons.folder_outlined,
      ),
      _StatTile(
        label: 'SCANNED',
        value: '${library.scannedDocuments}',
        icon: Icons.document_scanner_outlined,
      ),
      _StatTile(
        label: 'ON DISK',
        value: formatBytes(library.storageBytes),
        icon: Icons.sd_storage_outlined,
      ),
    ];

    // IntrinsicHeight gives the Row a bounded height, so `stretch` can make the
    // three tiles equal height. Inside a ListView the height is otherwise
    // unbounded and the Row would grow to fill the whole scroll viewport,
    // pushing every later section off-screen.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < tiles.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(child: tiles[index]),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: TroveColors.primary),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: TroveTypography.headlineMd.copyWith(
                color: TroveColors.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TroveTypography.labelSm.copyWith(
              color: TroveColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ScanActionCard extends StatelessWidget {
  const _ScanActionCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: TroveColors.primary,
      borderRadius: TroveRadius.borderLg,
      child: InkWell(
        onTap: onTap,
        borderRadius: TroveRadius.borderLg,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: TroveColors.onPrimary.withValues(alpha: 0.16),
                  borderRadius: TroveRadius.borderLg,
                ),
                child: const Icon(
                  Icons.document_scanner_outlined,
                  size: 20,
                  color: TroveColors.onPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Scan a document',
                      style: TroveTypography.bodyLg.copyWith(
                        color: TroveColors.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Camera → crop → multi-page PDF',
                      style: TroveTypography.bodySm.copyWith(
                        color: TroveColors.onPrimary.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward,
                size: 18,
                color: TroveColors.onPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        child: InkWell(
          onTap: onTap,
          borderRadius: TroveRadius.borderLg,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: TroveRadius.borderLg,
              border: Border.all(color: TroveColors.structuralLine),
            ),
            child: Row(
              children: [
                Icon(icon, size: 18, color: TroveColors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TroveTypography.bodyMd.copyWith(
                          color: TroveColors.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: TroveTypography.bodySm.copyWith(
                          color: TroveColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: TroveColors.secondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyArchive extends StatelessWidget {
  const _EmptyArchive({required this.onScan, required this.onImport});

  final VoidCallback onScan;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 22,
            color: TroveColors.primary,
          ),
          const SizedBox(height: 12),
          Text(
            'Your archive is empty',
            style: TroveTypography.headlineSm.copyWith(
              color: TroveColors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Scan your first page and TROVE will build a PDF, store it on this '
            'device and file it under a category you choose.',
            style: TroveTypography.bodyMd.copyWith(
              color: TroveColors.secondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.document_scanner_outlined, size: 18),
                label: const Text('Scan'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: onImport,
                child: const Text('Import'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MissingFilesBanner extends StatelessWidget {
  const _MissingFilesBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: TroveColors.errorContainer.withValues(alpha: 0.5),
        borderRadius: TroveRadius.borderLg,
        border: Border.all(
          color: TroveColors.error.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.link_off,
            size: 16,
            color: TroveColors.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              count == 1
                  ? '1 entry points to a file that is no longer on disk.'
                  : '$count entries point to files that are no longer on disk.',
              style: TroveTypography.bodySm.copyWith(
                color: TroveColors.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
