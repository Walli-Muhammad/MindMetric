import 'dart:math' as math;

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';

enum TrendDirection { improving, stable, declining, insufficient }

class BenchmarkBaseline {
  const BenchmarkBaseline(
      {required this.benchmarkId,
      required this.recentMedian,
      required this.historicalMedian,
      required this.recentVariability,
      required this.personalBest,
      required this.sessionCount,
      required this.trend,
      required this.expectedLow,
      required this.expectedHigh,
      required this.lowerIsBetter,
      required this.confident});
  final String benchmarkId;
  final double recentMedian,
      historicalMedian,
      recentVariability,
      personalBest,
      expectedLow,
      expectedHigh;
  final int sessionCount;
  final TrendDirection trend;
  final bool lowerIsBetter, confident;
}

class BaselineCalculator {
  const BaselineCalculator({this.minimumSessions = 5, this.recentWindow = 7});
  final int minimumSessions, recentWindow;
  static double median(List<double> values) {
    final sorted = [...values]..sort();
    if (sorted.isEmpty) return 0;
    final middle = sorted.length ~/ 2;
    return sorted.length.isOdd
        ? sorted[middle]
        : (sorted[middle - 1] + sorted[middle]) / 2;
  }

  BenchmarkBaseline calculate(
      String benchmarkId, List<BenchmarkSession> sessions) {
    final valid = sessions
        .where((s) =>
            s.benchmarkId == benchmarkId &&
            s.benchmarkVersion ==
                appBenchmarkRegistry.findById(benchmarkId)?.version &&
            s.status == BenchmarkStatus.completed &&
            s.result?.validity == AttemptValidity.valid)
        .toList()
      ..sort((a, b) => (a.completedAt ?? a.startedAt)
          .compareTo(b.completedAt ?? b.startedAt));
    final values =
        valid.map((s) => s.result!.primaryMetric.numericValue).toList();
    final lower =
        valid.firstOrNull?.result?.primaryMetric.lowerIsBetter ?? false;
    final recent = values.length <= recentWindow
        ? values
        : values.sublist(values.length - recentWindow);
    final recentMedian = median(recent), historical = median(values);
    final deviations = recent.map((v) => (v - recentMedian).abs()).toList();
    final mad = median(deviations);
    final spread = mad == 0
        ? math.max(recentMedian.abs() * .05, 1).toDouble()
        : mad * 1.4826;
    TrendDirection trend = TrendDirection.insufficient;
    if (values.length >= minimumSessions) {
      final split = recent.length ~/ 2;
      final earlier = median(recent.take(split).toList());
      final later = median(recent.skip(split).toList());
      final change = earlier == 0 ? 0 : (later - earlier) / earlier.abs();
      if (change.abs() < .03) {
        trend = TrendDirection.stable;
      } else {
        final better = lower ? change < 0 : change > 0;
        trend = better ? TrendDirection.improving : TrendDirection.declining;
      }
    }
    final best = values.isEmpty
        ? 0.0
        : (lower ? values.reduce(math.min) : values.reduce(math.max));
    return BenchmarkBaseline(
        benchmarkId: benchmarkId,
        recentMedian: recentMedian,
        historicalMedian: historical,
        recentVariability: spread,
        personalBest: best,
        sessionCount: values.length,
        trend: trend,
        expectedLow: recentMedian - spread * 2,
        expectedHigh: recentMedian + spread * 2,
        lowerIsBetter: lower,
        confident: values.length >= minimumSessions);
  }
}

enum PerformanceDimension { speed, focus, control, memory, timing, consistency }

class DimensionContribution {
  const DimensionContribution(
      {required this.benchmarkId,
      required this.weight,
      required this.personalIndex,
      required this.explanation});
  final String benchmarkId, explanation;
  final double weight, personalIndex;
}

class DimensionScore {
  const DimensionScore(
      {required this.dimension,
      required this.value,
      required this.contributions,
      required this.confident});
  final PerformanceDimension dimension;
  final double value;
  final List<DimensionContribution> contributions;
  final bool confident;
}

class VersionedPerformanceConfiguration {
  const VersionedPerformanceConfiguration({this.version = 2});
  final int version;
  Map<String, Map<PerformanceDimension, double>> get weights => const {
        BenchmarkIds.reactionTime: {
          PerformanceDimension.speed: .8,
          PerformanceDimension.consistency: .2
        },
        BenchmarkIds.sequenceMemory: {
          PerformanceDimension.memory: .85,
          PerformanceDimension.consistency: .15
        },
        BenchmarkIds.numberMemory: {
          PerformanceDimension.memory: .9,
          PerformanceDimension.consistency: .1
        },
        BenchmarkIds.visualMemory: {
          PerformanceDimension.memory: .75,
          PerformanceDimension.focus: .15,
          PerformanceDimension.consistency: .1
        },
        BenchmarkIds.verbalMemory: {
          PerformanceDimension.memory: .8,
          PerformanceDimension.consistency: .2
        },
        BenchmarkIds.chimpTest: {
          PerformanceDimension.focus: .55,
          PerformanceDimension.memory: .35,
          PerformanceDimension.consistency: .1
        },
        BenchmarkIds.timeSense: {
          PerformanceDimension.timing: .8,
          PerformanceDimension.consistency: .2
        },
      };
}

class PerformanceFingerprint {
  const PerformanceFingerprint(
      {required this.version,
      required this.dimensions,
      required this.confidentDimensionCount});
  final int version, confidentDimensionCount;
  final Map<PerformanceDimension, DimensionScore> dimensions;
  bool get hasEnoughData => confidentDimensionCount >= 3;
}

