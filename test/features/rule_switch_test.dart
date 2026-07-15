import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/rule_switch/application/rule_switch_controller.dart';
import 'package:mindmetric/features/rule_switch/domain/rule_switch_logic.dart';

class RuleClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class RuleIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'rule-session';
}

class RuleScheduled {
  RuleScheduled(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class RuleTask implements TrialTask {
  RuleTask(this.item);
  final RuleScheduled item;
  @override
  void cancel() => item.cancelled = true;
}

class RuleScheduler implements TrialScheduler {
  RuleScheduler(this.clock);
  final RuleClock clock;
  final List<RuleScheduled> queue = [];
  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = RuleScheduled(delay, callback);
    queue.add(item);
    return RuleTask(item);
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

RuleSwitchController makeRuleController(RuleClock clock,
        RuleScheduler scheduler, MemoryBenchmarkRepository repository) =>
    RuleSwitchController(
        clock: clock,
        random: RandomSeeded(12),
        repository: repository,
        idGenerator: RuleIds(),
        seed: 12,
        scheduler: scheduler,
        now: () => DateTime.utc(2026));
void completeRulePractice(
    RuleSwitchController controller, RuleScheduler scheduler) {
  controller.startPractice();
  for (var i = 0; i < 8; i++) {
    scheduler.fireNext();
  }
  expect(controller.state.phase, RuleSwitchPhase.ready);
}

RuleSwitchOutcome outcome(RuleSwitchTrial trial,
        {required bool correct, required int milliseconds}) =>
    RuleSwitchOutcome(
        trial: trial,
        response: correct
            ? trial.correctSide
            : (trial.correctSide == ResponseSide.left
                ? ResponseSide.right
                : ResponseSide.left),
        responseTime: Duration(milliseconds: milliseconds));

void main() {
  test('generator is deterministic, balanced, and classifies switches', () {
    final a = RuleSwitchGenerator(RandomSeeded(5)).generate();
    final b = RuleSwitchGenerator(RandomSeeded(5)).generate();
    expect(a.map((t) => '${t.rule.name}-${t.correctSide.name}'),
        b.map((t) => '${t.rule.name}-${t.correctSide.name}'));
    expect(a.where((t) => t.rule == SwitchRule.shape).length, 24);
    expect(a.where((t) => t.correctSide == ResponseSide.left).length, 24);
    for (var i = 1; i < a.length; i++) {
      expect(a[i].isSwitch, a[i].rule != a[i - 1].rule);
      expect(a[i].mappedSide, a[i].correctSide);
    }
  });

  test('switch cost is transparent median difference', () {
    const repeat = RuleSwitchTrial(
        index: 0,
        rule: SwitchRule.shape,
        shape: SwitchShape.circle,
        colour: SwitchColour.blue,
        correctSide: ResponseSide.left,
        isSwitch: false);
    const switched = RuleSwitchTrial(
        index: 1,
        rule: SwitchRule.colour,
        shape: SwitchShape.square,
        colour: SwitchColour.blue,
        correctSide: ResponseSide.left,
        isSwitch: true);
    final outcomes = <RuleSwitchOutcome>[];
    for (var i = 0; i < 20; i++) {
      outcomes.add(outcome(repeat, correct: true, milliseconds: 400));
      outcomes.add(outcome(switched, correct: true, milliseconds: 550));
    }
    final result = const RuleSwitchCalculator().calculate(outcomes);
    expect(
        result.secondaryMetrics
            .firstWhere((m) => m.key == 'switch_cost_ms')
            .numericValue,
        150);
  });

  test('accuracy dominates fast inaccurate responses', () {
    final trials = RuleSwitchGenerator(RandomSeeded(9)).generate(count: 40);
    final fastWrong = [
      for (final trial in trials)
        outcome(trial, correct: false, milliseconds: 150)
    ];
    final slowCorrect = [
      for (final trial in trials)
        outcome(trial, correct: true, milliseconds: 900)
    ];
    expect(
        const RuleSwitchCalculator().calculate(slowCorrect).gameScore,
        greaterThan(
            const RuleSwitchCalculator().calculate(fastWrong).gameScore));
  });

  test('rejects input before activation and invalid response times', () {
    final clock = RuleClock();
    final scheduler = RuleScheduler(clock);
    final controller =
        makeRuleController(clock, scheduler, MemoryBenchmarkRepository());
    expect(controller.respond(ResponseSide.left), isFalse);
    completeRulePractice(controller, scheduler);
    controller.startSession();
    expect(controller.respond(controller.state.current!.correctSide), isTrue);
    expect(controller.outcomes.single.invalidReason, 'invalid_response_time');
  });

  test('disposal cancels active trial', () {
    final clock = RuleClock();
    final scheduler = RuleScheduler(clock);
    final controller =
        makeRuleController(clock, scheduler, MemoryBenchmarkRepository());
    controller.startPractice();
    final pending = scheduler.queue.single;
    controller.dispose();
    expect(pending.cancelled, isTrue);
  });

  test('persists complete raw trial results', () async {
    final clock = RuleClock();
    final scheduler = RuleScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeRuleController(clock, scheduler, repository);
    completeRulePractice(controller, scheduler);
    controller.startSession();
    while (controller.state.phase != RuleSwitchPhase.completed) {
      final trial = controller.state.current;
      if (trial != null) {
        clock.value += const Duration(milliseconds: 400);
        controller.respond(trial.correctSide);
      }
      scheduler.fireNext();
      await Future<void>.delayed(Duration.zero);
    }
    final session = await repository.find('rule-session');
    expect(session?.attempts.length, 48);
    expect(session?.result?.validity, AttemptValidity.valid);
  });
}
