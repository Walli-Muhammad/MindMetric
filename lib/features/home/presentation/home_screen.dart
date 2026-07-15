import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/metric_card.dart';
import '../../../core/widgets/section_header.dart';
import '../../progress/application/performance_snapshot_provider.dart';
import '../application/home_view_model.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final model = ref.watch(homeViewModelProvider);
    return Scaffold(
        appBar: AppBar(title: const Text('MindMetric')),
        body: ListView(padding: const EdgeInsets.all(AppSpacing.md), children: [
          Text(model.greeting, style: AppTypography.title),
          const SizedBox(height: 6),
          Text('Build a baseline, one focused session at a time.',
              style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: AppSpacing.lg),
          Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('DAILY CIRCUIT', style: AppTypography.eyebrow),
                        const SizedBox(height: 8),
                        Text('A quick tour across your core skills.',
                            style: Theme.of(context)
                                .textTheme
                                .headlineSmall
                                ?.copyWith(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        PrimaryButton(
                            label: 'Start Daily Circuit',
                            onPressed: () => context.push('/daily-circuit'))
                      ]))),
          const SizedBox(height: AppSpacing.lg),
          Row(children: [
            Expanded(
                child: MetricCard(
                    label: 'Current streak',
                    value: model.streak,
                    icon: Icons.local_fire_department)),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
                child: MetricCard(
                    label: 'Recent performance',
                    value: model.recent,
                    icon: Icons.insights))
          ]),
          const SizedBox(height: AppSpacing.lg),
          _FingerprintPreview(snapshot: ref.watch(performanceSnapshotProvider)),
          const SizedBox(height: AppSpacing.lg),
          SectionHeader(title: 'Test categories'),
          const SizedBox(height: AppSpacing.sm),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final category in model.categories)
              Chip(
                  avatar: const Icon(Icons.bolt, size: 18),
                  label: Text(category))
          ]),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Featured benchmarks'),
          const SizedBox(height: AppSpacing.sm),
          for (final test in model.featuredTests)
            Card(
              child: ListTile(
                title: Text(test.name),
                trailing: const Icon(Icons.arrow_forward),
                onTap: () => context.push(test.route),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          SecondaryButton(
              label: 'Browse Tests', onPressed: () => context.go('/tests')),
        ]));
  }
}

class _FingerprintPreview extends StatelessWidget {
  const _FingerprintPreview({required this.snapshot});
  final AsyncValue<PerformanceSnapshot> snapshot;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: snapshot.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const Text(
                'Your fingerprint will appear after valid sessions.'),
            data: (data) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('PERFORMANCE FINGERPRINT', style: AppTypography.eyebrow),
                const SizedBox(height: 8),
                Text(data.type.name,
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(data.type.explanation),
                TextButton(
                    onPressed: () => context.go('/progress'),
                    child: const Text('View progress')),
              ],
            ),
          ),
        ),
      );
}
