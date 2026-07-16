import 'package:flutter/material.dart';

import 'difficulty_indicator.dart';
import '../theme/design_tokens.dart';

/// Reusable catalogue card for available and upcoming benchmarks.
class BenchmarkCard extends StatelessWidget {
  const BenchmarkCard(
      {required this.name,
      required this.description,
      required this.duration,
      required this.difficulty,
      required this.icon,
      this.accentColor,
      this.available = false,
      this.onTap,
      super.key});
  final String name, description, duration;
  final int difficulty;
  final IconData icon;
  final Color? accentColor;
  final bool available;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final accent = accentColor ?? Theme.of(context).colorScheme.primary;
    return Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: available ? onTap : null,
            child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(children: [
                  Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                          color: accent.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(18)),
                      child: Icon(icon, color: accent, size: 28)),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(name,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(description,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 10),
                        Wrap(spacing: 10, runSpacing: 8, children: [
                          _MetaPill(icon: Icons.schedule, label: duration),
                          DifficultyIndicator(level: difficulty),
                        ]),
                      ])),
                  const SizedBox(width: 8),
                  Icon(
                      available
                          ? Icons.arrow_forward_rounded
                          : Icons.lock_outline_rounded,
                      color: available
                          ? accent
                          : Theme.of(context).colorScheme.outline),
                ]))));
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall)
      ]));
}
