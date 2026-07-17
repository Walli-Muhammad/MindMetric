import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/number_memory/application/number_memory_controller.dart';
import 'package:mindmetric/features/number_memory/domain/number_memory_logic.dart';

class NumberClock implements BenchmarkClock {
  Duration value = Duration.zero;

  @override
  Duration get elapsed => value;
}

class NumberIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'number-session';
}

class NumberTask implements TrialTask {
  NumberTask(this.item);
  final NumberTaskItem item;

  @override
  void cancel() => item.cancelled = true;
}

class NumberTaskItem {
  NumberTaskItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class NumberScheduler implements TrialScheduler {
  NumberScheduler(this.clock);
  final NumberClock clock;
  final List<NumberTaskItem> queue = [];

  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = NumberTaskItem(delay, callback);
    queue.add(item);
    return NumberTask(item);
  }

  void fireNext() {
    while (queue.isNotEmpty) {
      final item = queue.removeAt(0);
      if (!item.cancelled) {
        clock.value += item.delay;
        item.callback();
        return;
      }
    }
  }
}

NumberMemoryController makeNumberController(
  NumberClock clock,
  NumberScheduler scheduler,
  MemoryBenchmarkRepository repository, {
  int maxLevel = 20,
}) =>
    NumberMemoryController(
      clock: clock,
      random: RandomSeeded(17),
      repository: repository,
      idGenerator: NumberIds(),
      seed: 17,
      maxLevel: maxLevel,
      scheduler: scheduler,
      now: () => DateTime.utc(2026),
    );

void main() {
  test('generator is deterministic and creates valid progressive numbers', () {
    final first = NumberMemoryGenerator(RandomSeeded(4));
    final second = NumberMemoryGenerator(RandomSeeded(4));
    for (var level = 1; level <= 12; level++) {
      final a = first.generate(level);
      final b = second.generate(level);
      expect(a.value, b.value);
      expect(a.value.length, level);
      expect(a.value.startsWith('0'), isFalse);
      expect(a.revealDuration, lessThanOrEqualTo(const Duration(seconds: 6)));
    }
  });

  test('locks input during reveal and advances after exact recall', () {
    final clock = NumberClock();
    final scheduler = NumberScheduler(clock);
    final controller = makeNumberController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    final answer = controller.round!.value;
    expect(controller.submit(answer), isFalse);
    scheduler.fireNext();
    expect(controller.state.phase, NumberMemoryPhase.input);
    expect(controller.submit(answer), isTrue);
    expect(controller.state.phase, NumberMemoryPhase.levelComplete);
    expect(controller.submit(answer), isFalse);
    scheduler.fireNext();
    expect(controller.state.level, 2);
  });

  test('wrong answer ends the session and records comparison', () async {
    final clock = NumberClock();
    final scheduler = NumberScheduler(clock);
    final controller = makeNumberController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    scheduler.fireNext();
    final expected = controller.round!.value;
    controller.submit(expected == '9' ? '8' : '9');
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.phase, NumberMemoryPhase.completed);
    expect(controller.state.expectedAnswer, expected);
    expect(controller.state.result!.validity, AttemptValidity.invalid);
  });

  test('persists a valid completed session at the configured maximum',
      () async {
    final clock = NumberClock();
    final scheduler = NumberScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeNumberController(
      clock,
      scheduler,
      repository,
      maxLevel: 2,
    );
    controller.start();
    for (var level = 1; level <= 2; level++) {
      scheduler.fireNext();
      controller.submit(controller.round!.value);
      if (level < 2) scheduler.fireNext();
    }
    await Future<void>.delayed(Duration.zero);
    final session = await repository.find('number-session');
    expect(session?.benchmarkId, 'number_memory');
    expect(session?.result?.primaryMetric.numericValue, 2);
    expect(session?.result?.validity, AttemptValidity.valid);
    expect(session?.attempts.single.rawEvents.length, 2);
  });
}
