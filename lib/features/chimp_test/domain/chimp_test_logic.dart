import 'dart:collection';
import 'dart:math' as math;

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// One numbered board with stable positions in a 5 by 7 grid.
class ChimpBoard {
  ChimpBoard({
    required this.level,
    required Map<int, int> numberByPosition,
  }) : numberByPosition = UnmodifiableMapView(numberByPosition);

  static const columns = 5;
  static const rows = 7;
  static const cellCount = columns * rows;

  final int level;
  final Map<int, int> numberByPosition;
  int get numberCount => numberByPosition.length;
}

/// Generates deterministic unique tile positions for progressively larger spans.
class ChimpBoardGenerator {
  ChimpBoardGenerator(SeededRandom random) : _random = random;

  final SeededRandom _random;

  ChimpBoard generate(int level) {
    if (level < 1) throw ArgumentError.value(level, 'level');
    final positions =
        List<int>.generate(ChimpBoard.cellCount, (index) => index);
    for (var index = positions.length - 1; index > 0; index--) {
      final swap = _random.nextInt(index + 1);
      final value = positions[index];
      positions[index] = positions[swap];
      positions[swap] = value;
    }
    final count = math.min(18, level + 3);
    return ChimpBoard(
      level: level,
      numberByPosition: {
        for (var number = 1; number <= count; number++)
          positions[number - 1]: number,
      },
    );
  }
}

/// Version 1 result based on the largest correctly cleared number span.
class ChimpTestResultCalculator implements ResultCalculator {
  const ChimpTestResultCalculator();

  @override
  BenchmarkResult calculate(
    BenchmarkDefinition definition,
    List<BenchmarkAttempt> attempts,
  ) {
    final metrics = attempts.expand((attempt) => attempt.rawMetrics).toList();
    double value(String key) =>
        metrics
            .where((metric) => metric.key == key)
            .map((metric) => metric.numericValue)
            .firstOrNull ??
        0;
    final span = value('highest_span');
    final mistakes = value('mistakes');
    final correctTaps = value('correct_taps');
    return BenchmarkResult(
      primaryMetric: MetricValue(
        key: 'highest_span',
        displayName: 'Highest span',
        numericValue: span,
        unit: 'numbers',
      ),
      secondaryMetrics: [
        MetricValue(
          key: 'boards_completed',
          displayName: 'Boards completed',
          numericValue: value('boards_completed'),
          unit: 'boards',
        ),
        MetricValue(
          key: 'correct_taps',
          displayName: 'Correct taps',
          numericValue: correctTaps,
          unit: 'taps',
        ),
        MetricValue(
          key: 'mistakes',
          displayName: 'Mistakes',
          numericValue: mistakes,
          unit: 'taps',
          lowerIsBetter: true,
        ),
      ],
      gameScore: math.max(0, span * 100 + correctTaps * 5 - mistakes * 30),
      consistencyScore: correctTaps == 0
          ? 0
          : (1 - mistakes / (correctTaps + mistakes)).clamp(0, 1),
      validity: span >= 4 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary: span >= 4
          ? 'You correctly cleared a board containing ${span.round()} numbers.'
          : 'Complete the first board to record a valid result.',
      benchmarkVersion: definition.version,
    );
  }
}
