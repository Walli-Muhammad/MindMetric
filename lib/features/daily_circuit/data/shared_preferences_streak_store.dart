import 'package:shared_preferences/shared_preferences.dart';

import '../domain/daily_circuit_logic.dart';

class SharedPreferencesCircuitStreakStore implements CircuitStreakStore {
  SharedPreferencesCircuitStreakStore(this.preferences);
  final SharedPreferences preferences;
  @override
  Future<StreakState> read() async => StreakState(
      current: preferences.getInt('circuit_current_streak') ?? 0,
      longest: preferences.getInt('circuit_longest_streak') ?? 0,
      lastCompletedDateKey:
          preferences.getString('circuit_last_completed_utc'));
  @override
  Future<void> write(StreakState state) async {
    await preferences.setInt('circuit_current_streak', state.current);
    await preferences.setInt('circuit_longest_streak', state.longest);
    if (state.lastCompletedDateKey != null) {
      await preferences.setString(
          'circuit_last_completed_utc', state.lastCompletedDateKey!);
    }
  }
}
