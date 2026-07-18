import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../database/local_database.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';
import '../application/number_memory_controller.dart';

/// Progressive exact-recall activity for increasingly long numbers.
class NumberMemoryScreen extends StatefulWidget {
  const NumberMemoryScreen({super.key});

  @override
  State<NumberMemoryScreen> createState() => _NumberMemoryScreenState();
}

class _NumberMemoryScreenState extends State<NumberMemoryScreen> {
  final _answerController = TextEditingController();
  final _answerFocus = FocusNode();
  NumberMemoryController? _controller;
  NumberMemoryPhase? _previousPhase;
  String? _inputError;

  @override
  void initState() {
    super.initState();
    final seed = DateTime.now().millisecondsSinceEpoch;
    _controller = NumberMemoryController(
      clock: ProductionBenchmarkClock(),
      random: RandomSeeded(seed),
      repository: SqliteBenchmarkRepository(LocalDatabase()),
      idGenerator: const UuidBenchmarkSessionIdGenerator(),
      seed: seed,
    )..addListener(_changed);
  }

  void _changed() {
    if (!mounted) return;
    final phase = _controller!.state.phase;
    if (phase == NumberMemoryPhase.input && _previousPhase != phase) {
      _answerController.clear();
      _inputError = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _answerFocus.requestFocus();
      });
    }
    _previousPhase = phase;
    setState(() {});
  }

  @override
  void dispose() {
    _answerController.dispose();
    _answerFocus.dispose();
    _controller?.removeListener(_changed);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller!;
    final state = controller.state;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Column(mainAxisSize: MainAxisSize.min, children: [
          Text('MindMetric', style: TextStyle(fontSize: 12, letterSpacing: 1)),
          Text('Number Memory'),
        ]),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: switch (state.phase) {
            NumberMemoryPhase.tutorial => _tutorial(controller),
            NumberMemoryPhase.reveal => _reveal(state),
            NumberMemoryPhase.input => _input(state),
            NumberMemoryPhase.levelComplete => _levelComplete(state),
            NumberMemoryPhase.completed => _result(state),
          },
        ),
      ),
    );
  }

  Widget _tutorial(NumberMemoryController controller) => Center(
        child: Card(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _featureIcon(Icons.pin_rounded, AppColors.coral),
                const SizedBox(height: AppSpacing.lg),
                Text('Hold the number in mind',
                    style: Theme.of(context).textTheme.headlineSmall,
                    textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'A number appears briefly, then disappears. Enter it exactly to advance. Each level adds one digit and the first incorrect answer ends the session.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.lg),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: controller.start,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Start with one digit'),
                  ),
                ),
              ]),
            ),
          ),
        ),
      );

  Widget _reveal(NumberMemoryState state) => Column(children: [
        _levelHeader(state.level, 'Remember this number'),
        const Spacer(),
        Semantics(
          liveRegion: true,
          label: 'Number to remember: ${_controller!.round!.value}',
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _controller!.round!.value,
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    fontSize: 72,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 5,
                    color: Theme.of(context).colorScheme.primary,
                  ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: LinearProgressIndicator(
            minHeight: 8,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
        ),
        const Spacer(),
        Text('It will disappear automatically',
            style: Theme.of(context).textTheme.bodyMedium),
      ]);

  Widget _input(NumberMemoryState state) => Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _levelHeader(state.level, 'What was the number?'),
              const SizedBox(height: AppSpacing.xl),
              TextField(
                controller: _answerController,
                focusNode: _answerFocus,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 3,
                    ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Your answer',
                  hintText: 'Enter the digits you remember',
                  errorText: _inputError,
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submit,
                  child: const Text('Submit answer'),
                ),
              ),
            ]),
          ),
        ),
      );

  Widget _levelComplete(NumberMemoryState state) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _featureIcon(
            state.expectedAnswer == null
                ? Icons.check_rounded
                : Icons.hourglass_top_rounded,
            state.expectedAnswer == null ? AppColors.teal : AppColors.coral,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(state.expectedAnswer == null ? 'Locked in' : 'Checking answer',
              style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(state.expectedAnswer == null
              ? 'Preparing level ${state.level + 1}'
              : 'Preparing your result'),
        ]),
      );

  Widget _result(NumberMemoryState state) {
    final result = state.result!;
    return ListView(children: [
      Card(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(children: [
            const Icon(Icons.workspace_premium_rounded, size: 52),
            const SizedBox(height: AppSpacing.sm),
            Text('${result.primaryMetric.numericValue.round()} digits',
                style: Theme.of(context).textTheme.displaySmall,
                textAlign: TextAlign.center),
            const Text('Longest number recalled', textAlign: TextAlign.center),
          ]),
        ),
      ),
      if (state.expectedAnswer != null) ...[
        const SizedBox(height: AppSpacing.md),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(children: [
              Text('Last round', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: AppSpacing.md),
              _answerComparison('Number', state.expectedAnswer!),
              const SizedBox(height: AppSpacing.sm),
              _answerComparison('Your answer', state.submittedAnswer ?? '—'),
            ]),
          ),
        ),
      ],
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

  void _submit() {
    if (!_controller!.submit(_answerController.text)) {
      setState(() => _inputError = 'Enter the number before submitting');
    }
  }

  Widget _levelHeader(int level, String instruction) => Column(children: [
        Text('LEVEL $level',
            style: AppTypography.eyebrow
                .copyWith(color: Theme.of(context).colorScheme.primary)),
        const SizedBox(height: AppSpacing.xs),
        Text(instruction,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center),
      ]);

  Widget _answerComparison(String label, String value) => Row(children: [
        Expanded(child: Text(label)),
        Flexible(
          child: Text(value,
              textAlign: TextAlign.end,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800)),
        ),
      ]);

  Widget _featureIcon(IconData icon, Color accent) => Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .16),
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Icon(icon, color: accent, size: 42),
      );
}
