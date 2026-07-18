import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/widgets/metric_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../progress/application/performance_snapshot_provider.dart';
import '../../progress/domain/performance_analytics.dart';
import '../application/home_view_model.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(homeViewModelProvider);
    final snapshot = ref.watch(performanceSnapshotProvider);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context, bottom: 36),
          children: [
            const _BrandHeader(),
            const SizedBox(height: AppSpacing.xl),
            Text(model.greeting, style: AppTypography.title),
            const SizedBox(height: 6),
            Text('Build a baseline, one focused session at a time.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.lg),
            const _DailyCircuitCard(),
            const SizedBox(height: AppSpacing.md),
            _MetricsRow(model: model, snapshot: snapshot),
            const SizedBox(height: AppSpacing.lg),
            _FingerprintPreview(snapshot: snapshot),
            const SizedBox(height: AppSpacing.xl),
            const SectionHeader(title: 'Explore your skills'),
            const SizedBox(height: AppSpacing.sm),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final category in model.categories)
                Chip(
                    avatar: const Icon(Icons.bolt_rounded, size: 17),
                    label: Text(category))
            ]),
            const SizedBox(height: AppSpacing.lg),
            Row(children: [
              const Expanded(child: SectionHeader(title: 'Quick starts')),
              TextButton(
                  onPressed: () => context.go('/tests'),
                  child: const Text('See all'))
            ]),
            const SizedBox(height: AppSpacing.sm),
            for (final test in model.featuredTests)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _QuickStartTile(
                    name: test.name,
                    icon: test.name.contains('Reaction')
                        ? Icons.flash_on_rounded
                        : Icons.grid_view_rounded,
                    onTap: () => context.push(test.route)),
              ),
          ],
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.insights_rounded,
                color: Theme.of(context).colorScheme.onPrimary)),
        const SizedBox(width: 12),
        Text('MindMetric',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5)),
      ]);
}

class _DailyCircuitCard extends StatelessWidget {
  const _DailyCircuitCard();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final foreground = dark ? Colors.white : AppColors.ink;
    return Card(
      color: dark
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : AppColors.peach,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                    color: foreground.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(AppRadius.pill)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.today_rounded, size: 16, color: foreground),
                  const SizedBox(width: 6),
                  Text('DAILY CIRCUIT',
                      style: AppTypography.eyebrow.copyWith(color: foreground))
                ])),
            const Spacer(),
            Icon(Icons.auto_awesome_rounded,
                color: foreground.withValues(alpha: .75))
          ]),
          const SizedBox(height: 20),
          Text('A quick tour across\nyour core skills.',
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(color: foreground, fontWeight: FontWeight.w800)),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                  onPressed: () => context.push('/daily-circuit'),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Start Daily Circuit')))
        ]),
      ),
    );
  }
}

class _MetricsRow extends StatelessWidget {
  const _MetricsRow({required this.model, required this.snapshot});
  final HomeViewModel model;
  final AsyncValue<PerformanceSnapshot> snapshot;

  @override
  Widget build(BuildContext context) {
    final streak = snapshot.when(
        data: (data) => data.currentStreak == 0
            ? 'Start today'
            : '${data.currentStreak} day${data.currentStreak == 1 ? '' : 's'}',
        loading: () => model.streak,
        error: (_, __) => model.streak);
    final recent = snapshot.when(
        data: (data) => data.sessions.isEmpty
            ? 'No sessions yet'
            : '${data.weeklyActivityCount} this week',
        loading: () => model.recent,
        error: (_, __) => model.recent);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
            child: MetricCard(
                label: 'Current streak',
                value: streak,
                icon: Icons.local_fire_department_rounded,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF5A352A)
                    : const Color(0xFFF2AD86))),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
            child: MetricCard(
                label: 'Recent activity',
                value: recent,
                icon: Icons.show_chart_rounded,
                backgroundColor: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF244A4D)
                    : AppColors.tealSoft)),
      ]),
    );
  }
}

class _FingerprintPreview extends StatelessWidget {
  const _FingerprintPreview({required this.snapshot});
  final AsyncValue<PerformanceSnapshot> snapshot;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: snapshot.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const Text(
                'Your fingerprint will appear after valid sessions.'),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Text('PERFORMANCE FINGERPRINT',
                      style: AppTypography.eyebrow.copyWith(
                          color: Theme.of(context).colorScheme.primary)),
                  const Spacer(),
                  Icon(Icons.fingerprint_rounded,
                      color: Theme.of(context).colorScheme.primary)
                ]),
                const SizedBox(height: 12),
                Text(data.type.name,
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 6),
                Text(data.type.explanation),
                const SizedBox(height: 18),
                _FingerprintStrip(fingerprint: data.fingerprint),
                const SizedBox(height: 10),
                Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                        onPressed: () => context.go('/progress'),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: const Text('View progress'))),
              ],
            ),
          ),
        ),
      );
}

class _FingerprintStrip extends StatelessWidget {
  const _FingerprintStrip({required this.fingerprint});
  final PerformanceFingerprint fingerprint;

  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.pill),
      child: SizedBox(
          height: 10,
          child: Row(children: [
            for (final entry in [
              (PerformanceDimension.speed, AppColors.teal),
              (PerformanceDimension.focus, AppColors.coral),
              (PerformanceDimension.memory, AppColors.amber),
              (PerformanceDimension.timing, AppColors.blue),
            ])
              Expanded(
                  flex: fingerprint.dimensions[entry.$1]?.confident == true
                      ? fingerprint.dimensions[entry.$1]!.value
                          .round()
                          .clamp(1, 100)
                      : 20,
                  child: ColoredBox(color: entry.$2))
          ])));
}

class _QuickStartTile extends StatelessWidget {
  const _QuickStartTile(
      {required this.name, required this.icon, required this.onTap});
  final String name;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
      child: ListTile(
          minTileHeight: 72,
          leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, color: Theme.of(context).colorScheme.primary)),
          title: Text(name,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          subtitle: const Text('Play a focused session'),
          trailing: const Icon(Icons.arrow_forward_rounded),
          onTap: onTap));
}
