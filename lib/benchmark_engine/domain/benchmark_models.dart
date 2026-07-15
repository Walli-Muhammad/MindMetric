import 'package:flutter/foundation.dart';

/// The lifecycle phases shared by every benchmark activity.
enum BenchmarkStatus {
  instructions,
  ready,
  countdown,
  active,
  paused,
  completed,
  cancelled,
  error,
}

/// Whether an attempt is eligible for scoring and records.
enum AttemptValidity { valid, invalid }

/// A metric captured by a benchmark result.
@immutable
class MetricValue {
  const MetricValue({
    required this.key,
    required this.displayName,
    required this.numericValue,
    required this.unit,
    this.lowerIsBetter = false,
    this.precision = 0,
  });
  final String key, displayName, unit;
  final double numericValue;
  final bool lowerIsBetter;
  final int precision;
  Map<String, Object?> toJson() => {
        'key': key,
        'displayName': displayName,
        'numericValue': numericValue,
        'unit': unit,
        'lowerIsBetter': lowerIsBetter,
        'precision': precision,
      };
  factory MetricValue.fromJson(Map<String, Object?> json) => MetricValue(
        key: json['key']! as String,
        displayName: json['displayName']! as String,
        numericValue: (json['numericValue']! as num).toDouble(),
        unit: json['unit']! as String,
        lowerIsBetter: json['lowerIsBetter'] as bool? ?? false,
        precision: json['precision'] as int? ?? 0,
      );
}

/// A timestamped raw signal from an activity, measured from a monotonic clock.
@immutable
class RawBenchmarkEvent {
  const RawBenchmarkEvent({
    required this.type,
    required this.monotonicTimestamp,
    this.payload = const {},
  });
  final String type;
  final Duration monotonicTimestamp;
  final Map<String, Object?> payload;
  Map<String, Object?> toJson() => {
        'type': type,
        'monotonicMicros': monotonicTimestamp.inMicroseconds,
        'payload': payload,
      };
  factory RawBenchmarkEvent.fromJson(Map<String, Object?> json) =>
      RawBenchmarkEvent(
        type: json['type']! as String,
        monotonicTimestamp: Duration(
          microseconds: json['monotonicMicros']! as int,
        ),
        payload: Map<String, Object?>.from(json['payload'] as Map),
      );
}

/// One raw measurement attempt within a session.
@immutable
class BenchmarkAttempt {
  const BenchmarkAttempt({
    this.attemptId,
    required this.attemptNumber,
    required this.startedAt,
    this.completedAt,
    this.rawEvents = const [],
    this.rawMetrics = const [],
    this.validity = AttemptValidity.valid,
    this.invalidReason,
  });
  final String? attemptId;
  final int attemptNumber;
  final DateTime startedAt;
  final DateTime? completedAt;
  final List<RawBenchmarkEvent> rawEvents;
  final List<MetricValue> rawMetrics;
  final AttemptValidity validity;
  final String? invalidReason;
  Map<String, Object?> toJson() => {
        'attemptId': attemptId,
        'attemptNumber': attemptNumber,
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'rawEvents': rawEvents.map((e) => e.toJson()).toList(),
        'rawMetrics': rawMetrics.map((e) => e.toJson()).toList(),
        'validity': validity.name,
        'invalidReason': invalidReason,
      };
  factory BenchmarkAttempt.fromJson(
    Map<String, Object?> json,
  ) =>
      BenchmarkAttempt(
        attemptId: json['attemptId'] as String?,
        attemptNumber: json['attemptNumber']! as int,
        startedAt: DateTime.parse(json['startedAt']! as String),
        completedAt: json['completedAt'] == null
            ? null
            : DateTime.parse(json['completedAt']! as String),
        rawEvents: (json['rawEvents'] as List)
            .map(
              (e) => RawBenchmarkEvent.fromJson(
                  Map<String, Object?>.from(e as Map)),
            )
            .toList(),
        rawMetrics: (json['rawMetrics'] as List)
            .map((e) =>
                MetricValue.fromJson(Map<String, Object?>.from(e as Map)))
            .toList(),
        validity: AttemptValidity.values.byName(json['validity']! as String),
        invalidReason: json['invalidReason'] as String?,
      );
}

