import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../database/local_database.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/reaction_time_controller.dart';

class ReactionTimeScreen extends StatefulWidget {
  const ReactionTimeScreen({super.key});
  @override
  State<ReactionTimeScreen> createState() => _ReactionTimeScreenState();
}

class _ReactionTimeScreenState extends State<ReactionTimeScreen>
    with WidgetsBindingObserver {
  late final SqliteBenchmarkRepository _repository;
  late final ReactionTimeController _controller;
  bool _signalFrameScheduled = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final seed = DateTime.now().millisecondsSinceEpoch;
    _repository = SqliteBenchmarkRepository(LocalDatabase());
    _controller = ReactionTimeController(
        clock: ProductionBenchmarkClock(),
        random: RandomSeeded(seed),
        repository: _repository,
        idGenerator: const UuidBenchmarkSessionIdGenerator(),
        seed: seed,
        personalBestLoader: _repository.getValidPersonalBest)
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
    if (state.phase == ReactionPhase.respond && !_signalFrameScheduled) {
      _signalFrameScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.markSignalPresented();
      });
    } else if (state.phase != ReactionPhase.respond) {
      _signalFrameScheduled = false;
    }
    return Scaffold(
        appBar: AppBar(title: const Text('Reaction Time')),
        body: SafeArea(
            child: Semantics(
                label: 'Reaction area',
                button: true,
                child: InkWell(
                    onTap: _controller.tap,
                    child: ColoredBox(
                        color: state.phase == ReactionPhase.respond
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Theme.of(context).colorScheme.surface,
                        child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(child: _content(state))))))));
  }

  Widget _content(ReactionTimeState state) => switch (state.phase) {
        ReactionPhase.instructions =>
          Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.flash_on, size: 64),
            const SizedBox(height: 20),
            Text('Tap when the signal appears',
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text(
                'Complete five valid trials. Early taps count as false starts. Screen hardware can affect absolute times.',
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton(
                onPressed: _controller.start, child: const Text('Start'))
          ]),
        ReactionPhase.waiting => _message(Icons.hourglass_top, 'Wait for it…',
            '${state.validTrials}/5 valid trials'),
        ReactionPhase.respond => _message(
            Icons.touch_app, 'TAP NOW', '${state.validTrials}/5 valid trials'),
        ReactionPhase.feedback => _message(
            state.lastReaction == null
                ? Icons.warning_amber
                : Icons.check_circle,
            state.lastReaction == null
                ? 'Too soon'
                : '${state.lastReaction!.inMilliseconds} ms',
            'False starts: ${state.falseStarts}'),
        ReactionPhase.completed => _result(state),
      };
  Widget _message(IconData icon, String title, String subtitle) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 72),
        const SizedBox(height: 16),
        Text(title,
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(subtitle)
      ]);
  Widget _result(ReactionTimeState state) {
    final result = state.result!;
    final metrics = result.secondaryMetrics;
    return ListView(shrinkWrap: true, children: [
      Text('${result.primaryMetric.numericValue.round()} ms',
          style: Theme.of(context).textTheme.displaySmall,
          textAlign: TextAlign.center),
      const Text('Median reaction time', textAlign: TextAlign.center),
      const SizedBox(height: 20),
      for (final metric in metrics)
        ListTile(
            title: Text(metric.displayName),
            trailing: Text(metric.unit == 'count'
                ? '${metric.numericValue.round()}'
                : '${metric.numericValue.round()} ${metric.unit}')),
      ListTile(
          title: const Text('Consistency'),
          trailing: Text('${(result.consistencyScore * 100).round()}%')),
      ListTile(
          title: const Text('Game score'),
          trailing: Text(result.gameScore.round().toString())),
      if (state.personalBestDifference != null)
        Text(
            state.personalBestDifference! < 0
                ? '${state.personalBestDifference!.abs().round()} ms faster than your previous best'
                : '${state.personalBestDifference!.round()} ms behind your best',
            textAlign: TextAlign.center),
      const SizedBox(height: 20),
      FilledButton(
          onPressed: () => context.pop(true),
          child: const Text('Return to Tests'))
    ]);
  }
}
