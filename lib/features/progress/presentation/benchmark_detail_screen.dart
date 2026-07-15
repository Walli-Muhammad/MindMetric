import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/widgets/shareable_result_card.dart';
import '../application/performance_snapshot_provider.dart';
import '../domain/performance_analytics.dart';
import 'performance_chart.dart';

/// Detailed personal history for one benchmark.
class BenchmarkDetailScreen extends ConsumerWidget {
  const BenchmarkDetailScreen({required this.benchmarkId, super.key});
  final String benchmarkId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(
            title: Text(appBenchmarkRegistry.findById(benchmarkId)?.name ??
                'Benchmark')),
        body: ref.watch(performanceSnapshotProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('$error')),
              data: (snapshot) => _content(context, snapshot),
            ),
      );

  Widget _content(BuildContext context, PerformanceSnapshot snapshot) {
    final sessions = snapshot.sessions
        .where((session) =>
            session.benchmarkId == benchmarkId &&
            session.result?.validity == AttemptValidity.valid)
        .toList();
    final baseline = snapshot.baselines[benchmarkId];
    final definition = appBenchmarkRegistry.findById(benchmarkId);
    if (sessions.isEmpty) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No valid completed sessions for this benchmark yet.',
                  textAlign: TextAlign.center)));
    }
    final values = sessions.reversed
        .map((session) => session.result!.primaryMetric.numericValue)
        .toList();
    final metric = sessions.first.result!.primaryMetric;
    String formatted(double? value) => value == null
        ? '-'
        : '${value.toStringAsFixed(metric.precision)} ${metric.unit}';
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text(definition?.description ?? '',
          style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 8),
      Text(benchmarkId == BenchmarkIds.reactionTime
          ? 'Display refresh rate, touch latency, and device hardware can influence absolute reaction measurements.'
          : 'This describes performance in the game activity and is not a medical assessment.'),
      const SizedBox(height: 20),
      PerformanceChart(
          values: values,
          lowerIsBetter: metric.lowerIsBetter,
          personalBest: baseline?.personalBest),
      if (sessions.length == 1)
        const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
                'One session recorded. More sessions are needed for a typical range.')),
      const SizedBox(height: 16),
      _row(
          'Primary metric', '${metric.displayName}: ${formatted(values.last)}'),
      _row('Personal best', formatted(baseline?.personalBest)),
      _row(
          'Recent rolling median',
          baseline?.confident == true
              ? formatted(baseline!.recentMedian)
              : 'Building your baseline'),
      _row(
          'Expected personal range',
          baseline?.confident == true
              ? '${formatted(baseline!.expectedLow)} - ${formatted(baseline.expectedHigh)}'
              : 'Not enough history yet'),
      _row(
          'Variability', baseline?.recentVariability.toStringAsFixed(1) ?? '-'),
      _row('Trend', baseline?.trend.name ?? TrendDirection.insufficient.name),
      _row('Valid sessions', '${baseline?.sessionCount ?? 0}'),
      OutlinedButton.icon(
          onPressed: () => showShareCard(
              context,
              ShareCardData(
                  kind: ShareCardKind.personalBest,
                  title: definition?.name ?? benchmarkId,
                  headline: formatted(baseline?.personalBest),
                  metrics: {
                    'Personal best': metric.displayName,
                    'Valid sessions': '${baseline?.sessionCount ?? 0}'
                  })),
          icon: const Icon(Icons.share_outlined),
          label: const Text('Share personal best')),
      const SizedBox(height: 16),
      Text('Session history', style: Theme.of(context).textTheme.titleLarge),
      for (final session in sessions.take(30))
        ListTile(
            title: Text(formatted(session.result!.primaryMetric.numericValue)),
            subtitle: Text((session.completedAt ?? session.startedAt)
                .toLocal()
                .toString()
                .split('.')
                .first),
            trailing: session.result!.primaryMetric.numericValue ==
                    baseline?.personalBest
                ? const Icon(Icons.star, semanticLabel: 'Personal best')
                : null)
    ]);
  }

  Widget _row(String label, String value) => ListTile(
      title: Text(label),
      trailing: Flexible(child: Text(value, textAlign: TextAlign.end)));
}
