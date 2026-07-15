import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/design_tokens.dart';
import '../../../core/widgets/benchmark_card.dart';
import '../../../core/widgets/section_header.dart';
import '../application/test_catalogue.dart';

class TestsScreen extends ConsumerWidget {
  const TestsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tests = ref.watch(testCatalogueProvider);
    const categories = ['Speed', 'Focus', 'Control', 'Memory', 'Timing'];
    return Scaffold(
        appBar: AppBar(title: const Text('Tests')),
        body: ListView(padding: const EdgeInsets.all(AppSpacing.md), children: [
          Text('Train your attention', style: AppTypography.title),
          const SizedBox(height: 6),
          const Text(
              'Short, focused activities for a clearer personal baseline.'),
          const SizedBox(height: AppSpacing.lg),
          for (final category in categories) ...[
            SectionHeader(title: category),
            const SizedBox(height: AppSpacing.sm),
            for (final test in tests.where((item) => item.category == category))
              Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: BenchmarkCard(
                      name: test.name,
                      description: test.description,
                      duration: test.duration,
                      difficulty: test.difficulty,
                      icon: test.icon,
                      available: test.available,
                      onTap: test.route == null
                          ? null
                          : () => context.push(test.route!))),
            const SizedBox(height: AppSpacing.sm)
          ]
        ]));
  }
}
