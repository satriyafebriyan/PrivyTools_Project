import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';

/// Manages the active [ThemeMode] and persists user preference locally.
///
/// Defaults to [ThemeMode.light] when no preference has been saved.
class ThemeController extends ChangeNotifier {
  ThemeController({
    this._preferences,
    ThemeMode initialMode = ThemeMode.light,
  }) : _themeMode = initialMode;

  SharedPreferences? _preferences;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  /// Loads persisted theme preference from [SharedPreferences].
  Future<void> load() async {
    _preferences ??= await SharedPreferences.getInstance();
    final stored = _preferences?.getString(AppConstants.themePreferenceKey);
    final parsed = _parseThemeMode(stored);
    if (parsed != _themeMode) {
      _themeMode = parsed;
      notifyListeners();
    }
  }

  /// Applies [mode] immediately without restart and saves it locally.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();

    _preferences ??= await SharedPreferences.getInstance();
    await _preferences?.setString(
      AppConstants.themePreferenceKey,
      _serializeThemeMode(mode),
    );
  }

  static ThemeMode _parseThemeMode(String? value) {
    switch (value) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'light':
      default:
        return ThemeMode.light;
    }
  }

  static String _serializeThemeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.system:
        return 'system';
      case ThemeMode.dark:
        return 'dark';
    }
  }
}
