import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/widgets/shareable_result_card.dart';
import '../application/performance_snapshot_provider.dart';
import '../domain/performance_analytics.dart';

/// Personal-history dashboard for baselines, trends, and records.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        body: SafeArea(
          child: ref.watch(performanceSnapshotProvider).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => _ProgressMessage(
                    icon: Icons.cloud_off_rounded,
                    title: 'Progress is unavailable',
                    message: '$error'),
                data: (data) => _content(context, ref, data),
              ),
        ),
      );

  Widget _content(
      BuildContext context, WidgetRef ref, PerformanceSnapshot snapshot) {
    if (snapshot.sessions.isEmpty) {
      return ListView(
          padding: AppLayout.pagePadding(context, bottom: 36),
          children: [
            const _ProgressHeader(),
            const SizedBox(height: AppSpacing.xl),
            const _ProgressMessage(
                icon: Icons.insights_rounded,
                title: 'Your story starts here',
                message:
                    'Complete a benchmark or Daily Circuit to begin building your personal performance fingerprint.'),
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
                onPressed: () => context.go('/tests'),
                icon: const Icon(Icons.bolt_rounded),
                label: const Text('Browse tests'))
          ]);
    }
    final filter = ref.watch(progressFilterProvider);
    final filtered =
        applyProgressFilter(snapshot.sessions, filter, DateTime.now());
    final ready = snapshot.baselines.values.where((b) => b.confident).length;
    return RefreshIndicator(
      onRefresh: () => ref.refresh(performanceSnapshotProvider.future),
      child: ListView(
          padding: AppLayout.pagePadding(context, bottom: 36),
          children: [
            const _ProgressHeader(),
            const SizedBox(height: AppSpacing.xl),
            Text(snapshot.type.name, style: AppTypography.title),
            const SizedBox(height: 6),
            Text(snapshot.type.explanation),
            const SizedBox(height: AppSpacing.lg),
            _FingerprintCard(snapshot: snapshot),
            const SizedBox(height: AppSpacing.md),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.track_changes_rounded),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Text('Baseline progress',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium)),
                            Text('$ready/${appBenchmarkRegistry.all.length}',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800))
                          ]),
                          const SizedBox(height: 14),
                          ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppRadius.pill),
                              child: LinearProgressIndicator(
                                  minHeight: 10,
                                  value:
                                      ready / appBenchmarkRegistry.all.length))
                        ]))),
            const SizedBox(height: AppSpacing.md),
            _FilterCard(ref: ref, filter: filter),
            const SizedBox(height: AppSpacing.md),
            Row(children: [
              Expanded(
                  child: _StatCard(
                      icon: Icons.event_note_rounded,
                      value: '${snapshot.weeklyActivityCount}',
                      label: 'This week',
                      color: AppColors.tealSoft)),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                  child: _StatCard(
                      icon: Icons.local_fire_department_rounded,
                      value: '${snapshot.currentStreak} days',
                      label: 'Circuit streak',
                      color: AppColors.peach)),
            ]),
            const SizedBox(height: AppSpacing.xl),
            Text('Recent insights',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final insight in generateInsights(snapshot))
              Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Card(
                      child: ListTile(
                          minTileHeight: 70,
                          leading: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                  color: AppColors.amber.withValues(alpha: .2),
                                  borderRadius: BorderRadius.circular(14)),
                              child: const Icon(Icons.lightbulb_rounded,
                                  color: AppColors.amber)),
                          title: Text(insight)))),
            const SizedBox(height: AppSpacing.lg),
            Text('Personal records',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final baseline in snapshot.baselines.values.where((baseline) =>
                baseline.sessionCount > 0 &&
                filtered.any(
                    (session) => session.benchmarkId == baseline.benchmarkId)))
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Card(
                  child: ListTile(
                    minTileHeight: 76,
                    leading: Icon(Icons.emoji_events_rounded,
                        color: Theme.of(context).colorScheme.secondary),
                    title: Text(appBenchmarkRegistry
                            .findById(baseline.benchmarkId)
                            ?.name ??
                        baseline.benchmarkId),
                    subtitle: Text(baseline.confident
                        ? 'Typical ${baseline.recentMedian.toStringAsFixed(1)} · ${_label(baseline.trend.name)}'
                        : 'Building baseline · ${baseline.sessionCount}/5 sessions'),
                    trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('BEST'),
                          Text(baseline.personalBest.toStringAsFixed(1),
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800))
                        ]),
                    onTap: () =>
                        context.push('/progress/${baseline.benchmarkId}'),
                  ),
                ),
              ),
            if (filtered.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No sessions match these filters.',
                      textAlign: TextAlign.center)),
          ]),
    );
  }

  static String _label(String value) =>
      value[0].toUpperCase() + value.substring(1);
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader();
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(15)),
            child: Icon(Icons.trending_up_rounded,
                color: Theme.of(context).colorScheme.tertiary)),
        const SizedBox(width: 12),
        Text('Progress', style: Theme.of(context).textTheme.titleLarge),
      ]);
}

