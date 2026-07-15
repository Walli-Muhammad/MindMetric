import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// Pure deterministic generator for a 3×3 tile sequence.
class SequenceGenerator {
  SequenceGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;

  List<int> initial({int length = 2}) {
    final sequence = <int>[];
    while (sequence.length < length) {
      sequence.add(_next(sequence));
    }
    return sequence;
  }

  List<int> extend(List<int> current) => [...current, _next(current)];

  int _next(List<int> current) {
    var tile = _random.nextInt(9);
    if (current.length >= 2 &&
        current[current.length - 1] == tile &&
        current[current.length - 2] == tile) {
      tile = (tile + 1 + _random.nextInt(8)) % 9;
    }
    return tile;
  }
}

class SequenceMemoryResultCalculator implements ResultCalculator {
  const SequenceMemoryResultCalculator();
  @override
  BenchmarkResult calculate(
      BenchmarkDefinition definition, List<BenchmarkAttempt> attempts) {
    final metrics = attempts.expand((a) => a.rawMetrics).toList();
    double value(String key) =>
        metrics
            .where((m) => m.key == key)
            .map((m) => m.numericValue)
            .firstOrNull ??
        0;
    final highest = value('highest_level');
    return BenchmarkResult(
      primaryMetric: MetricValue(
          key: 'highest_level',
          displayName: 'Highest level',
          numericValue: highest,
          unit: 'level'),
      secondaryMetrics: [
        MetricValue(
            key: 'correct_inputs',
            displayName: 'Correct inputs',
            numericValue: value('correct_inputs'),
            unit: 'count'),
        MetricValue(
            key: 'first_error_position',
            displayName: 'First error',
            numericValue: value('first_error_position'),
            unit: 'position'),
        MetricValue(
            key: 'playback_speed_ms',
            displayName: 'Playback speed',
            numericValue: value('playback_speed_ms'),
            unit: 'ms',
            lowerIsBetter: true),
        MetricValue(
            key: 'session_duration_ms',
            displayName: 'Session duration',
            numericValue: value('session_duration_ms'),
            unit: 'ms'),
      ],
      gameScore: highest * 100 + value('correct_inputs') * 5,
      consistencyScore: 1,
      validity: highest >= 1 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary:
          'Completed level ${highest.round()} with ${value('correct_inputs').round()} correct inputs.',
      benchmarkVersion: sequenceMemoryDefinition.version,
    );
  }
}
