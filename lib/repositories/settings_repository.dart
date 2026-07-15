import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight user preferences kept outside the benchmark database.
class SettingsRepository {
  SettingsRepository(this.preferences);
  final SharedPreferences preferences;
  String get themeMode => preferences.getString('theme_mode') ?? 'system';
  bool get soundEnabled => preferences.getBool('sound_enabled') ?? true;
  bool get hapticsEnabled => preferences.getBool('haptics_enabled') ?? true;
  bool get reducedMotion => preferences.getBool('reduced_motion') ?? false;
  bool get onboardingComplete =>
      preferences.getBool('onboarding_complete') ?? false;
  Future<void> setThemeMode(String value) =>
      preferences.setString('theme_mode', value);
  Future<void> setSoundEnabled(bool value) =>
      preferences.setBool('sound_enabled', value);
  Future<void> setHapticsEnabled(bool value) =>
      preferences.setBool('haptics_enabled', value);
  Future<void> setReducedMotion(bool value) =>
      preferences.setBool('reduced_motion', value);
  Future<void> setOnboardingComplete(bool value) =>
      preferences.setBool('onboarding_complete', value);
  Future<void> deleteAllSettings() async {
    await preferences.clear();
  }
}
