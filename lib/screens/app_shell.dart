import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/library_controller.dart';
import '../state/trove_navigation.dart';
import 'documents_screen.dart';
import 'home_screen.dart';
import 'scan/scan_capture_screen.dart';
import 'settings_screen.dart';

/// Bottom-navigation shell: Home, Documents, Scan, Settings.
///
/// Scan is a destination but not a page — selecting it pushes the full-screen
/// camera and leaves the current tab selected, so backing out of the scanner
/// returns to exactly where the user was.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  static const int _scanBarIndex = 2;

  Future<void> _openScanner() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ScanCaptureScreen()),
    );
    if (!mounted) return;
    await context.read<LibraryController>().refresh();
  }

  @override
  Widget build(BuildContext context) {
    final navigation = context.watch<TroveNavigation>();
    final library = context.watch<LibraryController>();

    return Scaffold(
      backgroundColor: TroveColors.canvasBase,
      body: IndexedStack(
        index: navigation.index,
        children: const [
          HomeScreen(),
          DocumentsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigation.index == TroveNavigation.settingsTab
            ? 3
            : navigation.index,
        onDestinationSelected: (index) {
          if (index == _scanBarIndex) {
            _openScanner();
            return;
          }
          navigation.goTo(
            index == 3 ? TroveNavigation.settingsTab : index,
          );
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: library.totalDocuments > 0,
              label: Text('${library.totalDocuments}'),
              backgroundColor: TroveColors.primary,
              textColor: TroveColors.onPrimary,
              child: const Icon(Icons.folder_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: library.totalDocuments > 0,
              label: Text('${library.totalDocuments}'),
              backgroundColor: TroveColors.primary,
              textColor: TroveColors.onPrimary,
              child: const Icon(Icons.folder),
            ),
            label: 'Documents',
          ),
          const NavigationDestination(
            icon: Icon(Icons.document_scanner_outlined),
            selectedIcon: Icon(Icons.document_scanner),
            label: 'Scan',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
