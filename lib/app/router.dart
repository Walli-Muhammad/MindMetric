import 'package:go_router/go_router.dart';

import '../core/widgets/app_scaffold.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/progress/presentation/progress_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/tests/presentation/tests_screen.dart';

/// The root navigation tree, using an indexed shell to preserve each tab.
final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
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
  ],
);
