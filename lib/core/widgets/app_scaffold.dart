import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Shared shell for the four primary areas of the app.
class AppScaffold extends StatelessWidget {
  const AppScaffold({required this.navigationShell, super.key});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: navigationShell,
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Material(
            elevation: 8,
            shadowColor:
                Theme.of(context).colorScheme.shadow.withValues(alpha: .18),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: navigationShell.goBranch,
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.home_rounded), label: 'Home'),
                NavigationDestination(
                    icon: Icon(Icons.bolt_rounded), label: 'Tests'),
                NavigationDestination(
                    icon: Icon(Icons.trending_up_rounded), label: 'Progress'),
                NavigationDestination(
                    icon: Icon(Icons.tune_rounded), label: 'Settings'),
              ],
            ),
          ),
        ),
      );
}
