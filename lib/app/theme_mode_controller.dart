import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../repositories/settings_repository.dart';

/// Owns the persisted system, light, or dark appearance preference.
class ThemeModeController extends StateNotifier<ThemeMode> {
  ThemeModeController() : super(ThemeMode.system) {
    _load();
  }

  Future<void> _load() async {
    final repository =
        SettingsRepository(await SharedPreferences.getInstance());
    state = _decode(repository.themeMode);
  }

  /// Applies and persists a theme selection.
  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final repository =
        SettingsRepository(await SharedPreferences.getInstance());
    await repository.setThemeMode(mode.name);
  }

  static ThemeMode _decode(String value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}

final themeModeProvider = StateNotifierProvider<ThemeModeController, ThemeMode>(
    (_) => ThemeModeController());
