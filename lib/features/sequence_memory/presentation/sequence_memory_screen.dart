import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/theme/design_tokens.dart';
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
      appBar: AppBar(
          centerTitle: true,
          title: const Column(mainAxisSize: MainAxisSize.min, children: [
            Text('MindMetric',
                style: TextStyle(fontSize: 12, letterSpacing: 1)),
            Text('Sequence Memory')
          ])),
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
          const SizedBox(height: AppSpacing.sm),
          Text('Level ${state.level}',
              style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppRadius.pill)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    state.phase == SequencePhase.playback
                        ? Icons.visibility_rounded
                        : state.phase == SequencePhase.input
                            ? Icons.touch_app_rounded
                            : Icons.check_circle_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 7),
                Text(state.phase == SequencePhase.playback
                    ? 'Watch the sequence'
                    : state.phase == SequencePhase.input
                        ? 'Your turn'
                        : 'Level complete')
              ])),
          const SizedBox(height: AppSpacing.xl),
          Expanded(
            child: LayoutBuilder(builder: (context, constraints) {
              final size = math.min(
                  440.0, math.min(constraints.maxWidth, constraints.maxHeight));
              return Center(
                  child: SizedBox.square(
                      dimension: size,
                      child: GridView.builder(
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12),
                        itemCount: 9,
                        itemBuilder: (_, index) => _tile(state, index),
                      )));
            }),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
      );

  Widget _tile(SequenceMemoryState state, int index) {
    final highlighted = state.highlightedTile == index;
    return Semantics(
      button: true,
      label: 'Sequence tile ${index + 1}${highlighted ? ', highlighted' : ''}',
      child: AnimatedContainer(
          duration: _controller!.reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
              color: highlighted
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).brightness == Brightness.dark
                      ? Theme.of(context).colorScheme.surfaceContainerHigh
                      : AppColors.blueSoft,
              borderRadius: BorderRadius.circular(AppRadius.tile),
              border: Border.all(
                  color: highlighted
                      ? Theme.of(context).colorScheme.primary
                      : AppColors.blue.withValues(alpha: .5),
                  width: 2),
              boxShadow: [
                BoxShadow(
                    color: (highlighted
                            ? Theme.of(context).colorScheme.primary
                            : AppColors.blue)
                        .withValues(alpha: highlighted ? .3 : .14),
                    blurRadius: highlighted ? 16 : 8,
                    offset: const Offset(0, 4))
              ]),
          child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: state.phase == SequencePhase.input
                    ? () => _controller!.tapTile(index)
                    : null,
                borderRadius: BorderRadius.circular(AppRadius.tile),
                child: Center(
                    child: AnimatedSwitcher(
                        duration: _controller!.reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 100),
                        child: highlighted
                            ? Icon(Icons.circle,
                                key: const ValueKey('active'),
                                size: 28,
                                color: Theme.of(context).colorScheme.onPrimary)
                            : Icon(Icons.circle_outlined,
                                key: const ValueKey('idle'),
                                size: 18,
                                color: AppColors.blue.withValues(alpha: .42)))),
              ))),
    );
  }

  Widget _tutorial() => Center(
      child: Card(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                            color:
                                Theme.of(context).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(24)),
                        child: Icon(Icons.grid_view_rounded,
                            size: 38,
                            color: Theme.of(context).colorScheme.primary)),
                    const SizedBox(height: 24),
                    Text('Watch. Remember. Repeat.',
                        style: Theme.of(context).textTheme.headlineSmall,
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    const Text(
                        'Tiles light up one at a time. When playback ends, repeat the same order. Every successful level adds one more tile.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 24),
                    SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                            onPressed: _controller!.start,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Start sequence')))
                  ])))));

  Widget _result(SequenceMemoryState state) {
    final result = state.result!;
    return ListView(
      children: [
        Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(children: [
                  const Icon(Icons.emoji_events_rounded, size: 52),
                  const SizedBox(height: 12),
                  Text('Level ${result.primaryMetric.numericValue.round()}',
                      style: Theme.of(context).textTheme.displaySmall,
                      textAlign: TextAlign.center),
                  const Text('Highest completed level',
                      textAlign: TextAlign.center)
                ]))),
        const SizedBox(height: AppSpacing.md),
        Card(
            child: Column(children: [
          for (final metric in result.secondaryMetrics)
            ListTile(
                title: Text(metric.displayName),
                trailing: Text(metric.numericValue.round().toString())),
          ListTile(
              title: const Text('Game score'),
              trailing: Text(result.gameScore.round().toString())),
        ])),
        const SizedBox(height: 20),
        FilledButton(
            onPressed: () => context.pop(true),
            child: const Text('Return to Tests')),
      ],
    );
  }
}
