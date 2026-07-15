import 'dart:math';
import 'dart:collection';

import 'package:uuid/uuid.dart';

import '../domain/benchmark_models.dart';

/// Provides elapsed time for gameplay; implementations must be monotonic.
abstract interface class BenchmarkClock {
  Duration get elapsed;
}

/// Stopwatch-backed production clock.
class ProductionBenchmarkClock implements BenchmarkClock {
  ProductionBenchmarkClock() {
    _stopwatch.start();
  }
  final Stopwatch _stopwatch = Stopwatch();
  @override
  Duration get elapsed => _stopwatch.elapsed;
}

/// Small random interface so activities can be deterministic in tests.
abstract interface class SeededRandom {
  int nextInt(int max);
  double nextDouble();
}

class RandomSeeded implements SeededRandom {
  RandomSeeded(int seed) : _random = Random(seed);
  final Random _random;
  @override
  int nextInt(int max) => _random.nextInt(max);
  @override
  double nextDouble() => _random.nextDouble();
}

/// Generates unique local session identifiers.
abstract interface class BenchmarkSessionIdGenerator {
  String generate();
}

class UuidBenchmarkSessionIdGenerator implements BenchmarkSessionIdGenerator {
  const UuidBenchmarkSessionIdGenerator();
  @override
  String generate() => const Uuid().v4();
}

/// Calculates a versioned result from valid raw attempts.
abstract interface class ResultCalculator {
  BenchmarkResult calculate(
    BenchmarkDefinition definition,
    List<BenchmarkAttempt> attempts,
  );
}

/// Local persistence boundary for completed or cancelled sessions.
abstract interface class BenchmarkRepository {
  Future<void> save(BenchmarkSession session);
  Future<BenchmarkSession?> find(String sessionId);
}

/// In-memory repository useful for the local MVP and tests.
class MemoryBenchmarkRepository implements BenchmarkRepository {
  final Map<String, BenchmarkSession> _sessions = <String, BenchmarkSession>{};
  @override
  Future<void> save(BenchmarkSession session) async =>
      _sessions[session.sessionId] = session;
  @override
  Future<BenchmarkSession?> find(String sessionId) async =>
      _sessions[sessionId];
}

/// Read-only registry of benchmark definitions.
class BenchmarkRegistry {
  BenchmarkRegistry(Iterable<BenchmarkDefinition> definitions)
      : _definitions = UnmodifiableListView(definitions);
  final List<BenchmarkDefinition> _definitions;
  List<BenchmarkDefinition> get all => _definitions;
  BenchmarkDefinition? findById(String id) => _definitions
      .cast<BenchmarkDefinition?>()
      .firstWhere((item) => item?.id == id, orElse: () => null);
}
