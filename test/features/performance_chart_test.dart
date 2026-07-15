import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/features/progress/presentation/performance_chart.dart';

void main() {
  testWidgets('handles sparse history and explains lower-is-better semantics',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: PerformanceChart(
                values: [250], lowerIsBetter: true, personalBest: 250))));
    expect(tester.getSemantics(find.byType(PerformanceChart)).label,
        contains('Lower values are better'));
    semantics.dispose();
  });

  testWidgets('renders large histories without exposing every point',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PerformanceChart(
                values: List.generate(1000, (index) => index.toDouble()),
                lowerIsBetter: false,
                personalBest: 999))));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
