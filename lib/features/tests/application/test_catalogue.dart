import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TestEntry {
  const TestEntry(
      {required this.id,
      required this.name,
      required this.description,
      required this.duration,
      required this.difficulty,
      required this.category,
      required this.icon,
      this.route});
  final String id;
  final String name, description, duration, category;
  final int difficulty;
  final IconData icon;
  final String? route;
  bool get available => route != null;
}

final testCatalogueProvider = Provider<List<TestEntry>>((_) => const [
      TestEntry(
          id: 'reaction_time',
          name: 'Reaction Time',
          description: 'Measure how quickly you respond to a signal.',
          duration: '1 min',
          difficulty: 1,
          category: 'Speed',
          icon: Icons.flash_on,
          route: '/benchmark/reaction-time'),
      TestEntry(
          id: 'sequence_memory',
          name: 'Sequence Memory',
          description: 'Recall an expanding sequence of signals.',
          duration: '2 min',
          difficulty: 2,
          category: 'Memory',
          icon: Icons.grid_3x3,
          route: '/benchmark/sequence-memory'),
      TestEntry(
          id: 'signal_control',
          name: 'Signal Control',
          description: 'Respond only when the signal matches the rule.',
          duration: '2 min',
          difficulty: 2,
          category: 'Control',
          icon: Icons.pan_tool,
          route: '/benchmark/signal-control'),
      TestEntry(
          id: 'rule_switch',
          name: 'Rule Switch',
          description: 'Adapt as the active rule changes.',
          duration: '2 min',
          difficulty: 3,
          category: 'Focus',
          icon: Icons.swap_horiz,
          route: '/benchmark/rule-switch'),
      TestEntry(
          id: 'time_sense',
          name: 'Time Sense',
          description: 'Estimate intervals without a visible clock.',
          duration: '1 min',
          difficulty: 2,
          category: 'Timing',
          icon: Icons.timer,
          route: '/benchmark/time-sense'),
      TestEntry(
          id: 'rhythm_recall',
          name: 'Rhythm Recall',
          description: 'Reproduce a short rhythmic pattern.',
          duration: '2 min',
          difficulty: 2,
          category: 'Timing',
          icon: Icons.music_note,
          route: '/benchmark/rhythm-recall'),
    ]);
