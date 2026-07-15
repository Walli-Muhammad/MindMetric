import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

enum TimeSenseMode { produce, reproduce }

class TimeSenseTrial {
  const TimeSenseTrial(
      {required this.index, required this.target, required this.mode});
  final int index;
  final Duration target;
  final TimeSenseMode mode;
}

class TimeSenseOutcome {
  const TimeSenseOutcome(
      {required this.trial, required this.estimated, this.invalidReason});
  final TimeSenseTrial trial;
  final Duration estimated;
  final String? invalidReason;
  double get signedErrorMs => (estimated - trial.target).inMicroseconds / 1000;
  double get absoluteErrorMs => signedErrorMs.abs();
  double get percentageError =>
      absoluteErrorMs / trial.target.inMilliseconds * 100;
}

class TimeSenseGenerator {
  TimeSenseGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;
  List<TimeSenseTrial> generate() {
    final durations = [3, 5, 8, 3, 5, 8];
    for (var i = durations.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final value = durations[i];
      durations[i] = durations[j];
      durations[j] = value;
    }
    return List.generate(
        durations.length,
        (i) => TimeSenseTrial(
            index: i,
            target: Duration(seconds: durations[i]),
            mode: i.isEven ? TimeSenseMode.produce : TimeSenseMode.reproduce));
  }
}

/// Version 1 score: 75% closeness by mean percentage error and 25% consistency.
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
        : (1 - variability / (mae + 1)).clamp(0, 1).toDouble();
    final closeness = (1 - mape / 100).clamp(0, 1).toDouble();
    final score = 100 * (.75 * closeness + .25 * consistency);
    final tendency = bias.abs() < 100
        ? 'roughly balanced'
        : bias < 0
            ? 'generally early'
            : 'generally late';
    return BenchmarkResult(
        primaryMetric: MetricValue(
            key: 'mean_absolute_error_ms',
            displayName: 'Average absolute error',
            numericValue: mae,
            unit: 'ms',
            lowerIsBetter: true),
        secondaryMetrics: [
          MetricValue(
              key: 'mean_percentage_error',
              displayName: 'Mean absolute percentage error',
              numericValue: mape,
              unit: '%',
              lowerIsBetter: true,
              precision: 1),
          MetricValue(
              key: 'signed_error_ms',
              displayName: 'Average signed error',
              numericValue: bias,
              unit: 'ms'),
          MetricValue(
              key: 'variability_ms',
              displayName: 'Variability',
              numericValue: variability,
              unit: 'ms',
              lowerIsBetter: true)
        ],
        gameScore: score.clamp(0, 100).toDouble(),
        consistencyScore: consistency,
        validity:
            valid.length >= 6 ? AttemptValidity.valid : AttemptValidity.invalid,
        summary:
            'Your estimates were $tendency. This is a game-performance result, not a diagnostic measure.',
        benchmarkVersion: timeSenseDefinition.version);
  }
}
