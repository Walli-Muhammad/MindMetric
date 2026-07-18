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
import '../application/chimp_test_controller.dart';
import '../domain/chimp_test_logic.dart';

/// Ordered spatial-recall activity inspired by smartphone-native tile play.
class ChimpTestScreen extends StatefulWidget {
  const ChimpTestScreen({super.key});

  @override
  State<ChimpTestScreen> createState() => _ChimpTestScreenState();
}

class _ChimpTestScreenState extends State<ChimpTestScreen> {
  ChimpTestController? _controller;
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
    _controller = ChimpTestController(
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
          Text('Chimp Test'),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: state.phase == ChimpTestPhase.tutorial
              ? _tutorial(controller)
              : state.phase == ChimpTestPhase.completed
                  ? _result(state)
                  : _game(state),
        ),
      ),
    );
  }

  Widget _tutorial(ChimpTestController controller) => Center(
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
                    color: AppColors.blue.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(AppRadius.card),
                  ),
                  child: const Icon(Icons.numbers_rounded,
                      color: AppColors.blue, size: 42),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Remember where the numbers are',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Study the numbered tiles, then tap 1. The remaining labels hide, and you must clear every tile in numerical order. Successful boards add another number; mistakes cost one of three lives.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: controller.start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start with four numbers'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _game(ChimpTestState state) {
    final board = _controller!.board!;
    return Column(children: [
      Row(children: [
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SPAN ${board.numberCount}',
                style: AppTypography.eyebrow
                    .copyWith(color: Theme.of(context).colorScheme.primary)),
            const SizedBox(height: 2),
            Text(_instruction(state),
                style: Theme.of(context).textTheme.titleLarge),
          ]),
        ),
        _lives(state.lives),
      ]),
      const SizedBox(height: AppSpacing.lg),
      Expanded(
        child: LayoutBuilder(builder: (context, constraints) {
          final heightFromWidth = constraints.maxWidth * 7 / 5;
          final height = math.min(constraints.maxHeight, heightFromWidth);
          final width = height * 5 / 7;
          return Center(
            child: SizedBox(
              width: width,
              height: height,
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: ChimpBoard.columns,
                  crossAxisSpacing: 7,
                  mainAxisSpacing: 7,
                ),
                itemCount: ChimpBoard.cellCount,
                itemBuilder: (_, position) => _cell(state, position),
              ),
            ),
          );
        }),
      ),
    ]);
  }

  Widget _cell(ChimpTestState state, int position) {
    final number = _controller!.board!.numberByPosition[position];
    if (number == null || state.clearedNumbers.contains(number)) {
      return const SizedBox.shrink();
    }
    final labelsVisible = state.phase == ChimpTestPhase.memorize;
    final enabled = state.phase == ChimpTestPhase.memorize ||
        state.phase == ChimpTestPhase.recall;
    return Semantics(
      button: enabled,
      label: labelsVisible ? 'Number $number' : 'Hidden number tile',
      child: AnimatedContainer(
        duration:
            _reducedMotion ? Duration.zero : const Duration(milliseconds: 100),
        decoration: BoxDecoration(
          color: labelsVisible
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).brightness == Brightness.dark
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : AppColors.blueSoft,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: labelsVisible
                ? Theme.of(context).colorScheme.primary
                : AppColors.blue.withValues(alpha: .65),
            width: 2,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? () => _controller!.tapPosition(position) : null,
            borderRadius: BorderRadius.circular(13),
            child: Center(
              child: labelsVisible
                  ? FittedBox(
                      child: Text(
                        '$number',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              color: Theme.of(context).colorScheme.onPrimary,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    )
                  : Icon(Icons.circle_outlined,
                      size: 15, color: AppColors.blue.withValues(alpha: .5)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result(ChimpTestState state) {
    final result = state.result!;
    return ListView(children: [
      Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(children: [
            const Icon(Icons.psychology_alt_rounded, size: 52),
            const SizedBox(height: AppSpacing.sm),
            Text('${result.primaryMetric.numericValue.round()} numbers',
                style: Theme.of(context).textTheme.displaySmall,
                textAlign: TextAlign.center),
            const Text('Highest cleared span', textAlign: TextAlign.center),
          ]),
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Card(
        child: Column(children: [
          for (final metric in result.secondaryMetrics)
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

  static String _instruction(ChimpTestState state) {
    if (state.incorrectNumber != null) {
      return 'That tile was ${state.incorrectNumber}';
    }
    return switch (state.phase) {
      ChimpTestPhase.memorize => 'Study the board, then tap 1',
      ChimpTestPhase.recall =>
        'Find ${state.clearedNumbers.length + 1} without the labels',
      ChimpTestPhase.boardComplete => 'Board complete',
      _ => '',
    };
  }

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
