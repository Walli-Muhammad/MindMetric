import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

/// One progressively longer number to remember.
class NumberMemoryRound {
  const NumberMemoryRound({
    required this.level,
    required this.value,
    required this.revealDuration,
  });

  final int level;
  final String value;
  final Duration revealDuration;
}

/// The submitted answer for one number-memory round.
class NumberMemoryOutcome {
  const NumberMemoryOutcome({
    required this.round,
    required this.answer,
  });

  final NumberMemoryRound round;
  final String answer;
  bool get correct => answer == round.value;
}

/// Generates deterministic numbers without a leading zero.
class NumberMemoryGenerator {
  NumberMemoryGenerator(SeededRandom random) : _random = random;

  final SeededRandom _random;

  NumberMemoryRound generate(int level) {
    if (level < 1) throw ArgumentError.value(level, 'level');
    final value = StringBuffer(1 + _random.nextInt(9));
    for (var index = 1; index < level; index++) {
      value.write(_random.nextInt(10));
    }
    return NumberMemoryRound(
      level: level,
      value: value.toString(),
      revealDuration: Duration(
        milliseconds: (1100 + level * 280).clamp(1400, 6000),
      ),
    );
  }
}

/// Version 1 score based on the longest correctly recalled number.
class NumberMemoryResultCalculator implements ResultCalculator {
  const NumberMemoryResultCalculator();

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
    final correctRounds = value('correct_rounds');
    return BenchmarkResult(
      primaryMetric: MetricValue(
        key: 'highest_level',
        displayName: 'Longest number',
        numericValue: highest,
        unit: 'digits',
      ),
      secondaryMetrics: [
        MetricValue(
          key: 'correct_rounds',
          displayName: 'Rounds completed',
          numericValue: correctRounds,
          unit: 'rounds',
        ),
        MetricValue(
          key: 'total_digits',
          displayName: 'Digits recalled',
          numericValue: value('total_digits'),
          unit: 'digits',
        ),
        MetricValue(
          key: 'session_duration_ms',
          displayName: 'Session duration',
          numericValue: value('session_duration_ms'),
          unit: 'ms',
        ),
      ],
      gameScore: highest * 100 + value('total_digits') * 10,
      consistencyScore: correctRounds == 0 ? 0 : 1,
      validity:
          correctRounds >= 1 ? AttemptValidity.valid : AttemptValidity.invalid,
      summary: highest > 0
          ? 'You correctly recalled a ${highest.round()}-digit number.'
          : 'Complete at least one round to record a valid result.',
      benchmarkVersion: definition.version,
    );
  }
}
