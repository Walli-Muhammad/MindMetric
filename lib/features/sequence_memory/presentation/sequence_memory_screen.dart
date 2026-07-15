import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/haptics_service.dart';
import '../../../database/local_database.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../../../repositories/settings_repository.dart';
import '../application/sequence_memory_controller.dart';

class SequenceMemoryScreen extends StatefulWidget {
  const SequenceMemoryScreen({super.key});
  @override
  State<SequenceMemoryScreen> createState() => _SequenceMemoryScreenState();
}

class _SequenceMemoryScreenState extends State<SequenceMemoryScreen> {
  SequenceMemoryController? _controller;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    final preferences = await SharedPreferences.getInstance();
    if (!mounted) return;
    final settings = SettingsRepository(preferences);
    final seed = DateTime.now().millisecondsSinceEpoch;
    _controller = SequenceMemoryController(
      clock: ProductionBenchmarkClock(),
      random: RandomSeeded(seed),
      repository: SqliteBenchmarkRepository(LocalDatabase()),
      idGenerator: const UuidBenchmarkSessionIdGenerator(),
      haptics: settings.hapticsEnabled
          ? const SystemHapticsService()
          : const NoOpHapticsService(),
      seed: seed,
      reducedMotion: settings.reducedMotion,
    )..addListener(_changed);
    if (mounted) setState(() {});
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(
        body: SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }
    final state = controller.state;
    return Scaffold(
      appBar: AppBar(title: const Text('Sequence Memory')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: state.phase == SequencePhase.tutorial
              ? _tutorial()
              : state.phase == SequencePhase.completed
                  ? _result(state)
                  : _game(state),
        ),
      ),
    );
  }

  Widget _game(SequenceMemoryState state) => Column(
        children: [
          Text('Level ${state.level}',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(state.phase == SequencePhase.playback
              ? 'Watch the sequence'
              : state.phase == SequencePhase.input
                  ? 'Your turn'
                  : 'Level complete'),
          const SizedBox(height: 24),
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10),
                  itemCount: 9,
                  itemBuilder: (_, index) => _tile(state, index),
                ),
              ),
            ),
          ),
        ],
      );

  Widget _tile(SequenceMemoryState state, int index) {
    final highlighted = state.highlightedTile == index;
    return Semantics(
      button: true,
      label: 'Sequence tile ${index + 1}${highlighted ? ', highlighted' : ''}',
      child: Material(
        color: highlighted
            ? Theme.of(context).colorScheme.primaryContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: state.phase == SequencePhase.input
              ? () => _controller!.tapTile(index)
              : null,
          borderRadius: BorderRadius.circular(16),
          child: Center(
              child: Icon(highlighted ? Icons.circle : Icons.crop_square,
                  color: highlighted
                      ? Theme.of(context).colorScheme.onPrimaryContainer
                      : Theme.of(context).colorScheme.outline)),
        ),
      ),
    );
  }

  Widget _tutorial() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.grid_3x3, size: 64),
          const SizedBox(height: 20),
          Text('Watch. Remember. Repeat.',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center),
          const SizedBox(height: 12),
          const Text(
              'Tiles will light up one at a time. When playback ends, tap them in the same order. The sequence grows after every successful level.',
              textAlign: TextAlign.center),
          const SizedBox(height: 24),
          FilledButton(
              onPressed: _controller!.start,
              child: const Text('Start tutorial')),
        ],
      );

  Widget _result(SequenceMemoryState state) {
    final result = state.result!;
    return ListView(
      children: [
        Text('Level ${result.primaryMetric.numericValue.round()}',
            style: Theme.of(context).textTheme.displaySmall,
            textAlign: TextAlign.center),
        const Text('Highest completed level', textAlign: TextAlign.center),
        const SizedBox(height: 24),
        for (final metric in result.secondaryMetrics)
          ListTile(
              title: Text(metric.displayName),
              trailing: Text(metric.numericValue.round().toString())),
        ListTile(
            title: const Text('Game score'),
            trailing: Text(result.gameScore.round().toString())),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: () => context.pop(true),
            child: const Text('Return to Tests')),
      ],
    );
  }
}
