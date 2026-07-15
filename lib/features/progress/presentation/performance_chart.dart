import 'dart:math' as math;

import 'package:flutter/material.dart';

class PerformanceChart extends StatelessWidget {
  const PerformanceChart(
      {required this.values,
      required this.lowerIsBetter,
      this.personalBest,
      super.key});
  final List<double> values;
  final bool lowerIsBetter;
  final double? personalBest;
  @override
  Widget build(BuildContext context) {
    if (values.isEmpty) {
      return const SizedBox(
          height: 180, child: Center(child: Text('No history in this range')));
    }
    final sampled = values.length <= 100
        ? values
        : [
            for (var i = 0;
                i < values.length;
                i += (values.length / 100).ceil())
              values[i]
          ];
    final label =
        'Performance history with ${values.length} sessions. ${lowerIsBetter ? 'Lower values are better.' : 'Higher values are better.'} Personal best ${personalBest?.toStringAsFixed(1) ?? 'not available'}.';
    return Semantics(
        label: label,
        image: true,
        child: SizedBox(
            height: 200,
            child: CustomPaint(
                painter: _PerformanceChartPainter(
                    values: sampled,
                    color: Theme.of(context).colorScheme.primary,
                    labelColor: Theme.of(context).colorScheme.onSurfaceVariant,
                    best: personalBest))));
  }
}

class _PerformanceChartPainter extends CustomPainter {
  _PerformanceChartPainter(
      {required this.values,
      required this.color,
      required this.labelColor,
      this.best});
  final List<double> values;
  final Color color, labelColor;
  final double? best;
  @override
  void paint(Canvas canvas, Size size) {
    final dataMax = math.max(values.reduce(math.max), best ?? values.first);
    final dataMin = math.min(values.reduce(math.min), best ?? values.first);
    final dataRange = math.max(dataMax - dataMin, dataMax.abs() * .05 + 1);
    final maxValue = dataMax + dataRange * .12;
    final minValue = dataMin - dataRange * .12;
    final range = maxValue - minValue;
    final axis = Paint()
      ..color = color.withValues(alpha: .25)
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(0, size.height - 1), Offset(size.width, size.height - 1), axis);
    canvas.drawLine(const Offset(0, 0), Offset(0, size.height), axis);
    Offset point(int i, double value) => Offset(
        values.length == 1
            ? size.width / 2
            : i * size.width / (values.length - 1),
        size.height - ((value - minValue) / range * (size.height - 28)) - 14);
    final path = Path()
      ..moveTo(point(0, values.first).dx, point(0, values.first).dy);
    for (var i = 1; i < values.length; i++) {
      final p = point(i, values[i]);
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round);
    if (best != null) {
      final y = point(0, best!).dy;
      canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          Paint()
            ..color = Colors.amber
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke);
    }
    _label(canvas, dataMax.toStringAsFixed(1), const Offset(6, 2));
    _label(canvas, dataMin.toStringAsFixed(1), Offset(6, size.height - 18));
  }

  void _label(Canvas canvas, String text, Offset offset) {
    final painter = TextPainter(
        text: TextSpan(
            text: text, style: TextStyle(color: labelColor, fontSize: 11)),
        textDirection: TextDirection.ltr)
      ..layout();
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _PerformanceChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.labelColor != labelColor ||
      oldDelegate.best != best;
}
