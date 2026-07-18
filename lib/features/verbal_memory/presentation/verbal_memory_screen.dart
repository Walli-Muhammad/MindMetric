import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../database/local_database.dart';
import '../../../repositories/settings_repository.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/verbal_memory_controller.dart';

/// Seen-versus-first-time word recognition activity.
class VerbalMemoryScreen extends StatefulWidget {
  const VerbalMemoryScreen({super.key});

  @override
  State<VerbalMemoryScreen> createState() => _VerbalMemoryScreenState();
}

class _VerbalMemoryScreenState extends State<VerbalMemoryScreen> {
  VerbalMemoryController? _controller;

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
    _controller = VerbalMemoryController(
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
          Text('Verbal Memory'),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: switch (state.phase) {
            VerbalMemoryPhase.tutorial => _tutorial(controller),
            VerbalMemoryPhase.active => _game(state, enabled: true),
            VerbalMemoryPhase.feedback => _game(state, enabled: false),
            VerbalMemoryPhase.completed => _result(state),
          },
        ),
      ),
    );
  }

  Widget _tutorial(VerbalMemoryController controller) => Center(
        child: Card(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _featureIcon(Icons.menu_book_rounded),
                const SizedBox(height: AppSpacing.lg),
                Text('Have you seen this word?',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Words appear one at a time. Choose Seen before if the word appeared earlier in this session, or First time if it has not. Three mistakes end the session.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: controller.start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start word stream'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _game(VerbalMemoryState state, {required bool enabled}) => Column(
        children: [
          Row(children: [
            _statPill(Icons.bolt_rounded, '${state.score} correct'),
            const Spacer(),
            _lives(state.lives),
          ]),
          const Spacer(),
          if (state.phase == VerbalMemoryPhase.feedback)
            Icon(
              state.lastCorrect == true
                  ? Icons.check_circle_rounded
                  : Icons.cancel_rounded,
              size: 42,
              color: state.lastCorrect == true
                  ? AppColors.teal
                  : Theme.of(context).colorScheme.error,
            ),
          const SizedBox(height: AppSpacing.md),
          Semantics(
            liveRegion: true,
            label: 'Word: ${state.trial!.word}',
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                state.trial!.word,
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: enabled
                      ? () => _controller!.answer(seenBefore: true)
                      : null,
                  icon: const Icon(Icons.history_rounded),
                  label: const Text('Seen before'),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: FilledButton.icon(
                  onPressed: enabled
                      ? () => _controller!.answer(seenBefore: false)
                      : null,
                  icon: const Icon(Icons.fiber_new_rounded),
                  label: const Text('First time'),
                ),
              ),
            ]),
          ),
          const Spacer(),
          Text('Decision ${state.roundsPlayed + 1}',
              style: Theme.of(context).textTheme.bodyMedium),
        ],
      );

  Widget _result(VerbalMemoryState state) {
    final result = state.result!;
    return ListView(children: [
      Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(children: [
            const Icon(Icons.auto_stories_rounded, size: 52),
            const SizedBox(height: AppSpacing.sm),
            Text('${result.primaryMetric.numericValue.round()} words',
                style: Theme.of(context).textTheme.displaySmall,
                textAlign: TextAlign.center),
            const Text('Correct decisions', textAlign: TextAlign.center),
          ]),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Card(
        child: Column(children: [
          for (final metric in result.secondaryMetrics)
            ListTile(
              title: Text(metric.displayName),
              trailing: Text(
                '${metric.numericValue.toStringAsFixed(metric.precision)}${metric.unit == '%' ? '%' : ''}',
              ),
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

  Widget _featureIcon(IconData icon) => Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: AppColors.amber.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Icon(icon, color: AppColors.amber, size: 42),
      );

  Widget _statPill(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 6),
          Text(label),
        ]),
      );

  Widget _lives(int lives) => Semantics(
        label: '$lives lives remaining',
        child: Row(
          children: List.generate(
            3,
            (index) => Padding(
              padding: const EdgeInsets.only(left: 3),
              child: Icon(
                index < lives
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: index < lives
                    ? AppColors.coral
                    : Theme.of(context).colorScheme.outline,
              ),
            ),
          ),
        ),
      );
}
