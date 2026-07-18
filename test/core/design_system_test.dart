import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/core/theme/app_theme.dart';
import 'package:mindmetric/core/theme/design_tokens.dart';
import 'package:mindmetric/core/widgets/benchmark_card.dart';

void main() {
  test('themes use the MindMetric light and dark surfaces', () {
    expect(AppTheme.light.scaffoldBackgroundColor, AppColors.cream);
    expect(AppTheme.dark.scaffoldBackgroundColor, AppColors.night);
    expect(AppTheme.light.useMaterial3, isTrue);
    expect(AppTheme.dark.useMaterial3, isTrue);
  });

  testWidgets('benchmark cards support dark mode and large text',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(1.6)),
        child: Scaffold(
          body: Center(
            child: SizedBox(
              width: 360,
              child: BenchmarkCard(
                name: 'Sequence Memory',
                description: 'Remember an increasingly complex tile pattern.',
                duration: '2–4 min',
                difficulty: 2,
                icon: Icons.grid_view_rounded,
                available: true,
              ),
            ),
          ),
        ),
      ),
    ));

    expect(find.text('Sequence Memory'), findsOneWidget);
    expect(find.text('2–4 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
