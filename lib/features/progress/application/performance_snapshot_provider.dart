import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../database/local_database.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../../daily_circuit/data/shared_preferences_streak_store.dart';
import '../domain/performance_analytics.dart';

class PerformanceSnapshot {
  const PerformanceSnapshot(
      {required this.sessions,
      required this.baselines,
      required this.fingerprint,
      required this.type,
      required this.weeklyActivityCount,
      required this.currentStreak});
  final List<BenchmarkSession> sessions;
  final Map<String, BenchmarkBaseline> baselines;
  final PerformanceFingerprint fingerprint;
  final PerformanceTypeResult type;
  final int weeklyActivityCount, currentStreak;
}

final performanceSnapshotProvider =
    FutureProvider<PerformanceSnapshot>((ref) async {
  final repository = SqliteBenchmarkRepository(LocalDatabase());
  final sessions = await repository.listRecentSessions(limit: 5000);
  final calculator = const BaselineCalculator();
  final baselines = <String, BenchmarkBaseline>{
    for (final definition in appBenchmarkRegistry.all)
      definition.id: calculator.calculate(definition.id, sessions)
  };
  final fingerprint =
      const PerformanceDimensionCalculator().calculate(baselines);
  final preferences = await SharedPreferences.getInstance();
  final previousName = preferences.getString('performance_type_name');
  final previous = previousName == null
      ? null
      : PerformanceTypeResult(
          name: previousName,
          explanation:
              preferences.getString('performance_type_explanation') ?? '',
          evidenceMargin: preferences.getDouble('performance_type_margin') ?? 0,
        );
  final type = const PerformanceTypeClassifier()
      .classify(fingerprint, previous: previous);
  await preferences.setString('performance_type_name', type.name);
  await preferences.setString('performance_type_explanation', type.explanation);
  await preferences.setDouble('performance_type_margin', type.evidenceMargin);
  final weekStart = DateTime.now().toUtc().subtract(const Duration(days: 7));
  final weekly = sessions
      .where((s) =>
          s.result?.validity == AttemptValidity.valid &&
          (s.completedAt ?? s.startedAt).toUtc().isAfter(weekStart))
      .length;
  final streak = await SharedPreferencesCircuitStreakStore(preferences).read();
  return PerformanceSnapshot(
      sessions: sessions,
      baselines: baselines,
      fingerprint: fingerprint,
      type: type,
      weeklyActivityCount: weekly,
      currentStreak: streak.current);
});

enum ProgressRange { sevenDays, thirtyDays, allTime }

class ProgressFilter {
  const ProgressFilter(
      {this.range = ProgressRange.thirtyDays, this.benchmarkId, this.category});
  final ProgressRange range;
  final String? benchmarkId, category;
  ProgressFilter copyWith(
          {ProgressRange? range,
          String? benchmarkId,
          String? category,
          bool clearBenchmark = false,
          bool clearCategory = false}) =>
      ProgressFilter(
          range: range ?? this.range,
          benchmarkId: clearBenchmark ? null : benchmarkId ?? this.benchmarkId,
          category: clearCategory ? null : category ?? this.category);
}

final progressFilterProvider =
    StateProvider<ProgressFilter>((_) => const ProgressFilter());

List<BenchmarkSession> applyProgressFilter(
    List<BenchmarkSession> sessions, ProgressFilter filter, DateTime now) {
  final cutoff = switch (filter.range) {
    ProgressRange.sevenDays => now.toUtc().subtract(const Duration(days: 7)),
    ProgressRange.thirtyDays => now.toUtc().subtract(const Duration(days: 30)),
    ProgressRange.allTime => null
  };
  return sessions.where((s) {
    final date = (s.completedAt ?? s.startedAt).toUtc();
    if (cutoff != null && date.isBefore(cutoff)) return false;
    if (filter.benchmarkId != null && s.benchmarkId != filter.benchmarkId) {
      return false;
    }
    if (filter.category != null &&
        appBenchmarkRegistry.findById(s.benchmarkId)?.category !=
            filter.category) {
      return false;
    }
    return true;
  }).toList();
}

List<String> generateInsights(PerformanceSnapshot snapshot) {
  if (snapshot.sessions.isEmpty) {
    return const ['Complete a benchmark to start building personal insights.'];
  }
  final insights = <String>[];
  for (final baseline in snapshot.baselines.values) {
    final name = appBenchmarkRegistry.findById(baseline.benchmarkId)?.name ??
        baseline.benchmarkId;
    if (!baseline.confident) continue;
    if (baseline.trend == TrendDirection.improving) {
      insights.add(
          'Your recent $name results are trending better relative to your own baseline.');
    }
    if (baseline.trend == TrendDirection.stable &&
        baseline.recentVariability < baseline.recentMedian.abs() * .1) {
      insights.add('Your recent $name results are more consistent.');
    }
  }
  if (insights.isEmpty) {
    insights
        .add('There is not enough history to identify a clear recent trend.');
  }
  return insights.take(3).toList();
}
