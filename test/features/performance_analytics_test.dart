import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/app_benchmark_registry.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/features/progress/domain/performance_analytics.dart';

BenchmarkSession session(int day, double value,
        {bool valid = true, bool lowerIsBetter = true}) =>
    BenchmarkSession(
      sessionId: 'session-$day-$value',
      benchmarkId: BenchmarkIds.reactionTime,
      benchmarkVersion: 1,
      startedAt: DateTime.utc(2026, 1, day),
      completedAt: DateTime.utc(2026, 1, day),
      status: BenchmarkStatus.completed,
      seed: day,
      result: BenchmarkResult(
        primaryMetric: MetricValue(
            key: 'metric',
            displayName: 'Metric',
            numericValue: value,
            unit: 'ms',
            lowerIsBetter: lowerIsBetter),
        gameScore: 50,
        consistencyScore: 50,
        validity: valid ? AttemptValidity.valid : AttemptValidity.invalid,
        summary: '',
        benchmarkVersion: 1,
      ),
    );

DimensionScore dimension(PerformanceDimension value, double score) =>
    DimensionScore(
        dimension: value,
        value: score,
        contributions: const [
          DimensionContribution(
              benchmarkId: 'test',
              weight: 1,
              personalIndex: 50,
              explanation: 'test')
        ],
        confident: true);

void main() {
  group('personal baseline', () {
    test('requires enough valid history and excludes invalid sessions', () {
      final baseline = const BaselineCalculator().calculate(
          BenchmarkIds.reactionTime,
          [session(1, 300), session(2, 10, valid: false)]);
      expect(baseline.sessionCount, 1);
      expect(baseline.confident, isFalse);
      expect(baseline.personalBest, 300);
    });

    test('uses robust median and MAD despite one extreme outlier', () {
      final baseline = const BaselineCalculator().calculate(
          BenchmarkIds.reactionTime,
          [300, 302, 298, 301, 5000]
              .indexed
              .map((e) => session(e.$1 + 1, e.$2.toDouble()))
              .toList());
      expect(baseline.recentMedian, 301);
      expect(baseline.recentVariability, lessThan(10));
      expect(baseline.confident, isTrue);
    });

    test('recognizes improvement when lower values are better', () {
      final baseline = const BaselineCalculator().calculate(
          BenchmarkIds.reactionTime,
          [350, 340, 330, 300, 290, 280]
              .indexed
              .map((e) => session(e.$1 + 1, e.$2.toDouble()))
              .toList());
      expect(baseline.trend, TrendDirection.improving);
      expect(baseline.personalBest, 280);
    });
  });

  test('fingerprint formula is versioned and bounded', () {
    final baseline = const BaselineCalculator().calculate(
        BenchmarkIds.reactionTime,
        [300, 295, 290, 285, 280]
            .indexed
            .map((e) => session(e.$1 + 1, e.$2.toDouble()))
            .toList());
    final result = const PerformanceDimensionCalculator()
        .calculate({BenchmarkIds.reactionTime: baseline});
    expect(result.version, 2);
    expect(result.dimensions[PerformanceDimension.speed]!.value,
        inInclusiveRange(0, 100));
    expect(
        result.dimensions[PerformanceDimension.speed]!.contributions.single
            .explanation,
        contains('Reaction Time'));
  });

  test('classification is positive and resists low-margin flicker', () {
    final scores = {
      for (final value in PerformanceDimension.values)
        value: dimension(value, 60),
      PerformanceDimension.speed: dimension(PerformanceDimension.speed, 72),
      PerformanceDimension.control: dimension(PerformanceDimension.control, 70),
    };
    final fingerprint = PerformanceFingerprint(
        version: 1, dimensions: scores, confidentDimensionCount: 6);
    final classifier = const PerformanceTypeClassifier();
    final result = classifier.classify(fingerprint);
    expect(result.name, 'Fast and Controlled');
    final retained = classifier.classify(
        PerformanceFingerprint(
            version: 1,
            dimensions: {
              ...scores,
              PerformanceDimension.speed:
                  dimension(PerformanceDimension.speed, 69),
              PerformanceDimension.control:
                  dimension(PerformanceDimension.control, 69),
            },
            confidentDimensionCount: 6),
        previous: result);
    expect(retained.name, result.name);
  });
}
