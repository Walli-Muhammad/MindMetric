import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/widgets/app_scaffold.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/number_memory/presentation/number_memory_screen.dart';
import '../features/daily_circuit/presentation/daily_circuit_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/progress/presentation/benchmark_detail_screen.dart';
import '../features/reaction_time/presentation/reaction_time_screen.dart';
import '../features/rule_switch/presentation/rule_switch_screen.dart';
import '../features/sequence_memory/presentation/sequence_memory_screen.dart';
import '../features/signal_control/presentation/signal_control_screen.dart';
import '../features/time_sense/presentation/time_sense_screen.dart';
import '../features/visual_memory/presentation/visual_memory_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/tests/presentation/tests_screen.dart';

/// The root navigation tree, using an indexed shell to preserve each tab.
final appRouter = GoRouter(
  initialLocation: '/',
  redirect: (_, state) async {
    final preferences = await SharedPreferences.getInstance();
    final complete = preferences.getBool('onboarding_complete') ?? false;
    final isOnboarding = state.matchedLocation == '/onboarding';
    if (!complete && !isOnboarding) return '/onboarding';
    if (complete && isOnboarding) return '/';
    return null;
  },
  routes: [
    GoRoute(path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
    StatefulShellRoute.indexedStack(
      builder: (_, __, shell) => AppScaffold(navigationShell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/', builder: (_, __) => const HomeScreen())
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/tests', builder: (_, __) => const TestsScreen())
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/progress', builder: (_, __) => const ProgressScreen())
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/settings', builder: (_, __) => const SettingsScreen())
        ]),
      ],
    ),
    GoRoute(
        path: '/progress/:benchmarkId',
        builder: (_, state) => BenchmarkDetailScreen(
            benchmarkId: state.pathParameters['benchmarkId']!)),
    GoRoute(
        path: '/daily-circuit', builder: (_, __) => const DailyCircuitScreen()),
    GoRoute(
        path: '/benchmark/reaction-time',
        builder: (_, __) => const ReactionTimeScreen()),
    GoRoute(
        path: '/benchmark/sequence-memory',
        builder: (_, __) => const SequenceMemoryScreen()),
    GoRoute(
        path: '/benchmark/number-memory',
        builder: (_, __) => const NumberMemoryScreen()),
    GoRoute(
        path: '/benchmark/visual-memory',
        builder: (_, __) => const VisualMemoryScreen()),
    GoRoute(
        path: '/benchmark/signal-control',
        builder: (_, __) => const SignalControlScreen()),
    GoRoute(
        path: '/benchmark/rule-switch',
        builder: (_, __) => const RuleSwitchScreen()),
    GoRoute(
        path: '/benchmark/time-sense',
        builder: (_, __) => const TimeSenseScreen()),
  ],
);
