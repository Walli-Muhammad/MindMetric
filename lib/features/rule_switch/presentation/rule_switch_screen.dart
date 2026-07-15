import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/rule_switch_controller.dart';
import '../domain/rule_switch_logic.dart';

class RuleSwitchScreen extends StatefulWidget {
  const RuleSwitchScreen({super.key});
  @override
  State<RuleSwitchScreen> createState() => _RuleSwitchScreenState();
}

class _RuleSwitchScreenState extends State<RuleSwitchScreen>
    with WidgetsBindingObserver {
  RuleSwitchController? _controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initialize();
  }

  Future<void> _initialize() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    final settings = SettingsRepository(preferences);
    final seed = DateTime.now().millisecondsSinceEpoch;
    _controller = RuleSwitchController(
        clock: ProductionBenchmarkClock(),
        random: RandomSeeded(seed),
        repository: SqliteBenchmarkRepository(LocalDatabase()),
        idGenerator: const UuidBenchmarkSessionIdGenerator(),
        seed: seed,
        reducedMotion: settings.reducedMotion)
      ..addListener(_changed);
    setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller?.handleLifecycleInterruption();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final state = controller.state;
    return Scaffold(
        appBar: AppBar(title: const Text('Rule Switch')),
        body: SafeArea(
            child: switch (state.phase) {
          RuleSwitchPhase.instructions => _instructions(controller),
          RuleSwitchPhase.ready => _ready(controller),
          RuleSwitchPhase.completed => _result(state),
          _ => _game(controller, state)
        }));
  }

  Widget _instructions(RuleSwitchController controller) => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.swap_horiz, size: 64),
        const SizedBox(height: 20),
        Text('Follow the active rule',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        const Text(
            'SHAPE: circle = left, square = right\nCOLOUR: blue = left, orange = right\n\nThe active rule is always shown as a word and icon.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: controller.startPractice,
            child: const Text('Start guided practice'))
      ]));
  Widget _ready(RuleSwitchController controller) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Practice complete',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: controller.startSession,
            child: const Text('Begin scored round'))
      ]));
  Widget _game(RuleSwitchController controller, RuleSwitchState state) {
    final trial = state.current;
    if (trial == null) {
      return Center(
          child: Text(state.lastCorrect == null
              ? 'Next trial…'
              : state.lastCorrect!
                  ? 'Correct'
                  : 'Check the rule'));
    }
    final isShape = trial.rule == SwitchRule.shape;
    return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          LinearProgressIndicator(
              value: state.totalTrials == 0
                  ? 0
                  : state.trialNumber / state.totalTrials),
          const SizedBox(height: 20),
          Chip(
              avatar: Icon(isShape ? Icons.category : Icons.palette),
              label: Text(isShape ? 'SHAPE RULE' : 'COLOUR RULE')),
          const Spacer(),
          Icon(trial.shape == SwitchShape.circle ? Icons.circle : Icons.square,
              size: 140,
              color: trial.colour == SwitchColour.blue
                  ? Colors.blue.shade600
                  : Colors.orange.shade700),
          const SizedBox(height: 12),
          Text(
              '${trial.colour.name.toUpperCase()} ${trial.shape.name.toUpperCase()}',
              style: Theme.of(context).textTheme.titleLarge),
          const Spacer(),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: () => controller.respond(ResponseSide.left),
                    icon: const Icon(Icons.arrow_left),
                    label: const Text('LEFT'))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton.icon(
                    onPressed: () => controller.respond(ResponseSide.right),
                    icon: const Icon(Icons.arrow_right),
                    label: const Text('RIGHT')))
          ])
        ]));
  }

  Widget _result(RuleSwitchState state) {
    final result = state.result!;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('${result.primaryMetric.numericValue.toStringAsFixed(1)}%',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Overall accuracy', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      Text(result.summary, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      for (final metric in result.secondaryMetrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(metric.unit == 'ms'
                ? '${metric.numericValue.round()} ms'
                : '${metric.numericValue.toStringAsFixed(metric.precision)}${metric.unit == '%' ? '%' : ''}')),
      ListTile(
          title: const Text('Consistency'),
          trailing: Text('${(result.consistencyScore * 100).round()}%')),
      ListTile(
          title: const Text('Game score'),
          trailing: Text(result.gameScore.round().toString())),
      const SizedBox(height: 20),
      FilledButton(
          onPressed: () => context.pop(true),
          child: const Text('Return to Tests'))
    ]);
  }
}
