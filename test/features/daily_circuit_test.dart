import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/database/local_models.dart';
import 'package:mindmetric/features/daily_circuit/application/daily_circuit_controller.dart';
import 'package:mindmetric/features/daily_circuit/domain/daily_circuit_logic.dart';

class MemoryCircuitRepository implements DailyCircuitRepository {
  final Map<String, DailyCircuit> values = {};
  @override
  Future<DailyCircuit?> getDailyCircuit(String utcDateKey) async =>
      values[utcDateKey];
  @override
  Future<List<String>> listCompletedCircuitDateKeys() async => values.values
      .where((c) => c.status == 'completed')
      .map((c) => c.utcDateKey)
      .toList();
  @override
  Future<void> saveDailyCircuit(DailyCircuit circuit) async =>
      values[circuit.utcDateKey] = circuit;
}

class MemoryCircuitSessions implements CircuitSessionRepository {
  final Map<String, BenchmarkSession> sessions = {};
  @override
  Future<BenchmarkSession?> find(String sessionId) async => sessions[sessionId];
  @override
  Future<List<BenchmarkSession>> listSessionsForBenchmark(String benchmarkId,
          {int limit = 100}) async =>
      sessions.values
          .where((s) => s.benchmarkId == benchmarkId)
          .take(limit)
          .toList();
}

class MemoryStreakStore implements CircuitStreakStore {
  StreakState state = const StreakState(current: 0, longest: 0);
  int writes = 0;
  @override
  Future<StreakState> read() async => state;
  @override
  Future<void> write(StreakState value) async {
    state = value;
    writes++;
  }
}

BenchmarkSession completedSession(
        String id, String benchmarkId, double score, double consistency) =>
    BenchmarkSession(
        sessionId: id,
        benchmarkId: benchmarkId,
        benchmarkVersion: 1,
        startedAt: DateTime.utc(2026, 7, 15),
        completedAt: DateTime.utc(2026, 7, 15, 1),
        status: BenchmarkStatus.completed,
        seed: 1,
        result: BenchmarkResult(
            primaryMetric: const MetricValue(
                key: 'metric',
                displayName: 'Metric',
                numericValue: 1,
                unit: 'value'),
            gameScore: score,
            consistencyScore: consistency,
            validity: AttemptValidity.valid,
            summary: 'done',
            benchmarkVersion: 1));

