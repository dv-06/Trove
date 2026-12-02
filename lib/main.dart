import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

/// Entry point.
///
/// TROVE is portrait-only: the scanner and the library are laid out for one
/// hand, and a locked orientation keeps page geometry predictable on every
/// device used for the demo.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(<DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Color(0xFFFBF9F5),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const TroveApp());
}
