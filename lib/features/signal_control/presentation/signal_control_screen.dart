import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../database/local_database.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/signal_control_controller.dart';
import '../domain/signal_control_logic.dart';

class SignalControlScreen extends StatefulWidget {
  const SignalControlScreen({super.key});
  @override
  State<SignalControlScreen> createState() => _SignalControlScreenState();
}

class _SignalControlScreenState extends State<SignalControlScreen>
    with WidgetsBindingObserver {
  late final SignalControlController _controller;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final seed = DateTime.now().millisecondsSinceEpoch;
    _controller = SignalControlController(
        clock: ProductionBenchmarkClock(),
        random: RandomSeeded(seed),
        repository: SqliteBenchmarkRepository(LocalDatabase()),
        idGenerator: const UuidBenchmarkSessionIdGenerator(),
        seed: seed)
      ..addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _controller.handleLifecycleInterruption();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_changed);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;
    return Scaffold(
        appBar: AppBar(title: const Text('Signal Control')),
        body: SafeArea(
            child: switch (state.phase) {
          SignalControlPhase.instructions => _instructions(),
          SignalControlPhase.ready => _ready(),
          SignalControlPhase.completed => _result(state),
          _ => _game(state)
        }));
  }

  Widget _instructions() => Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.pan_tool_alt, size: 64),
        const SizedBox(height: 20),
        Text('Tap only green circles',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center),
        const SizedBox(height: 12),
        const Text(
            'Ignore red circles and every square. Every signal includes shape and text, so colour is never the only cue.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        FilledButton(
            onPressed: _controller.startPractice,
            child: const Text('Start practice'))
      ]));
  Widget _ready() => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Practice complete',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            const Text('The scored round lasts about 40 seconds.'),
            const SizedBox(height: 24),
            FilledButton(
                onPressed: _controller.startSession,
                child: const Text('Begin scored round'))
          ])));
  Widget _game(SignalControlState state) {
    final trial = state.current;
    return Semantics(
        button: true,
        label: trial?.accessibleLabel ?? 'Between signals',
        child: InkWell(
            onTap: _controller.tap,
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  LinearProgressIndicator(
                      value: state.totalTrials == 0
                          ? 0
                          : state.trialNumber / state.totalTrials),
                  const Spacer(),
                  if (trial == null)
                    const Text('Next signal…')
                  else ...[
                    Icon(
                        trial.shape == SignalShape.circle
                            ? Icons.circle
                            : Icons.square,
                        size: 150,
                        color: trial.colour == SignalColour.green
                            ? Colors.green.shade600
                            : Colors.red.shade600),
                    const SizedBox(height: 18),
                    Text(trial.accessibleLabel.toUpperCase(),
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    Text(state.phase == SignalControlPhase.practice
                        ? 'PRACTICE'
                        : 'Tap only if this is the target')
                  ],
                  const Spacer()
                ]))));
  }

  Widget _result(SignalControlState state) {
    final result = state.result!;
    return ListView(padding: const EdgeInsets.all(24), children: [
      Text('${result.primaryMetric.numericValue.toStringAsFixed(1)}%',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Overall accuracy', textAlign: TextAlign.center),
      const SizedBox(height: 16),
      const Text(
          'Speed and control are both important. Fast responses cannot compensate for frequent false positives.',
          textAlign: TextAlign.center),
      const SizedBox(height: 16),
      for (final metric in result.secondaryMetrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(metric.unit == 'ms'
                ? '${metric.numericValue.round()} ms'
                : metric.numericValue.toStringAsFixed(metric.precision))),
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
