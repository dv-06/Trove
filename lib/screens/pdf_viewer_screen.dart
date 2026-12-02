import 'dart:io';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/platform/android_intents.dart';
import '../data/platform/pdf_preview.dart';
import '../widgets/dialogs.dart';
import '../widgets/shared_widgets.dart';

/// In-app PDF reader.
///
/// Each page is rendered by Android's `PdfRenderer` into a PNG in the cache
/// directory and shown as an image, so a document can be read inside TROVE
/// without another app and without a network round trip. "Open in app" and
/// "Share" hand the same file to Android through an intent instead.
class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({
    super.key,
    required this.filePath,
    required this.title,
  });

  final String filePath;
  final String title;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  late Future<int?> _pageCount;

  @override
  void initState() {
    super.initState();
    _pageCount = PdfPreviewService.pageCount(widget.filePath);
  }

  @override
  Widget build(BuildContext context) {
    final exists = File(widget.filePath).existsSync();

    return Scaffold(
      backgroundColor: TroveColors.surfaceContainer,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back, size: 20),
        ),
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TroveTypography.headlineSm.copyWith(
            color: TroveColors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Open in another app',
            icon: const Icon(Icons.open_in_new, size: 20),
            onPressed: () async {
              final result = await AndroidIntents.openFile(widget.filePath);
              if (!context.mounted || result.handled) return;
              showTroveSnack(
                context,
                result.message ?? 'No installed app can open PDFs.',
                isError: true,
              );
            },
          ),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share, size: 20),
            onPressed: () async {
              final result = await AndroidIntents.shareFile(widget.filePath);
              if (!context.mounted || result.handled) return;
              showTroveSnack(
                context,
                result.message ?? 'Sharing is unavailable.',
                isError: true,
              );
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: !exists
          ? const TroveEmptyState(
              icon: Icons.link_off,
              title: 'This PDF is not on disk',
              subtitle:
                  'The database row survived but the file was removed outside '
                  'TROVE.',
            )
          : FutureBuilder<int?>(
              future: _pageCount,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const TroveLoadingState(message: 'Opening PDF');
                }
                final pages = snapshot.data;
                if (pages == null || pages == 0) {
                  return const TroveErrorState(
                    message:
                        'Android could not read this PDF. It may be password '
                        'protected or damaged.',
                  );
                }
                final width = MediaQuery.sizeOf(context).width;
                final renderWidth = (width * MediaQuery.devicePixelRatioOf(
                          context,
                        ))
                    .round()
                    .clamp(600, 1600);

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  itemCount: pages,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) => _PdfPage(
                    filePath: widget.filePath,
                    index: index,
                    total: pages,
                    renderWidth: renderWidth,
                  ),
                );
              },
            ),
    );
  }
}

class _PdfPage extends StatefulWidget {
  const _PdfPage({
    required this.filePath,
    required this.index,
    required this.total,
    required this.renderWidth,
  });

  final String filePath;
  final int index;
  final int total;
  final int renderWidth;

  @override
  State<_PdfPage> createState() => _PdfPageState();
}

class _PdfPageState extends State<_PdfPage> {
  late Future<String?> _image;

  @override
  void initState() {
    super.initState();
    _image = PdfPreviewService.renderPage(
      widget.filePath,
      index: widget.index,
      width: widget.renderWidth,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: TroveColors.surfaceContainerLowest,
        borderRadius: TroveRadius.borderLg,
        border: Border.all(color: TroveColors.structuralLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          FutureBuilder<String?>(
            future: _image,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 320,
                  child: TroveLoadingState(message: 'Rendering page'),
                );
              }
              final path = snapshot.data;
              if (path == null) {
                return const SizedBox(
                  height: 160,
                  child: Center(
                    child: Text(
                      'This page could not be rendered.',
                      style: TextStyle(
                        fontFamily: TroveTypography.sans,
                        fontSize: 12,
                        color: TroveColors.secondary,
                      ),
                    ),
                  ),
                );
              }
              return InteractiveViewer(
                maxScale: 4,
                child: Image.file(
                  File(path),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'PAGE ${widget.index + 1} OF ${widget.total}',
              style: TroveTypography.labelSm.copyWith(
                color: TroveColors.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
