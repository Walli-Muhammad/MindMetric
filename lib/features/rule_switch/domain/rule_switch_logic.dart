import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

enum SwitchRule { shape, colour }

enum SwitchShape { circle, square }

enum SwitchColour { blue, orange }

enum ResponseSide { left, right }

class RuleSwitchTrial {
  const RuleSwitchTrial(
      {required this.index,
      required this.rule,
      required this.shape,
      required this.colour,
      required this.correctSide,
      required this.isSwitch,
      this.duration = const Duration(milliseconds: 1200)});
  final int index;
  final SwitchRule rule;
  final SwitchShape shape;
  final SwitchColour colour;
  final ResponseSide correctSide;
  final bool isSwitch;
  final Duration duration;
  ResponseSide get mappedSide => rule == SwitchRule.shape
      ? (shape == SwitchShape.circle ? ResponseSide.left : ResponseSide.right)
      : (colour == SwitchColour.blue ? ResponseSide.left : ResponseSide.right);
  bool get isValid => mappedSide == correctSide;
}

class RuleSwitchOutcome {
  const RuleSwitchOutcome(
      {required this.trial,
      required this.response,
      required this.responseTime,
      this.invalidReason});
  final RuleSwitchTrial trial;
  final ResponseSide? response;
  final Duration responseTime;
  final String? invalidReason;
  bool get correct => invalidReason == null && response == trial.correctSide;
}

class RuleSwitchGenerator {
  RuleSwitchGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;

  List<RuleSwitchTrial> generate({int count = 48}) {
    if (count < 4 || count.isOdd) {
      throw ArgumentError.value(
          count, 'count', 'must be an even number of at least four');
    }
    final rules = <SwitchRule>[
      for (var i = 0; i < count ~/ 2; i++) ...SwitchRule.values
    ];
    final sides = <ResponseSide>[
      for (var i = 0; i < count ~/ 2; i++) ...ResponseSide.values
    ];
    _shuffle(rules);
    _shuffle(sides);
    _breakLongRuns(rules);
    return List.generate(count, (index) {
      final rule = rules[index];
      final side = sides[index];
      final shape = rule == SwitchRule.shape
          ? (side == ResponseSide.left
              ? SwitchShape.circle
              : SwitchShape.square)
          : SwitchShape.values[_random.nextInt(2)];
      final colour = rule == SwitchRule.colour
          ? (side == ResponseSide.left
              ? SwitchColour.blue
              : SwitchColour.orange)
          : SwitchColour.values[_random.nextInt(2)];
      return RuleSwitchTrial(
          index: index,
          rule: rule,
          shape: shape,
          colour: colour,
          correctSide: side,
          isSwitch: index > 0 && rules[index - 1] != rule);
    });
  }

  void _shuffle<T>(List<T> values) {
    for (var i = values.length - 1; i > 0; i--) {
      final j = _random.nextInt(i + 1);
      final value = values[i];
      values[i] = values[j];
      values[j] = value;
    }
  }

  void _breakLongRuns(List<SwitchRule> rules) {
    for (var i = 3; i < rules.length; i++) {
      if (rules[i] == rules[i - 1] &&
          rules[i] == rules[i - 2] &&
          rules[i] == rules[i - 3]) {
        final swap = rules.indexWhere((rule) => rule != rules[i], i + 1);
        if (swap >= 0) {
          final value = rules[i];
          rules[i] = rules[swap];
          rules[swap] = value;
        }
      }
    }
  }
}

class RuleSwitchCalculator {
  const RuleSwitchCalculator();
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

  BenchmarkResult calculate(List<RuleSwitchOutcome> outcomes) {
    final valid = outcomes
        .where((o) =>
            o.invalidReason == null &&
            o.trial.isValid &&
            o.responseTime >= const Duration(milliseconds: 100) &&
            o.responseTime <= o.trial.duration)
        .toList();
    final switches = valid.where((o) => o.trial.isSwitch).toList();
    final repeats = valid.where((o) => !o.trial.isSwitch).toList();
    double accuracy(List<RuleSwitchOutcome> values) => values.isEmpty
        ? 0
        : values.where((o) => o.correct).length / values.length;
    List<double> correctTimes(List<RuleSwitchOutcome> values) => values
        .where((o) => o.correct)
        .map((o) => o.responseTime.inMicroseconds / 1000)
        .toList();
    final switchTimes = correctTimes(switches);
    final repeatTimes = correctTimes(repeats);
    final allTimes = correctTimes(valid);
    final switchMedian = _median(switchTimes);
    final repeatMedian = _median(repeatTimes);
    final switchCost = switchTimes.isEmpty || repeatTimes.isEmpty
        ? 0.0
        : switchMedian - repeatMedian;
    final overallAccuracy = accuracy(valid);
    final switchAccuracy = accuracy(switches);
    final repeatAccuracy = accuracy(repeats);
    final consistency = _consistency(allTimes);
    final medianAll = _median(allTimes);
    final speed = allTimes.isEmpty
        ? 0.0
        : ((1200 - medianAll) / 900).clamp(0, 1).toDouble();
    final score = (100 *
            (.65 * overallAccuracy +
                .15 * switchAccuracy +
                .10 * speed +
                .10 * consistency))
        .clamp(0, 100)
        .toDouble();
    final errorsAfterSwitch = switches.where((o) => !o.correct).length;
    return BenchmarkResult(
      primaryMetric: MetricValue(
          key: 'overall_accuracy',
          displayName: 'Overall accuracy',
          numericValue: overallAccuracy * 100,
          unit: '%',
          precision: 1),
      secondaryMetrics: [
        MetricValue(
            key: 'non_switch_accuracy',
            displayName: 'Non-switch accuracy',
            numericValue: repeatAccuracy * 100,
            unit: '%',
            precision: 1),
        MetricValue(
            key: 'switch_accuracy',
            displayName: 'Switch accuracy',
            numericValue: switchAccuracy * 100,
            unit: '%',
            precision: 1),
        MetricValue(
            key: 'median_non_switch_ms',
            displayName: 'Median non-switch response',
            numericValue: repeatMedian,
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'median_switch_ms',
            displayName: 'Median switch response',
            numericValue: switchMedian,
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'switch_cost_ms',
            displayName: 'Switch cost',
            numericValue: switchCost,
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'errors_after_switch',
            displayName: 'Errors after rule changes',
            numericValue: errorsAfterSwitch.toDouble(),
            unit: 'count',
            lowerIsBetter: true),
      ],
      gameScore: score,
      consistencyScore: consistency,
      validity:
          valid.length >= 40 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary:
          'Switch cost is median switch response time minus median non-switch response time for correct, valid trials.',
      benchmarkVersion: ruleSwitchDefinition.version,
    );
  }
}
