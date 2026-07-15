import 'package:flutter/material.dart';

/// Visual difficulty indicator that also exposes a text label.
class DifficultyIndicator extends StatelessWidget {
  const DifficultyIndicator({required this.level, super.key});
  final int level;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 3; i++)
          Padding(
              padding: const EdgeInsets.only(right: 3),
              child: Icon(Icons.circle,
                  size: 8,
                  color: i <= level
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant)),
        const SizedBox(width: 4),
        Text(level == 1
            ? 'Easy'
            : level == 2
                ? 'Medium'
                : 'Challenging')
      ]);
}
