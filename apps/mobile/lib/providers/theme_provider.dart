import 'package:flutter/material.dart';

import '../services/user_preferences_service.dart';
import '../theme/pikup_colors.dart';

/// App uses the fixed China Shop Sourcing red. Extra enum values kept only for
/// migrating older saved preferences.
enum AccentTheme { black, orange, blue, green, darkGray }

class ThemeProvider with ChangeNotifier {
  AccentTheme _accentTheme = AccentTheme.orange;
  int? _loadedUserId;

  AccentTheme get accentTheme => AccentTheme.orange;

  Color get accentColor => PikUpPalette.brand;

  static Color colorForAccent(AccentTheme theme) => PikUpPalette.brand;

  Future<void> loadForUser({
    int? userId,
    String? email,
    String? firebaseUid,
  }) async {
    _accentTheme = AccentTheme.orange;
    if (userId == null) {
      _loadedUserId = null;
      notifyListeners();
      return;
    }

    if (_loadedUserId == userId) {
      notifyListeners();
      return;
    }

    if (email != null && email.isNotEmpty) {
      await UserPreferencesService.instance.syncFromCloud(
        userId: userId,
        email: email,
        firebaseUid: firebaseUid,
      );
    }

    await UserPreferencesService.instance.saveAccentTheme(
      userId,
      AccentTheme.orange.name,
      email: email ?? '',
      firebaseUid: firebaseUid,
    );

    _loadedUserId = userId;
    notifyListeners();
  }

  Future<void> setAccentTheme(
    AccentTheme theme, {
    required int userId,
    required String email,
    String? firebaseUid,
  }) async {
    _accentTheme = AccentTheme.orange;
    _loadedUserId = userId;
    await UserPreferencesService.instance.saveAccentTheme(
      userId,
      AccentTheme.orange.name,
      email: email,
      firebaseUid: firebaseUid,
    );
    notifyListeners();
  }
}
