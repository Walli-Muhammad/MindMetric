import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mindmetric/core/widgets/shareable_result_card.dart';
import 'package:mindmetric/features/onboarding/presentation/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('onboarding persists completion', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final router = GoRouter(initialLocation: '/onboarding', routes: [
      GoRoute(
          path: '/onboarding', builder: (_, __) => const OnboardingScreen()),
      GoRoute(path: '/', builder: (_, __) => const Scaffold()),
    ]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start using MindMetric'));
    await tester.pump();
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('onboarding_complete'), isTrue);
  });

  testWidgets('share card renders without optional context', (tester) async {
    const data = ShareCardData(
      kind: ShareCardKind.dailySummary,
      title: 'Daily Circuit',
      headline: '4 activities',
      metrics: {'Score': '320'},
    );
    expect(data.toMap().keys, isNot(contains('context')));
    expect(data.toMap().toString(), isNot(contains('sleep')));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: ShareableResultCard(data: data))));
    expect(find.text('MINDMETRIC'), findsOneWidget);
    expect(find.text('320'), findsOneWidget);
  });
}
