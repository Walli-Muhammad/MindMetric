import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

enum SignalShape { circle, square }

enum SignalColour { green, red }

class SignalTrial {
  const SignalTrial(
      {required this.index,
      required this.shape,
      required this.colour,
      required this.duration});
  final int index;
  final SignalShape shape;
  final SignalColour colour;
  final Duration duration;
  bool get isTarget =>
      shape == SignalShape.circle && colour == SignalColour.green;
  String get accessibleLabel =>
      '${colour.name} ${shape.name}${isTarget ? ', target' : ', ignore'}';
}

class SignalOutcome {
  const SignalOutcome(
      {required this.trial,
      required this.tapped,
      this.responseTime,
      this.invalidReason});
  final SignalTrial trial;
  final bool tapped;
  final Duration? responseTime;
  final String? invalidReason;
  bool get hasValidTiming =>
      responseTime == null ||
      (responseTime! >= const Duration(milliseconds: 80) &&
          responseTime! <= trial.duration);
  bool get isHit => trial.isTarget && tapped && hasValidTiming;
  bool get isFalsePositive => !trial.isTarget && tapped;
  bool get isMiss => trial.isTarget && !isHit;
  bool get isCorrectRejection => !trial.isTarget && !tapped;
}

/// Reproducible target/distractor sequence with a gentle late-session pace increase.
class SignalTrialGenerator {
  SignalTrialGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;
  List<SignalTrial> generate({int count = 36}) => List.generate(count, (index) {
        final roll = _random.nextInt(100);
        final type = roll < 40 ? 0 : 1 + _random.nextInt(3);
        final shape =
            type == 0 || type == 1 ? SignalShape.circle : SignalShape.square;
        final colour =
            type == 0 || type == 2 ? SignalColour.green : SignalColour.red;
        final progress = count <= 1 ? 0.0 : index / (count - 1);
        final duration = Duration(milliseconds: (900 - progress * 200).round());
        return SignalTrial(
            index: index, shape: shape, colour: colour, duration: duration);
      });
}

/// Version 1 game score: 45% hit rate + 25% correct rejections + 15% speed
/// + 15% consistency, minus a 50-point false-positive-rate penalty.
/// This is an engagement score, not a clinical or normative score.
class SignalControlCalculator {
  const SignalControlCalculator();
  static double _median(List<double> values) {
    final sorted = [...values]..sort();
    if (sorted.isEmpty) return 0;
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  static double _consistency(List<double> values) {
    if (values.length < 2) return values.isEmpty ? 0 : 1;
    final mean = values.reduce((a, b) => a + b) / values.length;
    final variance =
        values.map((v) => math.pow(v - mean, 2)).reduce((a, b) => a + b) /
            values.length;
    return (1 - math.sqrt(variance) / mean).clamp(0, 1).toDouble();
  }

  BenchmarkResult calculate(List<SignalOutcome> outcomes) {
    final scored = outcomes.where((o) => o.invalidReason == null).toList();
    final targets = scored.where((o) => o.trial.isTarget).length;
    final nonTargets = scored.length - targets;
    final hits = scored.where((o) => o.isHit).length;
    final falsePositives = scored.where((o) => o.isFalsePositive).length;
    final misses = scored.where((o) => o.isMiss).length;
    final correctRejections = scored.where((o) => o.isCorrectRejection).length;
    final times = scored
        .where((o) => o.isHit)
        .map((o) => o.responseTime!.inMicroseconds / 1000)
        .toList();
    final hitRate = targets == 0 ? 0.0 : hits / targets;
    final rejectionRate =
        nonTargets == 0 ? 0.0 : correctRejections / nonTargets;
    final falsePositiveRate =
        nonTargets == 0 ? 0.0 : falsePositives / nonTargets;
    final median = _median(times);
    final consistency = _consistency(times);
    final speed =
        times.isEmpty ? 0.0 : ((700 - median) / 500).clamp(0, 1).toDouble();
    final score = (100 *
                (.45 * hitRate +
                    .25 * rejectionRate +
                    .15 * speed +
                    .15 * consistency) -
            50 * falsePositiveRate)
        .clamp(0, 100)
        .toDouble();
    final accuracy =
        scored.isEmpty ? 0.0 : (hits + correctRejections) / scored.length;
    return BenchmarkResult(
      primaryMetric: MetricValue(
          key: 'accuracy',
          displayName: 'Accuracy',
          numericValue: accuracy * 100,
          unit: '%',
          precision: 1),
      secondaryMetrics: [
        MetricValue(
            key: 'hits',
            displayName: 'Correct hits',
            numericValue: hits.toDouble(),
            unit: 'count'),
        MetricValue(
            key: 'false_positives',
            displayName: 'False positives',
            numericValue: falsePositives.toDouble(),
            unit: 'count',
            lowerIsBetter: true),
        MetricValue(
            key: 'misses',
            displayName: 'Misses',
            numericValue: misses.toDouble(),
            unit: 'count',
            lowerIsBetter: true),
        MetricValue(
            key: 'correct_rejections',
            displayName: 'Correct rejections',
            numericValue: correctRejections.toDouble(),
            unit: 'count'),
        MetricValue(
            key: 'median_response_ms',
            displayName: 'Median hit response',
            numericValue: median,
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'impulsivity_error_rate',
            displayName: 'Impulsivity error rate',
            numericValue: falsePositiveRate * 100,
            unit: '%',
            lowerIsBetter: true,
            precision: 1),
      ],
      gameScore: score,
      consistencyScore: consistency,
      validity:
          scored.length >= 30 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary:
          'Speed and control both matter: accurate hits help, while false positives carry a strong penalty.',
      benchmarkVersion: signalControlDefinition.version,
    );
  }
}
