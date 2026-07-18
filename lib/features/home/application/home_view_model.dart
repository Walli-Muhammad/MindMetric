import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeViewModel {
  const HomeViewModel(
      {required this.greeting,
      required this.streak,
      required this.recent,
      required this.categories,
      required this.featuredTests});
  final String greeting, streak, recent;
  final List<String> categories;
  final List<HomeTestPreview> featuredTests;
}

class HomeTestPreview {
  const HomeTestPreview({required this.name, required this.route});
  final String name, route;
}

final homeViewModelProvider = Provider<HomeViewModel>((_) =>
    const HomeViewModel(
        greeting: 'Ready when you are',
        streak: '3 day streak',
        recent: 'No sessions yet',
        categories: [
          'Speed',
          'Focus',
          'Memory'
        ],
        featuredTests: [
          HomeTestPreview(
              name: 'Reaction Time', route: '/benchmark/reaction-time'),
          HomeTestPreview(
              name: 'Sequence Memory', route: '/benchmark/sequence-memory'),
          HomeTestPreview(
              name: 'Number Memory', route: '/benchmark/number-memory'),
          HomeTestPreview(
              name: 'Visual Memory', route: '/benchmark/visual-memory'),
          HomeTestPreview(
              name: 'Verbal Memory', route: '/benchmark/verbal-memory'),
          HomeTestPreview(name: 'Chimp Test', route: '/benchmark/chimp-test'),
        ]));
