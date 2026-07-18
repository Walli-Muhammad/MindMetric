import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// One hidden beat interval, always shorter than fifteen seconds.
class TimeSenseTrial {
  const TimeSenseTrial({required this.index, required this.target});

  final int index;
  final Duration target;

  TimeSenseTrial withPresentedDuration(Duration duration) =>
      TimeSenseTrial(index: index, target: duration);
}

/// A player's centisecond estimate for a presented interval.
class TimeSenseOutcome {
  const TimeSenseOutcome(
      {required this.trial, required this.estimated, this.invalidReason});

  final TimeSenseTrial trial;
  final Duration estimated;
  final String? invalidReason;

  double get signedErrorMs => (estimated - trial.target).inMicroseconds / 1000;
  double get absoluteErrorMs => signedErrorMs.abs();
  double get percentageError =>
      absoluteErrorMs / (trial.target.inMicroseconds / 1000) * 100;
}

/// Generates three deterministic intervals from 5.00 through 14.00 seconds.
class TimeSenseGenerator {
  TimeSenseGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;

  List<TimeSenseTrial> generate({int count = 3}) => List.generate(count, (i) {
        final centiseconds = 500 + _random.nextInt(901);
        return TimeSenseTrial(
            index: i, target: Duration(milliseconds: centiseconds * 10));
      });
}

/// Version 2 game score: 75% closeness and 25% error consistency.
class TimeSenseCalculator {
  const TimeSenseCalculator();

  BenchmarkResult calculate(List<TimeSenseOutcome> outcomes) {
    final valid = outcomes.where((o) => o.invalidReason == null).toList();
    final absolute = valid.map((o) => o.absoluteErrorMs).toList();
    final signed = valid.map((o) => o.signedErrorMs).toList();
    final percentages = valid.map((o) => o.percentageError).toList();
    double mean(List<double> values) =>
        values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
    final mae = mean(absolute), mape = mean(percentages), bias = mean(signed);
    final variance = absolute.length < 2
        ? 0.0
        : absolute.map((v) => math.pow(v - mae, 2)).reduce((a, b) => a + b) /
            absolute.length;
    final variability = math.sqrt(variance).toDouble();
    final consistency = absolute.isEmpty
        ? 0.0
        : (1 - variability / (mae + 500)).clamp(0, 1).toDouble();
    final closeness = (1 - mape / 100).clamp(0, 1).toDouble();
    final score = 100 * (.75 * closeness + .25 * consistency);
    final tendency = bias.abs() < 100
        ? 'roughly balanced'
        : bias < 0
            ? 'generally early'
            : 'generally late';
    return BenchmarkResult(
        primaryMetric: MetricValue(
            key: 'mean_absolute_error_seconds',
            displayName: 'Average absolute error',
            numericValue: mae / 1000,
            unit: 's',
            lowerIsBetter: true,
            precision: 2),
        secondaryMetrics: [
          MetricValue(
              key: 'mean_percentage_error',
              displayName: 'Mean percentage error',
              numericValue: mape,
              unit: '%',
              lowerIsBetter: true,
              precision: 1),
          MetricValue(
              key: 'signed_error_seconds',
              displayName: 'Average signed error',
              numericValue: bias / 1000,
              unit: 's',
              precision: 2),
          MetricValue(
              key: 'variability_seconds',
              displayName: 'Error variability',
              numericValue: variability / 1000,
              unit: 's',
              lowerIsBetter: true,
              precision: 2)
        ],
        gameScore: score.clamp(0, 100).toDouble(),
        consistencyScore: consistency,
        validity:
            valid.length >= 3 ? AttemptValidity.valid : AttemptValidity.invalid,
        summary:
            'Your estimates were $tendency. This is a game-performance result, not a diagnostic measure.',
        benchmarkVersion: timeSenseDefinition.version);
  }
}
