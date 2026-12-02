import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_info.dart';
import 'core/theme.dart';
import 'screens/app_shell.dart';
import 'state/library_controller.dart';
import 'state/trove_navigation.dart';

/// TROVE application root.
///
/// Two controllers only: the document library (database + files) and the
/// bottom-navigation index. Everything else is local widget state.
class TroveApp extends StatefulWidget {
  const TroveApp({super.key, this.library});

  /// Substituted in tests so widget tests can use an in-memory database.
  final LibraryController? library;

  @override
  State<TroveApp> createState() => _TroveAppState();
}

class _TroveAppState extends State<TroveApp> {
  late final LibraryController _library;
  late final TroveNavigation _navigation;

  @override
  void initState() {
    super.initState();
    _library = widget.library ?? LibraryController();
    _navigation = TroveNavigation();
  }

  @override
  void dispose() {
    if (widget.library == null) _library.dispose();
    _navigation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<LibraryController>.value(value: _library),
        ChangeNotifierProvider<TroveNavigation>.value(value: _navigation),
      ],
      child: MaterialApp(
        title: TroveInfo.appName,
        debugShowCheckedModeBanner: false,
        theme: TroveTheme.light,
        home: const AppShell(),
      ),
    );
  }
}
