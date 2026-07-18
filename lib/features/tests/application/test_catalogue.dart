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
          id: 'number_memory',
          name: 'Number Memory',
          description: 'Recall numbers that gain one digit each round.',
          duration: '2 min',
          difficulty: 2,
          category: 'Memory',
          icon: Icons.pin_rounded,
          route: '/benchmark/number-memory'),
      TestEntry(
          id: 'visual_memory',
          name: 'Visual Memory',
          description: 'Find briefly marked tiles on a growing board.',
          duration: '2 min',
          difficulty: 2,
          category: 'Memory',
          icon: Icons.window_rounded,
          route: '/benchmark/visual-memory'),
      TestEntry(
          id: 'verbal_memory',
          name: 'Verbal Memory',
          description: 'Track which words have appeared in this session.',
          duration: '1 min',
          difficulty: 2,
          category: 'Memory',
          icon: Icons.menu_book_rounded,
          route: '/benchmark/verbal-memory'),
      TestEntry(
          id: 'chimp_test',
          name: 'Chimp Test',
          description: 'Recall numbered positions and clear them in order.',
          duration: '2 min',
          difficulty: 3,
          category: 'Focus',
          icon: Icons.numbers_rounded,
          route: '/benchmark/chimp-test'),
      TestEntry(
          id: 'time_sense',
          name: 'Time Sense',
          description: 'Hear a hidden interval and estimate its duration.',
          duration: '1 min',
          difficulty: 2,
          category: 'Timing',
          icon: Icons.timer,
          route: '/benchmark/time-sense'),
    ]);
