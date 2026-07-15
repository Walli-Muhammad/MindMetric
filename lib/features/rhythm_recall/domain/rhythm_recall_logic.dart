import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

class RhythmPattern {
  const RhythmPattern({required this.index, required this.intervals});
  final int index;
  final List<Duration> intervals;
  int get beatCount => intervals.length + 1;
}

class RhythmMatch {
  const RhythmMatch(
      {required this.intervalError,
      required this.missingBeats,
      required this.extraBeats,
      required this.tempoRatio,
      required this.accuracy});
  final double intervalError, tempoRatio, accuracy;
  final int missingBeats, extraBeats;
}

class RhythmPatternOutcome {
  const RhythmPatternOutcome(
      {required this.pattern,
      required this.tapTimestamps,
      required this.match,
      this.invalidReason});
  final RhythmPattern pattern;
  final List<Duration> tapTimestamps;
  final RhythmMatch match;
  final String? invalidReason;
}

class RhythmGenerator {
  RhythmGenerator(SeededRandom random) : _random = random;
  final SeededRandom _random;
  List<RhythmPattern> generate({int count = 5}) =>
      List.generate(count, (index) {
        final beats = 3 + index.clamp(0, 3);
        return RhythmPattern(
            index: index,
            intervals: List.generate(beats - 1,
                (_) => Duration(milliseconds: 300 + _random.nextInt(601))));
      });
}

/// Compares inter-beat intervals after removing a single global tempo ratio.
/// Missing and extra taps are penalized separately, so uniform tempo changes are
/// tolerated while incorrect relative spacing still reduces accuracy.
class RhythmMatcher {
  const RhythmMatcher();
  RhythmMatch compare(List<Duration> expectedIntervals, List<Duration> taps) {
    final expectedBeats = expectedIntervals.length + 1;
    final missing = math.max(0, expectedBeats - taps.length);
    final extra = math.max(0, taps.length - expectedBeats);
    final reproduced = <double>[
      for (var i = 1; i < taps.length; i++)
        (taps[i] - taps[i - 1]).inMicroseconds / 1000
    ];
    final expected =
        expectedIntervals.map((d) => d.inMicroseconds / 1000).toList();
    final paired = math.min(expected.length, reproduced.length);
    if (paired == 0) {
      return RhythmMatch(
          intervalError: 1,
          missingBeats: missing,
          extraBeats: extra,
          tempoRatio: 1,
          accuracy: 0);
    }
    final expectedSpan = expected.take(paired).reduce((a, b) => a + b);
    final reproducedSpan = reproduced.take(paired).reduce((a, b) => a + b);
    final ratio = expectedSpan == 0 ? 1.0 : reproducedSpan / expectedSpan;
    final errors = [
      for (var i = 0; i < paired; i++)
        ((reproduced[i] / ratio - expected[i]).abs() / expected[i])
    ];
    final intervalError = errors.reduce((a, b) => a + b) / errors.length;
    final beatPenalty = .2 * (missing + extra) / expectedBeats;
    return RhythmMatch(
        intervalError: intervalError,
        missingBeats: missing,
        extraBeats: extra,
        tempoRatio: ratio,
        accuracy: (1 - intervalError - beatPenalty).clamp(0, 1).toDouble());
  }
}

class RhythmRecallCalculator {
  const RhythmRecallCalculator();
  BenchmarkResult calculate(List<RhythmPatternOutcome> outcomes) {
    final valid = outcomes.where((o) => o.invalidReason == null).toList();
    double mean(Iterable<double> values) {
      final list = values.toList();
      return list.isEmpty ? 0 : list.reduce((a, b) => a + b) / list.length;
    }

    final accuracy = mean(valid.map((o) => o.match.accuracy));
    final intervalError = mean(valid.map((o) => o.match.intervalError));
    final tempo = mean(valid.map((o) => o.match.tempoRatio));
    final missed = valid.fold<int>(0, (sum, o) => sum + o.match.missingBeats);
    final extra = valid.fold<int>(0, (sum, o) => sum + o.match.extraBeats);
    final completed = valid.where((o) => o.match.accuracy >= .6).length;
    return BenchmarkResult(
        primaryMetric: MetricValue(
            key: 'rhythm_accuracy',
            displayName: 'Rhythm accuracy',
            numericValue: accuracy * 100,
            unit: '%',
            precision: 1),
        secondaryMetrics: [
          MetricValue(
              key: 'patterns_completed',
              displayName: 'Patterns completed',
              numericValue: completed.toDouble(),
              unit: 'count'),
          MetricValue(
              key: 'interval_error',
              displayName: 'Interval error',
              numericValue: intervalError * 100,
              unit: '%',
              lowerIsBetter: true,
              precision: 1),
          MetricValue(
              key: 'missing_beats',
              displayName: 'Missed beats',
              numericValue: missed.toDouble(),
              unit: 'count',
              lowerIsBetter: true),
          MetricValue(
              key: 'extra_beats',
              displayName: 'Extra beats',
              numericValue: extra.toDouble(),
              unit: 'count',
              lowerIsBetter: true),
          MetricValue(
              key: 'tempo_ratio',
              displayName: 'Tempo ratio',
              numericValue: tempo,
              unit: '×',
              precision: 2)
        ],
        gameScore: (accuracy * 100).clamp(0, 100),
        consistencyScore: (1 - intervalError).clamp(0, 1).toDouble(),
        validity:
            valid.length >= 4 ? AttemptValidity.valid : AttemptValidity.invalid,
        summary:
            'Relative rhythm is compared after allowing one overall tempo shift; missing and extra taps are penalized separately.',
        benchmarkVersion: rhythmRecallDefinition.version);
  }
}
