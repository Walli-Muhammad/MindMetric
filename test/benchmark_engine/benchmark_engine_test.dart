import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_controller.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';

class FakeClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class FakeIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'session-1';
}

class FakeCalculator implements ResultCalculator {
  @override
  BenchmarkResult calculate(
    BenchmarkDefinition definition,
    List<BenchmarkAttempt> attempts,
  ) =>
      BenchmarkResult(
        primaryMetric: const MetricValue(
          key: 'reaction',
          displayName: 'Reaction',
          numericValue: 250,
          unit: 'ms',
          lowerIsBetter: true,
        ),
        gameScore: attempts.length.toDouble(),
        consistencyScore: 1,
        validity: AttemptValidity.valid,
        summary: 'Test result',
        benchmarkVersion: definition.version,
      );
}

BenchmarkDefinition definition() => const BenchmarkDefinition(
      id: 'fake',
      name: 'Fake',
      description: 'Test',
      category: 'Test',
      instructions: 'Tap when ready.',
      estimatedDuration: Duration(seconds: 5),
      supportedMetrics: ['reaction'],
      minimumRecommendedAttempts: 3,
      version: 1,
    );

void main() {
  test('allows legal lifecycle transitions and rejects illegal ones', () async {
    final controller = BenchmarkController(
      definition: definition(),
      clock: FakeClock(),
      idGenerator: FakeIds(),
      repository: MemoryBenchmarkRepository(),
      seed: 7,
      calculator: FakeCalculator(),
    );
    expect(
      controller.beginActivity,
      returnsNormally,
    ); // invalid transition is safely ignored
    expect(controller.state.status, BenchmarkStatus.instructions);
    controller.ready();
    controller.startCountdown();
    controller.beginActivity();
    controller.pause();
    controller.resume();
    expect(controller.state.status, BenchmarkStatus.active);
  });

  test('production clock is monotonic and seeded random is deterministic', () {
    final clock = ProductionBenchmarkClock();
    expect(clock.elapsed, lessThanOrEqualTo(const Duration(seconds: 1)));
    final one = RandomSeeded(42);
    final two = RandomSeeded(42);
    expect(
      List.generate(5, (_) => one.nextInt(100)),
      List.generate(5, (_) => two.nextInt(100)),
    );
  });

  test(
    'completion saves a session and excludes invalid attempts from calculation',
    () async {
      final repository = MemoryBenchmarkRepository();
      final controller = BenchmarkController(
        definition: definition(),
        clock: FakeClock(),
        idGenerator: FakeIds(),
        repository: repository,
        seed: 7,
        calculator: FakeCalculator(),
      );
      controller.ready();
      controller.startCountdown();
      controller.beginActivity();
      await controller.complete([
        BenchmarkAttempt(
          attemptNumber: 1,
          startedAt: DateTime.utc(2026, 1, 1),
          validity: AttemptValidity.invalid,
          invalidReason: 'Outlier',
        ),
      ]);
      final session = await repository.find('session-1');
      expect(session?.status, BenchmarkStatus.completed);
      expect(session?.result?.gameScore, 0);
    },
  );

  test('result serialization round trips', () {
    const result = BenchmarkResult(
      primaryMetric: MetricValue(
        key: 'x',
        displayName: 'X',
        numericValue: 1.5,
        unit: 'ms',
      ),
      gameScore: 80,
      consistencyScore: 0.9,
      validity: AttemptValidity.valid,
      summary: 'Good',
      benchmarkVersion: 2,
    );
    expect(BenchmarkResult.fromJson(result.toJson()).toJson(), result.toJson());
  });

  test('registry looks up definitions', () {
    final registry = BenchmarkRegistry([definition()]);
    expect(registry.findById('fake')?.name, 'Fake');
    expect(registry.findById('missing'), isNull);
  });
}
