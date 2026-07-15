import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/features/daily_circuit/presentation/daily_context_sheet.dart';

void main() {
  testWidgets('daily context is optional and avoids causal claims',
      (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: DailyContextSheet())));
    expect(find.text('Skip for today'), findsOneWidget);
    expect(find.text('Save context'), findsOneWidget);
    expect(find.textContaining('not interpreted medically'), findsOneWidget);
  });
}