class PerformanceDimensionCalculator {
  const PerformanceDimensionCalculator(
      {this.configuration = const VersionedPerformanceConfiguration()});
  final VersionedPerformanceConfiguration configuration;
  PerformanceFingerprint calculate(Map<String, BenchmarkBaseline> baselines) {
    final output = <PerformanceDimension, DimensionScore>{};
    for (final dimension in PerformanceDimension.values) {
      final contributions = <DimensionContribution>[];
      for (final entry in configuration.weights.entries) {
        final weight = entry.value[dimension];
        final baseline = baselines[entry.key];
        if (weight == null || baseline == null || !baseline.confident) continue;
        final spread = math.max(baseline.recentVariability,
            baseline.historicalMedian.abs() * .05 + 1);
        final rawChange =
            (baseline.recentMedian - baseline.historicalMedian) / spread;
        final directional = baseline.lowerIsBetter ? -rawChange : rawChange;
        final relative = (50 + directional * 15).clamp(0, 100).toDouble();
        final consistency = (100 *
                (1 -
                    baseline.recentVariability /
                        (baseline.recentMedian.abs() +
                            baseline.recentVariability +
                            1)))
            .clamp(0, 100)
            .toDouble();
        final index = dimension == PerformanceDimension.consistency
            ? consistency
            : (.7 * relative + .3 * consistency).clamp(0, 100).toDouble();
        final name =
            appBenchmarkRegistry.findById(entry.key)?.name ?? entry.key;
        contributions.add(DimensionContribution(
            benchmarkId: entry.key,
            weight: weight,
            personalIndex: index,
            explanation:
                '$name contributes ${(weight * 100).round()}% using recent median and variability.'));
      }
      final totalWeight =
          contributions.fold<double>(0, (sum, item) => sum + item.weight);
      final value = totalWeight == 0
          ? 0.0
          : contributions.fold<double>(
                  0, (sum, item) => sum + item.personalIndex * item.weight) /
              totalWeight;
      output[dimension] = DimensionScore(
          dimension: dimension,
          value: value,
          contributions: List.unmodifiable(contributions),
          confident: contributions.isNotEmpty);
    }
    return PerformanceFingerprint(
        version: configuration.version,
        dimensions: output,
        confidentDimensionCount:
            output.values.where((d) => d.confident).length);
  }
}

class PerformanceTypeResult {
  const PerformanceTypeResult(
      {required this.name,
      required this.explanation,
      required this.evidenceMargin});
  final String name, explanation;
  final double evidenceMargin;
}

class PerformanceTypeClassifier {
  const PerformanceTypeClassifier();
  PerformanceTypeResult classify(PerformanceFingerprint fingerprint,
      {PerformanceTypeResult? previous}) {
    if (!fingerprint.hasEnoughData) {
      return const PerformanceTypeResult(
          name: 'Building your baseline',
          explanation:
              'Complete at least five valid sessions in more benchmark areas to classify your relative strengths.',
          evidenceMargin: 0);
    }
    double value(PerformanceDimension d) =>
        fingerprint.dimensions[d]?.value ?? 0;
    final speed = value(PerformanceDimension.speed),
        control = value(PerformanceDimension.control),
        memory = value(PerformanceDimension.memory),
        timing = value(PerformanceDimension.timing),
        consistency = value(PerformanceDimension.consistency),
        focus = value(PerformanceDimension.focus);
    late PerformanceTypeResult candidate;
    if (speed >= 70 && consistency < 50) {
      candidate = PerformanceTypeResult(
          name: 'Quick but Volatile',
          explanation:
              'Speed is a relative strength while recent results vary more than your other dimensions.',
          evidenceMargin: math.min(speed - 70, 50 - consistency).abs());
    } else if (speed >= 68 && control >= 68) {
      candidate = PerformanceTypeResult(
          name: 'Fast and Controlled',
          explanation:
              'Your personal Speed and Control indices are both among your stronger dimensions.',
          evidenceMargin: math.min(speed - 68, control - 68));
    } else if (memory >= math.max(speed, math.max(focus, timing)) + 10) {
      candidate = PerformanceTypeResult(
          name: 'Memory Specialist',
          explanation:
              'Memory stands at least 10 points above your other principal dimensions.',
          evidenceMargin: memory - math.max(speed, math.max(focus, timing)));
    } else if (timing >= math.max(speed, math.max(focus, memory)) + 10) {
      candidate = PerformanceTypeResult(
          name: 'Timing Specialist',
          explanation:
              'Timing stands at least 10 points above your other principal dimensions.',
          evidenceMargin: timing - math.max(speed, math.max(focus, memory)));
    } else if (consistency >= 75) {
      candidate = PerformanceTypeResult(
          name: 'Calm and Consistent',
          explanation:
              'Consistency is your clearest relative strength across recent valid sessions.',
          evidenceMargin: consistency - 75);
    } else if (focus >= 70) {
      candidate = PerformanceTypeResult(
          name: 'Focused Performer',
          explanation:
              'Focus is a stable relative strength in your personal history.',
          evidenceMargin: focus - 70);
    } else {
      candidate = const PerformanceTypeResult(
          name: 'Balanced Performer',
          explanation:
              'Your available dimensions are relatively even, without one dominating the fingerprint.',
          evidenceMargin: 10);
    }
    if (previous != null &&
        previous.name != 'Building your baseline' &&
        previous.name != candidate.name &&
        candidate.evidenceMargin < 8) {
      return PerformanceTypeResult(
          name: previous.name,
          explanation:
              '${previous.explanation} More evidence is required before changing this classification.',
          evidenceMargin: candidate.evidenceMargin);
    }
    return candidate;
  }
}