void main() {
  test('daily generation is deterministic, versioned, and selects four', () {
    const one = DailyCircuitGenerator(version: 1);
    const two = DailyCircuitGenerator(version: 2);
    final date = DateTime.utc(2026, 7, 15);
    expect(one.generate(date).benchmarkIds, one.generate(date).benchmarkIds);
    expect(one.generate(date).benchmarkIds.length, 4);
    expect(one.generate(date).benchmarkIds.toSet().length, 4);
    expect(one.generate(date).circuitId, isNot(two.generate(date).circuitId));
  });

  test('UTC date boundaries use the UTC calendar day', () {
    const generator = DailyCircuitGenerator();
    final before = generator.generate(DateTime.parse('2026-07-15T23:59:59Z'));
    final after = generator.generate(DateTime.parse('2026-07-16T00:00:00Z'));
    final offsetSame =
        generator.generate(DateTime.parse('2026-07-15T17:00:00-07:00'));
    expect(before.utcDateKey, '2026-07-15');
    expect(after.utcDateKey, '2026-07-16');
    expect(offsetSame.utcDateKey, '2026-07-16');
  });

  test('migrates removed activities out of an active circuit', () async {
    final repository = MemoryCircuitRepository();
    await repository.saveDailyCircuit(const DailyCircuit(
        circuitId: 'daily-v1-2026-07-15',
        utcDateKey: '2026-07-15',
        benchmarkIds: [
          'rhythm_recall',
          'reaction_time',
          'sequence_memory',
          'signal_control'
        ],
        status: 'in_progress',
        completionPercentage: .25,
        generatorVersion: 1,
        completedBenchmarkIds: ['reaction_time'],
        activitySessionIds: {'reaction_time': 'session-one'}));
    final controller = DailyCircuitController(
        repository: repository,
        sessionRepository: MemoryCircuitSessions(),
        streakStore: MemoryStreakStore(),
        now: () => DateTime.utc(2026, 7, 15));
    await controller.initialize();
    expect(controller.state.circuit!.benchmarkIds,
        isNot(contains('rhythm_recall')));
    expect(controller.state.circuit!.benchmarkIds,
        isNot(contains('signal_control')));
    expect(controller.state.circuit!.benchmarkIds.length, 4);
    expect(controller.state.circuit!.completedBenchmarkIds,
        contains('reaction_time'));
    expect(controller.state.circuit!.generatorVersion, 3);
  });

  test('resume preserves progress and interrupted activity does not advance',
      () async {
    final repository = MemoryCircuitRepository();
    final sessions = MemoryCircuitSessions();
    final streak = MemoryStreakStore();
    DateTime now() => DateTime.utc(2026, 7, 15);
    final first = DailyCircuitController(
        repository: repository,
        sessionRepository: sessions,
        streakStore: streak,
        now: now);
    await first.initialize();
    final id = first.nextBenchmarkId!;
    sessions.sessions['s1'] = completedSession('s1', id, 70, .8);
    await first.activityReturned(benchmarkId: id, completed: false);
    expect(first.state.circuit!.completedBenchmarkIds, isEmpty);
    await first.activityReturned(
        benchmarkId: id, completed: true, sessionId: 's1');
    final resumed = DailyCircuitController(
        repository: repository,
        sessionRepository: sessions,
        streakStore: streak,
        now: now);
    await resumed.initialize();
    expect(resumed.state.circuit!.completedBenchmarkIds, [id]);
    expect(resumed.nextBenchmarkId, isNot(id));
  });

  test('completion is idempotent and updates streak once', () async {
    final repository = MemoryCircuitRepository();
    final sessions = MemoryCircuitSessions();
    final streak = MemoryStreakStore();
    final controller = DailyCircuitController(
        repository: repository,
        sessionRepository: sessions,
        streakStore: streak,
        now: () => DateTime.utc(2026, 7, 15));
    await controller.initialize();
    for (var i = 0; i < 4; i++) {
      final id = controller.nextBenchmarkId!;
      final sessionId = 's$i';
      sessions.sessions[sessionId] =
          completedSession(sessionId, id, (60 + i).toDouble(), .7 + i / 20);
      await controller.activityReturned(
          benchmarkId: id, completed: true, sessionId: sessionId);
      controller.continueFromTransition();
    }
    expect(controller.state.phase, DailyCircuitPhase.completed);
    expect(streak.state.current, 1);
    expect(streak.writes, 1);
    final firstId = controller.state.circuit!.benchmarkIds.first;
    await controller.activityReturned(
        benchmarkId: firstId, completed: true, sessionId: 's0');
    expect(streak.writes, 1);
  });

  test('streak continues on consecutive days and breaks after a gap', () {
    const calculator = StreakCalculator();
    final dayOne = calculator.complete(
        const StreakState(current: 0, longest: 0), '2026-07-13');
    final dayTwo = calculator.complete(dayOne, '2026-07-14');
    final duplicate = calculator.complete(dayTwo, '2026-07-14');
    final breakState = calculator.complete(dayTwo, '2026-07-16');
    expect(dayTwo.current, 2);
    expect(duplicate.current, 2);
    expect(breakState.current, 1);
    expect(breakState.longest, 2);
  });

  test('recent baseline wording handles insufficient and comparative history',
      () {
    expect(recentBaselineMessage(70, [65, 66]), 'Not enough history yet');
    expect(
        recentBaselineMessage(80, [60, 62, 64]), 'Above your recent average');
    expect(
        recentBaselineMessage(50, [70, 72, 74]), 'Below your recent average');
    expect(recentBaselineMessage(70, [68, 70, 72]), 'Near your usual range');
  });
}
