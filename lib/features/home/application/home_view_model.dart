import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeViewModel {
  const HomeViewModel(
      {required this.greeting,
      required this.streak,
      required this.recent,
      required this.categories});
  final String greeting, streak, recent;
  final List<String> categories;
}

final homeViewModelProvider = Provider<HomeViewModel>((_) =>
    const HomeViewModel(
        greeting: 'Ready when you are',
        streak: '3 day streak',
        recent: 'No sessions yet',
        categories: ['Speed', 'Focus', 'Memory']));