class _FingerprintCard extends StatelessWidget {
  const _FingerprintCard({required this.snapshot});
  final PerformanceSnapshot snapshot;

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text('Performance fingerprint',
                      style: Theme.of(context).textTheme.titleLarge)),
              IconButton.filledTonal(
                  tooltip: 'Share fingerprint',
                  onPressed: () => showShareCard(
                      context,
                      ShareCardData(
                          kind: ShareCardKind.fingerprint,
                          title: 'Performance Fingerprint',
                          headline: snapshot.type.name,
                          metrics: {
                            for (final dimension in PerformanceDimension.values)
                              ProgressScreen._label(dimension.name): snapshot
                                      .fingerprint
                                      .dimensions[dimension]!
                                      .confident
                                  ? snapshot
                                      .fingerprint.dimensions[dimension]!.value
                                      .round()
                                      .toString()
                                  : 'Building'
                          })),
                  icon: const Icon(Icons.share_rounded))
            ]),
            const SizedBox(height: AppSpacing.md),
            for (final dimension in PerformanceDimension.values)
              _DimensionBar(
                  label: ProgressScreen._label(dimension.name),
                  score: snapshot.fingerprint.dimensions[dimension]!),
          ])));
}

class _DimensionBar extends StatelessWidget {
  const _DimensionBar({required this.label, required this.score});
  final String label;
  final DimensionScore score;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: SizedBox(
              height: 42,
              child: Stack(children: [
                Positioned.fill(
                    child: ColoredBox(
                        color: Theme.of(context).colorScheme.surfaceContainer)),
                Positioned.fill(
                    child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                            widthFactor:
                                score.confident ? score.value / 100 : .08,
                            heightFactor: 1,
                            child: ColoredBox(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer)))),
                Positioned.fill(
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(children: [
                          Expanded(
                              child: Text(label,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800))),
                          Text(score.confident
                              ? '${score.value.round()}%'
                              : 'Building')
                        ])))
              ]))));
}

class _FilterCard extends StatelessWidget {
  const _FilterCard({required this.ref, required this.filter});
  final WidgetRef ref;
  final ProgressFilter filter;

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('History range',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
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
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String?>(
              initialValue: filter.benchmarkId,
              decoration: const InputDecoration(
                  labelText: 'Benchmark filter',
                  prefixIcon: Icon(Icons.filter_list_rounded)),
              items: [
                const DropdownMenuItem(
                    value: null, child: Text('All benchmarks')),
                for (final definition in appBenchmarkRegistry.all)
                  DropdownMenuItem(
                      value: definition.id, child: Text(definition.name)),
              ],
              onChanged: (value) =>
                  ref.read(progressFilterProvider.notifier).state =
                      filter.copyWith(
                          benchmarkId: value, clearBenchmark: value == null),
            )
          ])));
}

class _StatCard extends StatelessWidget {
  const _StatCard(
      {required this.icon,
      required this.value,
      required this.label,
      required this.color});
  final IconData icon;
  final String value, label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final background = Theme.of(context).brightness == Brightness.dark
        ? Theme.of(context).colorScheme.surfaceContainerHigh
        : color;
    return Card(
        color: background,
        child: Padding(
            padding: const EdgeInsets.all(18),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 26),
              const SizedBox(height: 16),
              Text(value,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              Text(label)
            ])));
  }
}

class _ProgressMessage extends StatelessWidget {
  const _ProgressMessage(
      {required this.icon, required this.title, required this.message});
  final IconData icon;
  final String title, message;

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 18),
            Text(title,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center)
          ])));
}
