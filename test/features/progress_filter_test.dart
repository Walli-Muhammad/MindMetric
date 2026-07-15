import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/app_benchmark_registry.dart';
import 'package:mindmetric/features/progress/application/performance_snapshot_provider.dart';

import 'performance_analytics_test.dart' show session;

void main() {
  test('filters history by time and benchmark', () {
    final now = DateTime.utc(2026, 1, 20);
    final sessions = [session(1, 300), session(19, 280)];
    final result = applyProgressFilter(
        sessions,
        const ProgressFilter(
            range: ProgressRange.sevenDays,
            benchmarkId: BenchmarkIds.reactionTime),
        now);
    expect(result.map((e) => e.result!.primaryMetric.numericValue), [280]);
  });
}
