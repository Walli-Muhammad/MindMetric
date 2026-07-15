import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/features/settings/presentation/settings_screen.dart';
import 'package:mindmetric/repositories/settings_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('persists local settings', () async {
    SharedPreferences.setMockInitialValues({});
    final repository =
        SettingsRepository(await SharedPreferences.getInstance());
    await repository.setThemeMode('dark');
    await repository.setSoundEnabled(false);
    await repository.setHapticsEnabled(false);
    await repository.setReducedMotion(true);
    expect(repository.themeMode, 'dark');
    expect(repository.soundEnabled, isFalse);
    expect(repository.hapticsEnabled, isFalse);
    expect(repository.reducedMotion, isTrue);
  });

  testWidgets('requires confirmation before deleting local data',
      (tester) async {
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});
    await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: SettingsScreen())));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Delete all local data'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete all local data'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all local data?'), findsOneWidget);
    expect(find.text('Delete everything'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
