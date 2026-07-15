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
      this.aggregateSummary,
      this.context});
  final String circuitId, utcDateKey;
  final List<String> benchmarkIds;
  final String status;
  final double completionPercentage;
  final String? aggregateSummary;
  final SelfReportContext? context;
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
