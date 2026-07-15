import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// Generates reproducible pre-signal waits from the session seed.
class ReactionWaitGenerator {
  ReactionWaitGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;
  Duration next() => Duration(milliseconds: 1500 + _random.nextInt(2501));
}

/// Version 1 reaction-time scoring. Median reaction time is the primary metric.
class ReactionTimeResultCalculator implements ResultCalculator {
  const ReactionTimeResultCalculator();

  static double median(List<double> values) {
    final sorted = [...values]..sort();
    if (sorted.isEmpty) return 0;
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  static double consistency(List<double> values) {
    if (values.length < 2) return 1;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance =
        values.map((v) => math.pow(v - mean, 2)).reduce((a, b) => a + b) /
            values.length;
    return (1 - math.sqrt(variance) / mean).clamp(0, 1).toDouble();
  }

  @override
  BenchmarkResult calculate(
      BenchmarkDefinition definition, List<BenchmarkAttempt> attempts) {
    final values = attempts
        .where((a) => a.validity == AttemptValidity.valid)
        .expand((a) => a.rawMetrics)
        .where((m) => m.key == 'reaction_ms')
        .map((m) => m.numericValue)
        .toList();
    final falseStarts =
        attempts.where((a) => a.invalidReason == 'false_start').length;
    final valid = values.length >= definition.minimumRecommendedAttempts;
    final mean =
        values.isEmpty ? 0.0 : values.reduce((a, b) => a + b) / values.length;
    final medianMs = median(values);
    final consistencyScore = consistency(values);
    return BenchmarkResult(
      primaryMetric: MetricValue(
          key: 'median_ms',
          displayName: 'Median',
          numericValue: medianMs,
          unit: 'ms',
          lowerIsBetter: true,
          precision: 0),
      secondaryMetrics: [
        MetricValue(
            key: 'mean_ms',
            displayName: 'Mean',
            numericValue: mean,
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'fastest_ms',
            displayName: 'Fastest',
            numericValue: values.isEmpty ? 0.0 : values.reduce(math.min),
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'slowest_ms',
            displayName: 'Slowest',
            numericValue: values.isEmpty ? 0.0 : values.reduce(math.max),
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'false_starts',
            displayName: 'False starts',
            numericValue: falseStarts.toDouble(),
            unit: 'count'),
      ],
      gameScore: valid ? (1000 - medianMs).clamp(0, 1000).toDouble() : 0,
      consistencyScore: consistencyScore,
      validity: valid ? AttemptValidity.valid : AttemptValidity.invalid,
      summary: valid
          ? 'Median ${medianMs.round()} ms across ${values.length} valid trials.'
          : 'Not enough valid trials to complete this session.',
      benchmarkVersion: reactionTimeDefinition.version,
    );
  }
}
