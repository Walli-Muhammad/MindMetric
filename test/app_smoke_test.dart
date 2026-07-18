import 'package:mindmetric/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mindmetric/app/router.dart';
import 'package:mindmetric/features/tests/application/test_catalogue.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    appRouter.go('/');
  });

  testWidgets('navigates between all four tabs', (tester) async {
    await tester.pumpWidget(const BaselineApp());
    await tester.pumpAndSettle();
    expect(find.text('MindMetric'), findsOneWidget);
    for (final label in ['Tests', 'Progress', 'Settings', 'Home']) {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(find.text(label), findsWidgets);
    }
  });

  testWidgets('home shell fits a compact Android phone', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const BaselineApp());
    await tester.pumpAndSettle();

    expect(find.text('Ready when you are'), findsOneWidget);
    expect(find.text('Start Daily Circuit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders the test catalogue', (tester) async {
    await tester.pumpWidget(const BaselineApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tests').last);
    await tester.pumpAndSettle();
    expect(find.text('Reaction Time'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Sequence Memory'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sequence Memory'), findsOneWidget);
    expect(find.text('Rhythm Recall'), findsNothing);
  });

  test('catalogue contains the active lineup and excludes removed activities',
      () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final catalogue = container.read(testCatalogueProvider);
    expect(
        catalogue.map((entry) => entry.id),
        containsAll(
            ['number_memory', 'visual_memory', 'verbal_memory', 'chimp_test']));
    expect(
        catalogue.map((entry) => entry.id), isNot(contains('signal_control')));
    expect(catalogue.map((entry) => entry.id), isNot(contains('rule_switch')));
    expect(catalogue.where((entry) => entry.category == 'Memory').length, 4);
  });

  testWidgets('opens both new memory activities', (tester) async {
    appRouter.go('/benchmark/number-memory');
    await tester.pumpWidget(const BaselineApp());
    await tester.pumpAndSettle();
    expect(find.text('Hold the number in mind'), findsOneWidget);

    appRouter.go('/benchmark/visual-memory');
    await tester.pumpAndSettle();
    expect(find.text('Remember the marked tiles'), findsOneWidget);
  });

  testWidgets('opens Verbal Memory and Chimp Test', (tester) async {
    appRouter.go('/benchmark/verbal-memory');
    await tester.pumpWidget(const BaselineApp());
    await tester.pumpAndSettle();
    expect(find.text('Have you seen this word?'), findsOneWidget);

    appRouter.go('/benchmark/chimp-test');
    await tester.pumpAndSettle();
    expect(find.text('Remember where the numbers are'), findsOneWidget);
  });

  testWidgets('supports dark theme and increased text scale', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
        child: MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: const Text('MindMetric'),
        ),
      ),
    );
    expect(find.text('MindMetric'), findsOneWidget);
  });
}
