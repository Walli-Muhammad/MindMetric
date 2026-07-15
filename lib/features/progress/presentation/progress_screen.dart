import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../core/widgets/shareable_result_card.dart';
import '../application/performance_snapshot_provider.dart';
import '../domain/performance_analytics.dart';

/// Personal-history dashboard for baselines, trends, and records.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Progress')),
        body: ref.watch(performanceSnapshotProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) =>
                  Center(child: Text('Unable to load progress: $error')),
              data: (data) => _content(context, ref, data),
            ),
      );

  Widget _content(
      BuildContext context, WidgetRef ref, PerformanceSnapshot snapshot) {
    if (snapshot.sessions.isEmpty) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
            'No completed sessions yet. Finish a benchmark or Daily Circuit to begin building your personal baseline.',
            textAlign: TextAlign.center),
      ));
    }
    final filter = ref.watch(progressFilterProvider);
    final filtered =
        applyProgressFilter(snapshot.sessions, filter, DateTime.now());
    final ready = snapshot.baselines.values.where((b) => b.confident).length;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(performanceSnapshotProvider.future),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text(snapshot.type.name,
            style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(snapshot.type.explanation),
        const SizedBox(height: 16),
        Card(
            child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('Performance Fingerprint',
                      style: Theme.of(context).textTheme.titleLarge)),
              IconButton(
                  tooltip: 'Share fingerprint',
                  onPressed: () => showShareCard(
                      context,
                      ShareCardData(
                          kind: ShareCardKind.fingerprint,
                          title: 'Performance Fingerprint',
                          headline: snapshot.type.name,
                          metrics: {
                            for (final dimension in PerformanceDimension.values)
                              _label(dimension.name): snapshot.fingerprint
                                      .dimensions[dimension]!.confident
                                  ? snapshot
                                      .fingerprint.dimensions[dimension]!.value
                                      .round()
                                      .toString()
                                  : 'Building'
                          })),
                  icon: const Icon(Icons.share_outlined)),
            ]),
            for (final dimension in PerformanceDimension.values)
              _dimension(snapshot.fingerprint.dimensions[dimension]!),
          ]),
        )),
        const SizedBox(height: 16),
        Text(
            'Baseline progress: $ready of ${appBenchmarkRegistry.all.length} activities ready'),
        LinearProgressIndicator(value: ready / appBenchmarkRegistry.all.length),
        const SizedBox(height: 16),
        _filters(ref, filter),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
              child: _stat(context, 'Weekly activities',
                  '${snapshot.weeklyActivityCount}')),
          const SizedBox(width: 12),
          Expanded(
              child: _stat(context, 'Daily Circuit streak',
                  '${snapshot.currentStreak} days')),
        ]),
        const SizedBox(height: 20),
        Text('Recent insights', style: Theme.of(context).textTheme.titleLarge),
        for (final insight in generateInsights(snapshot))
          ListTile(
              leading: const Icon(Icons.lightbulb_outline),
              title: Text(insight)),
        Text('Personal records', style: Theme.of(context).textTheme.titleLarge),
        for (final baseline in snapshot.baselines.values.where((baseline) =>
            baseline.sessionCount > 0 &&
            filtered
                .any((session) => session.benchmarkId == baseline.benchmarkId)))
          ListTile(
            title: Text(
                appBenchmarkRegistry.findById(baseline.benchmarkId)?.name ??
                    baseline.benchmarkId),
            subtitle: Text(baseline.confident
                ? 'Typical ${baseline.recentMedian.toStringAsFixed(1)} - ${baseline.trend.name}'
                : 'Building your baseline - ${baseline.sessionCount}/5 sessions'),
            trailing: Text('Best ${baseline.personalBest.toStringAsFixed(1)}'),
            onTap: () => context.push('/progress/${baseline.benchmarkId}'),
          ),
        if (filtered.isEmpty)
          const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No sessions match these filters.',
                  textAlign: TextAlign.center)),
      ]),
    );
  }

  Widget _filters(WidgetRef ref, ProgressFilter filter) => Column(children: [
        Wrap(spacing: 8, children: [
          for (final range in ProgressRange.values)
            ChoiceChip(
                label: Text(switch (range) {
                  ProgressRange.sevenDays => '7 days',
                  ProgressRange.thirtyDays => '30 days',
                  ProgressRange.allTime => 'All time'
                }),
                selected: filter.range == range,
                onSelected: (_) => ref
                    .read(progressFilterProvider.notifier)
                    .state = filter.copyWith(range: range)),
        ]),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: filter.benchmarkId,
          decoration: const InputDecoration(labelText: 'Benchmark filter'),
          items: [
            const DropdownMenuItem(value: null, child: Text('All benchmarks')),
            for (final definition in appBenchmarkRegistry.all)
              DropdownMenuItem(
                  value: definition.id, child: Text(definition.name)),
          ],
          onChanged: (value) =>
              ref.read(progressFilterProvider.notifier).state = filter.copyWith(
                  benchmarkId: value, clearBenchmark: value == null),
        ),
      ]);

  Widget _dimension(DimensionScore score) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(width: 92, child: Text(_label(score.dimension.name))),
          Expanded(
              child: LinearProgressIndicator(
                  value: score.confident ? score.value / 100 : 0)),
          const SizedBox(width: 10),
          Text(score.confident ? score.value.round().toString() : '-'),
        ]),
      );

  Widget _stat(BuildContext context, String label, String value) => Card(
      child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Text(value, style: Theme.of(context).textTheme.titleLarge),
            Text(label, textAlign: TextAlign.center)
          ])));

  static String _label(String value) =>
      value[0].toUpperCase() + value.substring(1);
}
