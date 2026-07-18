import 'dart:math' as math;

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// One board of briefly revealed target tiles.
class VisualMemoryRound {
  VisualMemoryRound({
    required this.level,
    required this.gridSize,
    required Set<int> targets,
    required this.revealDuration,
  }) : targets = Set.unmodifiable(targets);

  final int level;
  final int gridSize;
  final Set<int> targets;
  final Duration revealDuration;
  int get cellCount => gridSize * gridSize;
}

/// Generates balanced deterministic boards that grow with progression.
class VisualMemoryGenerator {
  VisualMemoryGenerator(SeededRandom random) : _random = random;

  final SeededRandom _random;

  VisualMemoryRound generate(int level) {
    if (level < 1) throw ArgumentError.value(level, 'level');
    final gridSize = math.min(6, 3 + (level - 1) ~/ 3);
    final cells = List<int>.generate(gridSize * gridSize, (index) => index);
    for (var index = cells.length - 1; index > 0; index--) {
      final swap = _random.nextInt(index + 1);
      final value = cells[index];
      cells[index] = cells[swap];
      cells[swap] = value;
    }
    final targetCount = math.min(cells.length - 1, level + 2);
    return VisualMemoryRound(
      level: level,
      gridSize: gridSize,
      targets: cells.take(targetCount).toSet(),
      revealDuration: Duration(
        milliseconds: (1500 + targetCount * 90).clamp(1750, 2800),
      ),
    );
  }
}

/// Version 1 score rewards completed boards and correct tile selections.
class VisualMemoryResultCalculator implements ResultCalculator {
  const VisualMemoryResultCalculator();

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
    final highest = value('highest_level');
    final mistakes = value('mistakes');
    final correctTiles = value('correct_tiles');
    return BenchmarkResult(
      primaryMetric: MetricValue(
        key: 'highest_level',
        displayName: 'Highest level',
        numericValue: highest,
        unit: 'level',
      ),
      secondaryMetrics: [
        MetricValue(
          key: 'correct_tiles',
          displayName: 'Correct tiles',
          numericValue: correctTiles,
          unit: 'tiles',
        ),
        MetricValue(
          key: 'mistakes',
          displayName: 'Mistakes',
          numericValue: mistakes,
          unit: 'tiles',
          lowerIsBetter: true,
        ),
        MetricValue(
          key: 'session_duration_ms',
          displayName: 'Session duration',
          numericValue: value('session_duration_ms'),
          unit: 'ms',
        ),
      ],
      gameScore: math.max(0, highest * 120 + correctTiles * 8 - mistakes * 25),
      consistencyScore: correctTiles == 0
          ? 0
          : (1 - mistakes / (correctTiles + mistakes)).clamp(0, 1),
      validity: highest >= 1 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary: highest > 0
          ? 'You completed level ${highest.round()} with ${mistakes.round()} mistake${mistakes == 1 ? '' : 's'}.'
          : 'Complete at least one board to record a valid result.',
      benchmarkVersion: definition.version,
    );
  }
}
