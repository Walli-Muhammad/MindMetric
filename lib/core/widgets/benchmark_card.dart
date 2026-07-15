import 'package:flutter/material.dart';

import 'difficulty_indicator.dart';
import '../theme/design_tokens.dart';

/// Reusable catalogue card for a benchmark that is not yet playable.
class BenchmarkCard extends StatelessWidget {
  const BenchmarkCard(
      {required this.name,
      required this.description,
      required this.duration,
      required this.difficulty,
      required this.icon,
      this.available = false,
      this.onTap,
      super.key});
  final String name, description, duration;
  final int difficulty;
  final IconData icon;
  final bool available;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          onTap: available ? onTap : null,
          child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(child: Icon(icon)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(name,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(description),
                      const SizedBox(height: 10),
                      Wrap(spacing: 12, runSpacing: 6, children: [
                        Text(duration),
                        DifficultyIndicator(level: difficulty)
                      ]),
                      const SizedBox(height: 10),
                      Text(
                          available ? 'Available' : 'Coming in the next module',
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                  fontWeight: FontWeight.bold))
                    ]))
              ]))));
}
