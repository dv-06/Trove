import 'package:flutter/material.dart';

/// Which bottom-navigation destination is showing.
///
/// Kept separate from the widget so a screen deep in the tree (the dashboard's
/// "See all" action, for example) can move the shell to another tab.
class TroveNavigation extends ChangeNotifier {
  static const int homeTab = 0;
  static const int documentsTab = 1;
  static const int settingsTab = 2;

  int _index = homeTab;

  int get index => _index;

  void goTo(int index) {
    if (index == _index) return;
    _index = index;
    notifyListeners();
  }

  void openDocuments() => goTo(documentsTab);
}