/// The versioned, user-visible output of a benchmark.
@immutable
class BenchmarkResult {
  const BenchmarkResult({
    required this.primaryMetric,
    this.secondaryMetrics = const [],
    required this.gameScore,
    required this.consistencyScore,
    required this.validity,
    required this.summary,
    required this.benchmarkVersion,
  });
  final MetricValue primaryMetric;
  final List<MetricValue> secondaryMetrics;
  final double gameScore, consistencyScore;
  final AttemptValidity validity;
  final String summary;
  final int benchmarkVersion;
  Map<String, Object?> toJson() => {
        'primaryMetric': primaryMetric.toJson(),
        'secondaryMetrics': secondaryMetrics.map((m) => m.toJson()).toList(),
        'gameScore': gameScore,
        'consistencyScore': consistencyScore,
        'validity': validity.name,
        'summary': summary,
        'benchmarkVersion': benchmarkVersion,
      };
  factory BenchmarkResult.fromJson(Map<String, Object?> json) =>
      BenchmarkResult(
        primaryMetric: MetricValue.fromJson(
          Map<String, Object?>.from(json['primaryMetric']! as Map),
        ),
        secondaryMetrics: (json['secondaryMetrics'] as List)
            .map(
              (e) => MetricValue.fromJson(Map<String, Object?>.from(e as Map)),
            )
            .toList(),
        gameScore: (json['gameScore']! as num).toDouble(),
        consistencyScore: (json['consistencyScore']! as num).toDouble(),
        validity: AttemptValidity.values.byName(json['validity']! as String),
        summary: json['summary']! as String,
        benchmarkVersion: json['benchmarkVersion']! as int,
      );
}

/// Metadata describing an activity without containing its gameplay implementation.
@immutable
class BenchmarkDefinition {
  const BenchmarkDefinition({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.instructions,
    required this.estimatedDuration,
    required this.supportedMetrics,
    required this.minimumRecommendedAttempts,
    required this.version,
  });
  final String id, name, description, category, instructions;
  final Duration estimatedDuration;
  final List<String> supportedMetrics;
  final int minimumRecommendedAttempts, version;
}

/// Configuration supplied by an activity to the shared runner.
@immutable
class ActivityConfiguration {
  const ActivityConfiguration({
    required this.countdownDuration,
    this.maxAttempts = 1,
    this.allowPause = true,
  });
  final Duration countdownDuration;
  final int maxAttempts;
  final bool allowPause;
}

/// A complete local session and its raw evidence.
@immutable
class BenchmarkSession {
  const BenchmarkSession({
    required this.sessionId,
    required this.benchmarkId,
    required this.benchmarkVersion,
    required this.startedAt,
    this.completedAt,
    required this.status,
    required this.seed,
    this.attempts = const [],
    this.result,
  });
  final String sessionId, benchmarkId;
  final int benchmarkVersion, seed;
  final DateTime startedAt;
  final DateTime? completedAt;
  final BenchmarkStatus status;
  final List<BenchmarkAttempt> attempts;
  final BenchmarkResult? result;
  BenchmarkSession copyWith({
    DateTime? completedAt,
    BenchmarkStatus? status,
    List<BenchmarkAttempt>? attempts,
    BenchmarkResult? result,
  }) =>
      BenchmarkSession(
        sessionId: sessionId,
        benchmarkId: benchmarkId,
        benchmarkVersion: benchmarkVersion,
        startedAt: startedAt,
        completedAt: completedAt ?? this.completedAt,
        status: status ?? this.status,
        seed: seed,
        attempts: attempts ?? this.attempts,
        result: result ?? this.result,
      );
}
