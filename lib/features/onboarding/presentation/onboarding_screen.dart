import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../repositories/settings_repository.dart';

/// First-launch introduction and non-medical product disclaimer.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _pages = [
    (
      Icons.speed,
      'Meet your baseline',
      'Play short activities and compare valid results with your own history.'
    ),
    (
      Icons.fingerprint,
      'See your performance fingerprint',
      'Explore personal patterns across Speed, Focus, Control, Memory, Timing, and Consistency.'
    ),
    (
      Icons.shield_outlined,
      'Performance, not diagnosis',
      'MindMetric is a game-performance tracker. It does not measure IQ, diagnose a condition, or guarantee brain training outcomes.'
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (value) => setState(() => _page = value),
                itemBuilder: (context, index) {
                  final page = _pages[index];
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(page.$1, size: 88),
                        const SizedBox(height: 32),
                        Text(page.$2,
                            style: Theme.of(context).textTheme.headlineMedium,
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        Text(page.$3,
                            style: Theme.of(context).textTheme.bodyLarge,
                            textAlign: TextAlign.center),
                      ],
                    ),
                  );
                },
              ),
            ),
            Semantics(
              label: 'Onboarding page ${_page + 1} of ${_pages.length}',
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                    _pages.length,
                    (index) => Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            index == _page
                                ? Icons.circle
                                : Icons.circle_outlined,
                            size: 12,
                          ),
                        )),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _page == _pages.length - 1
                      ? _complete
                      : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                  child: Text(_page == _pages.length - 1
                      ? 'Start using MindMetric'
                      : 'Continue'),
                ),
              ),
            ),
          ]),
        ),
      );

  Future<void> _complete() async {
    final repository =
        SettingsRepository(await SharedPreferences.getInstance());
    await repository.setOnboardingComplete(true);
    if (mounted) context.go('/');
  }
}
