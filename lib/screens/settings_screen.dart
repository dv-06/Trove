import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/app_info.dart';
import '../core/formatting.dart';
import '../core/theme.dart';
import '../state/library_controller.dart';
import '../widgets/app_header.dart';
import '../widgets/dialogs.dart';
import '../widgets/shared_widgets.dart';

/// Settings: storage, privacy, clear-data and the OS concept map used for the
/// lab viva.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _clearing = false;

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

  Future<void> _clearData() async {
    final library = context.read<LibraryController>();
    final confirmed = await showConfirmDialog(
      context,
      title: 'Clear all local data?',
      message:
          '${library.totalDocuments} document'
          '${library.totalDocuments == 1 ? '' : 's'}, every stored PDF and '
          'thumbnail, and the SQLite database will be deleted from this '
          'device. This cannot be undone.',
      confirmLabel: 'Delete everything',
    );
    if (!confirmed || !mounted) return;

    setState(() => _clearing = true);
    try {
      await library.clearAll();
      if (!mounted) return;
      showTroveSnack(context, 'Local data cleared.');
    } catch (error) {
      if (!mounted) return;
      showTroveSnack(context, 'Clear failed. $error', isError: true);
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      appBar: const TroveAppHeader(actions: [SizedBox(width: 8)]),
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
                'Settings',
                style: TroveTypography.headlineLg.copyWith(
                  fontSize: 30,
                  color: TroveColors.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Storage, privacy and what this build demonstrates.',
                style: TroveTypography.bodyMd.copyWith(
                  color: TroveColors.secondary,
                ),
              ),
              const SizedBox(height: 18),
              const TroveSectionLabel('Storage'),
              TroveCard(
                children: [
                  _InfoRow(
                    title: 'Documents',
                    value: '${library.totalDocuments}',
                    mono: true,
                  ),
                  _InfoRow(
                    title: 'Scanned / imported',
                    value:
                        '${library.scannedDocuments} / ${library.importedDocuments}',
                    mono: true,
                  ),
                  _InfoRow(
                    title: 'PDF pages stored',
                    value: '${library.totalPages}',
                    mono: true,
                  ),
                  _InfoRow(
                    title: 'PDF size on disk',
                    value: formatBytes(library.documentBytes),
                    mono: true,
                  ),
                  _InfoRow(
                    title: 'Total app storage used',
                    value: formatBytes(library.storageBytes),
                    mono: true,
                    isLast: true,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const TroveSectionLabel('Local data'),
              TroveCard(
                children: [
                  _ActionRow(
                    icon: Icons.delete_sweep_outlined,
                    title: 'Clear local data',
                    subtitle:
                        'Deletes every PDF, thumbnail and database row, then '
                        'recreates an empty library.',
                    destructive: true,
                    busy: _clearing,
                    onTap: _clearing ? null : _clearData,
                    isLast: true,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const TroveSectionLabel('Privacy'),
              TroveCard(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: TroveColors.privacyGreen.withValues(
                            alpha: 0.1,
                          ),
                          borderRadius: TroveRadius.borderSm,
                          border: Border.all(
                            color: TroveColors.privacyGreen.withValues(
                              alpha: 0.3,
                            ),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.shield_outlined,
                              size: 13,
                              color: TroveColors.privacyGreen,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'OFFLINE BY DESIGN',
                              style: TroveTypography.labelSm.copyWith(
                                color: TroveColors.privacyGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    TroveInfo.privacySummary,
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.secondary,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Permissions requested: CAMERA (scanning) only. No internet '
                    'permission is declared, so the app cannot upload anything.',
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.secondary,
                      height: 1.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const TroveSectionLabel('Operating system concepts'),
              TroveCard(
                children: [
                  for (final concept in _osConcepts)
                    _ConceptRow(concept: concept),
                ],
              ),
              const SizedBox(height: 18),
              const TroveSectionLabel('About'),
              TroveCard(
                padding: const EdgeInsets.all(14),
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/branding/trove_mark.png',
                        width: 34,
                        height: 34,
                        filterQuality: FilterQuality.medium,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              TroveInfo.appName,
                              style: TroveTypography.headlineSm.copyWith(
                                color: TroveColors.onSurface,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              TroveInfo.tagline,
                              style: TroveTypography.bodySm.copyWith(
                                color: TroveColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  _InfoRow(title: 'Version', value: TroveInfo.versionLabel, mono: true),
                  _InfoRow(
                    title: 'Build target',
                    value: 'Android · Flutter',
                    mono: true,
                  ),
                  _InfoRow(
                    title: 'Package',
                    value: 'com.trove.trove',
                    mono: true,
                    isLast: true,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'TROVE · Basics of Operating Systems lab',
                  style: TroveTypography.labelSm.copyWith(
                    color: TroveColors.secondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The lab mapping, shown in-app so it can be demonstrated during a viva.
const List<({String concept, String detail})> _osConcepts = [
  (
    concept: 'File management',
    detail:
        'Every document is a PDF file under app-private storage. Create, read, '
        'rename and delete all run through dart:io.',
  ),
  (
    concept: 'SQLite database',
    detail:
        'Document metadata lives in trove.sqlite. Search and category filters '
        'are SQL queries with indexes on updated_at and category.',
  ),
  (
    concept: 'Permissions',
    detail:
        'CAMERA is declared in the manifest and requested at runtime; a '
        'permanent denial routes to Android settings.',
  ),
  (
    concept: 'Intents',
    detail:
        'Open and Share dispatch ACTION_VIEW / ACTION_SEND with a FileProvider '
        'content URI handled by Kotlin.',
  ),
  (
    concept: 'Process lifecycle',
    detail:
        'The camera is released when the app leaves the foreground and '
        're-acquired on resume, so another app can take the device.',
  ),
  (
    concept: 'Storage management',
    detail:
        'PDFs and thumbnails are separated, cache is used for scan pages, and '
        'missing files are detected and reported instead of crashing.',
  ),
  (
    concept: 'Concurrency',
    detail:
        'PDF building, thumbnailing and perspective correction run on '
        'background isolates so the UI thread never blocks.',
  ),
];

class _ConceptRow extends StatelessWidget {
  const _ConceptRow({required this.concept});

  final ({String concept, String detail}) concept;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: TroveColors.surfaceContainerHighest),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            concept.concept,
            style: TroveTypography.bodyMd.copyWith(
              color: TroveColors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            concept.detail,
            style: TroveTypography.bodySm.copyWith(
              color: TroveColors.secondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.title,
    required this.value,
    this.mono = false,
    this.isLast = false,
  });

  final String title;
  final String value;
  final bool mono;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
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
          Expanded(
            child: Text(
              title,
              style: TroveTypography.bodyMd.copyWith(
                color: TroveColors.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: mono
                ? TroveTypography.labelMd.copyWith(
                    color: TroveColors.secondary,
                  )
                : TroveTypography.bodySm.copyWith(
                    color: TroveColors.secondary,
                  ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.busy = false,
    this.destructive = false,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool busy;
  final bool destructive;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? TroveColors.error : TroveColors.onSurface;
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
            Icon(icon, size: 20, color: destructive ? TroveColors.error : TroveColors.secondary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TroveTypography.bodyMd.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TroveTypography.bodySm.copyWith(
                      color: TroveColors.secondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            if (busy)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: TroveColors.primary,
                ),
              )
            else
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
