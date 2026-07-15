import 'package:flutter/foundation.dart';

/// A local daily circuit and its selected benchmark definitions.
@immutable
class DailyCircuit {
  const DailyCircuit(
      {required this.circuitId,
      required this.utcDateKey,
      required this.benchmarkIds,
      required this.status,
      required this.completionPercentage,
      this.generatorVersion = 1,
      this.completedBenchmarkIds = const [],
      this.activitySessionIds = const {},
      this.aggregateSummary,
      this.context});
  final String circuitId, utcDateKey;
  final List<String> benchmarkIds;
  final String status;
  final double completionPercentage;
  final int generatorVersion;
  final List<String> completedBenchmarkIds;
  final Map<String, String> activitySessionIds;
  final String? aggregateSummary;
  final SelfReportContext? context;

  DailyCircuit copyWith(
          {String? status,
          double? completionPercentage,
          String? aggregateSummary,
          SelfReportContext? context,
          List<String>? completedBenchmarkIds,
          Map<String, String>? activitySessionIds}) =>
      DailyCircuit(
          circuitId: circuitId,
          utcDateKey: utcDateKey,
          benchmarkIds: benchmarkIds,
          status: status ?? this.status,
          completionPercentage:
              completionPercentage ?? this.completionPercentage,
          generatorVersion: generatorVersion,
          completedBenchmarkIds:
              completedBenchmarkIds ?? this.completedBenchmarkIds,
          activitySessionIds: activitySessionIds ?? this.activitySessionIds,
          aggregateSummary: aggregateSummary ?? this.aggregateSummary,
          context: context ?? this.context);
}

/// Optional non-diagnostic context recorded alongside a daily circuit.
@immutable
class SelfReportContext {
  const SelfReportContext(
      {this.sleepDurationHours,
      this.caffeineCategory,
      this.moodCategory,
      this.exercise = false,
      this.note});
  final double? sleepDurationHours;
  final String? caffeineCategory, moodCategory, note;
  final bool exercise;
}
