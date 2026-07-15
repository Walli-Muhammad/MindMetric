import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme_mode_controller.dart';
import '../core/theme/app_theme.dart';

/// Root widget for MindMetric.
class BaselineApp extends StatelessWidget {
  const BaselineApp({super.key});

  @override
  Widget build(BuildContext context) => const ProviderScope(
        child: _MindMetricApp(),
      );
}

class _MindMetricApp extends ConsumerWidget {
  const _MindMetricApp();

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        title: 'MindMetric',
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ref.watch(themeModeProvider),
        routerConfig: appRouter,
      );
}
