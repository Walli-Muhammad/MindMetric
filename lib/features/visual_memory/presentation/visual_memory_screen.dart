import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/visual_memory_controller.dart';

/// Brief tile-pattern recall activity with progressive boards and three lives.
class VisualMemoryScreen extends StatefulWidget {
  const VisualMemoryScreen({super.key});

  @override
  State<VisualMemoryScreen> createState() => _VisualMemoryScreenState();
}

class _VisualMemoryScreenState extends State<VisualMemoryScreen> {
  VisualMemoryController? _controller;
  bool _reducedMotion = false;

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
    _reducedMotion = settings.reducedMotion;
    _controller = VisualMemoryController(
      clock: ProductionBenchmarkClock(),
      random: RandomSeeded(seed),
      repository: SqliteBenchmarkRepository(LocalDatabase()),
      idGenerator: const UuidBenchmarkSessionIdGenerator(),
      haptics: settings.hapticsEnabled
          ? const SystemHapticsService()
          : const NoOpHapticsService(),
      seed: seed,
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
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final state = controller.state;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Column(mainAxisSize: MainAxisSize.min, children: [
          Text('MindMetric', style: TextStyle(fontSize: 12, letterSpacing: 1)),
          Text('Visual Memory'),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: state.phase == VisualMemoryPhase.tutorial
              ? _tutorial(controller)
              : state.phase == VisualMemoryPhase.completed
                  ? _result(state)
                  : _game(state),
        ),
      ),
    );
  }

  Widget _tutorial(VisualMemoryController controller) => Center(
        child: Card(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: AppColors.amber.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: const Icon(Icons.window_rounded,
                      color: AppColors.amber, size: 42),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Remember the marked tiles',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Marked tiles appear briefly, then hide. Find every marked tile to advance. The board grows as you progress, and incorrect tiles cost one of three lives.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: controller.start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start first board'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _game(VisualMemoryState state) {
    final round = _controller!.round!;
    return Column(children: [
      Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('LEVEL ${state.level}',
                style: AppTypography.eyebrow
                    .copyWith(color: Theme.of(context).colorScheme.primary)),
            const SizedBox(height: 2),
            Text(_phaseLabel(state.phase),
                style: Theme.of(context).textTheme.titleLarge),
          ]),
        ),
        Semantics(
          label: '${state.lives} lives remaining',
          child: Row(
            children: List.generate(
              3,
              (index) => Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Icon(
                  index < state.lives
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: index < state.lives
                      ? AppColors.coral
                      : Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
      ]),
      const SizedBox(height: AppSpacing.lg),
      Expanded(
        child: LayoutBuilder(builder: (context, constraints) {
          final size = math.min(
            480.0,
            math.min(constraints.maxWidth, constraints.maxHeight),
          );
          return Center(
            child: SizedBox.square(
              dimension: size,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: round.gridSize,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: round.cellCount,
                itemBuilder: (_, index) => _tile(state, index),
              ),
            ),
          );
        }),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        state.phase == VisualMemoryPhase.reveal
            ? '${round.targets.length} marked tiles'
            : '${state.selectedTargets.length} of ${round.targets.length} found',
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ]);
  }

  Widget _tile(VisualMemoryState state, int index) {
    final targetVisible = state.phase == VisualMemoryPhase.reveal &&
        _controller!.round!.targets.contains(index);
    final selected = state.selectedTargets.contains(index);
    final wrong = state.wrongTiles.contains(index);
    final active = targetVisible || selected;
    final accent = wrong
        ? Theme.of(context).colorScheme.error
        : active
            ? AppColors.teal
            : AppColors.blue;
    return Semantics(
      button: state.phase == VisualMemoryPhase.input,
      label:
          'Visual memory tile ${index + 1}${targetVisible ? ', marked' : ''}',
      child: AnimatedContainer(
        duration:
            _reducedMotion ? Duration.zero : const Duration(milliseconds: 120),
        decoration: BoxDecoration(
          color: wrong
              ? Theme.of(context).colorScheme.errorContainer
              : active
                  ? AppColors.teal
                  : Theme.of(context).brightness == Brightness.dark
                      ? Theme.of(context).colorScheme.surfaceContainerHigh
                      : AppColors.blueSoft,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: .7), width: 2),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: state.phase == VisualMemoryPhase.input
                ? () => _controller!.tapTile(index)
                : null,
            borderRadius: BorderRadius.circular(14),
            child: Center(
              child: Icon(
                wrong
                    ? Icons.close_rounded
                    : active
                        ? Icons.star_rounded
                        : Icons.circle_outlined,
                size: active ? 26 : 14,
                color: active
                    ? Colors.white
                    : wrong
                        ? Theme.of(context).colorScheme.error
                        : AppColors.blue.withValues(alpha: .45),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(VisualMemoryState state) {
    final result = state.result!;
    return ListView(children: [
      Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(children: [
            const Icon(Icons.emoji_events_rounded, size: 52),
            const SizedBox(height: AppSpacing.sm),
            Text('Level ${result.primaryMetric.numericValue.round()}',
                style: Theme.of(context).textTheme.displaySmall,
                textAlign: TextAlign.center),
            const Text('Highest completed board', textAlign: TextAlign.center),
          ]),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Card(
        child: Column(children: [
          for (final metric in result.secondaryMetrics.take(2))
            ListTile(
              title: Text(metric.displayName),
              trailing: Text(metric.numericValue.round().toString()),
            ),
          ListTile(
            title: const Text('Game score'),
            trailing: Text(result.gameScore.round().toString()),
          ),
        ]),
      ),
      const SizedBox(height: AppSpacing.lg),
      FilledButton(
        onPressed: () => context.pop(true),
        child: const Text('Return to Tests'),
      ),
    ]);
  }

  static String _phaseLabel(VisualMemoryPhase phase) => switch (phase) {
        VisualMemoryPhase.reveal => 'Remember the stars',
        VisualMemoryPhase.input => 'Find every marked tile',
        VisualMemoryPhase.levelComplete => 'Board complete',
        _ => '',
      };
}
