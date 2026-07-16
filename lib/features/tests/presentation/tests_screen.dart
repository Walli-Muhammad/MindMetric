import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/widgets/benchmark_card.dart';
import '../application/test_catalogue.dart';

class TestsScreen extends ConsumerWidget {
  const TestsScreen({super.key});

  static const _categories = [
    ('Speed', Icons.flash_on_rounded, AppColors.coral),
    ('Focus', Icons.center_focus_strong_rounded, AppColors.blue),
    ('Control', Icons.ads_click_rounded, AppColors.teal),
    ('Memory', Icons.grid_view_rounded, AppColors.amber),
    ('Timing', Icons.timer_rounded, AppColors.blue),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tests = ref.watch(testCatalogueProvider);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: AppLayout.pagePadding(context, bottom: 36),
          children: [
            Row(children: [
              Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(15)),
                  child: Icon(Icons.bolt_rounded,
                      color: Theme.of(context).colorScheme.primary)),
              const SizedBox(width: 12),
              Text('Tests', style: Theme.of(context).textTheme.titleLarge)
            ]),
            const SizedBox(height: AppSpacing.xl),
            Text('Choose your challenge', style: AppTypography.title),
            const SizedBox(height: 6),
            Text('Short sessions. Clear feedback. Your own baseline.',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: AppSpacing.xl),
            for (final category in _categories) ...[
              _CategoryHeader(
                  title: category.$1, icon: category.$2, color: category.$3),
              const SizedBox(height: AppSpacing.sm),
              for (final test
                  in tests.where((item) => item.category == category.$1))
                Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: BenchmarkCard(
                        name: test.name,
                        description: test.description,
                        duration: test.duration,
                        difficulty: test.difficulty,
                        icon: test.icon,
                        accentColor: category.$3,
                        available: test.available,
                        onTap: test.route == null
                            ? null
                            : () => context.push(test.route!))),
              const SizedBox(height: AppSpacing.sm),
            ]
          ],
        ),
      ),
    );
  }
}

class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader(
      {required this.title, required this.icon, required this.color});
  final String title;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
                color: color.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 18, color: color)),
        const SizedBox(width: 10),
        Text(title,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w800)),
      ]);
}
