import 'package:flutter/material.dart';

import '../application/benchmark_controller.dart';
import '../domain/benchmark_models.dart';
import '../../core/widgets/shareable_result_card.dart';

/// Shared activity host. The activity child owns gameplay; this widget owns lifecycle chrome.
class BenchmarkRunnerScreen extends StatefulWidget {
  const BenchmarkRunnerScreen({
    required this.controller,
    required this.activity,
    this.onReturn,
    super.key,
  });
  final BenchmarkController controller;
  final Widget Function(BuildContext) activity;
  final VoidCallback? onReturn;
  @override
  State<BenchmarkRunnerScreen> createState() => _BenchmarkRunnerScreenState();
}

class _BenchmarkRunnerScreenState extends State<BenchmarkRunnerScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});
  @override
  Widget build(BuildContext context) {
    final state = widget.controller.state;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.controller.definition.name),
        leading: IconButton(
          tooltip: 'Cancel benchmark',
          icon: const Icon(Icons.close),
          onPressed: state.status == BenchmarkStatus.completed
              ? null
              : () => _confirmCancel(context),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _body(context, state),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, BenchmarkState state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.status != BenchmarkStatus.instructions &&
              state.status != BenchmarkStatus.completed)
            LinearProgressIndicator(value: state.progress),
          const SizedBox(height: 24),
          Expanded(
            child: switch (state.status) {
              BenchmarkStatus.instructions => _instructions(context),
              BenchmarkStatus.ready => _ready(context),
              BenchmarkStatus.countdown => _message('Get ready'),
              BenchmarkStatus.active => widget.activity(context),
              BenchmarkStatus.paused => _message('Paused'),
              BenchmarkStatus.completed =>
                _result(context, state.session?.result),
              BenchmarkStatus.cancelled => _message('Benchmark cancelled'),
              BenchmarkStatus.error => _message(
                  state.errorMessage ?? 'Something went wrong',
                ),
            },
          ),
        ],
      );
  Widget _instructions(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('How it works',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(widget.controller.definition.instructions),
          const Spacer(),
          FilledButton(
            onPressed: () {
              widget.controller.ready();
            },
            child: const Text('I’m ready'),
          ),
        ],
      );
  Widget _ready(BuildContext context) => Center(
        child: FilledButton(
          onPressed: () {
            widget.controller.startCountdown();
            widget.controller.beginActivity();
          },
          child: const Text('Start'),
        ),
      );
  Widget _message(String text) => Center(
        child: Text(
          text,
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
      );
  Widget _result(BuildContext context, BenchmarkResult? result) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Session complete',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          if (result != null) Text(result.summary),
          const Spacer(),
          if (result != null) ...[
            OutlinedButton.icon(
              onPressed: () => showShareCard(
                context,
                ShareCardData(
                  kind: ShareCardKind.benchmarkResult,
                  title: widget.controller.definition.name,
                  headline:
                      '${result.primaryMetric.numericValue.toStringAsFixed(result.primaryMetric.precision)} ${result.primaryMetric.unit}',
                  metrics: {
                    'Game score': result.gameScore.round().toString(),
                    'Consistency': result.consistencyScore.round().toString(),
                  },
                ),
              ),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Share result'),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton(onPressed: () {}, child: const Text('Retry')),
          const SizedBox(height: 12),
          OutlinedButton(
              onPressed: widget.onReturn, child: const Text('Return')),
        ],
      );
  Future<void> _confirmCancel(BuildContext context) async {
    final shouldCancel = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave benchmark?'),
        content: const Text('Your current session will be saved as cancelled.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (shouldCancel == true) widget.controller.cancel();
  }
}
