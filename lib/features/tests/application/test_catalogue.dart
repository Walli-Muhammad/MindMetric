import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TestEntry {
  const TestEntry(
      {required this.name,
      required this.description,
      required this.duration,
      required this.difficulty,
      required this.category,
      required this.icon});
  final String name, description, duration, category;
  final int difficulty;
  final IconData icon;
}

final testCatalogueProvider = Provider<List<TestEntry>>((_) => const [
      TestEntry(
          name: 'Reaction Time',
          description: 'Measure how quickly you respond to a signal.',
          duration: '1 min',
          difficulty: 1,
          category: 'Speed',
          icon: Icons.flash_on),
      TestEntry(
          name: 'Sequence Memory',
          description: 'Recall an expanding sequence of signals.',
          duration: '2 min',
          difficulty: 2,
          category: 'Memory',
          icon: Icons.grid_3x3),
      TestEntry(
          name: 'Signal Control',
          description: 'Respond only when the signal matches the rule.',
          duration: '2 min',
          difficulty: 2,
          category: 'Control',
          icon: Icons.pan_tool),
      TestEntry(
          name: 'Rule Switch',
          description: 'Adapt as the active rule changes.',
          duration: '2 min',
          difficulty: 3,
          category: 'Focus',
          icon: Icons.swap_horiz),
      TestEntry(
          name: 'Time Sense',
          description: 'Estimate intervals without a visible clock.',
          duration: '1 min',
          difficulty: 2,
          category: 'Timing',
          icon: Icons.timer),
      TestEntry(
          name: 'Rhythm Recall',
          description: 'Reproduce a short rhythmic pattern.',
          duration: '2 min',
          difficulty: 2,
          category: 'Timing',
          icon: Icons.music_note),
    ]);
