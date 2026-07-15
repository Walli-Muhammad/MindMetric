import 'package:flutter/material.dart';

/// Shared spacing, shape, typography, and motion values.
abstract final class AppSpacing {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

abstract final class AppRadius {
  static const card = 20.0;
  static const button = 14.0;
  static const pill = 999.0;
}

abstract final class AppMotion {
  static const quick = Duration(milliseconds: 180);
  static const standard = Duration(milliseconds: 280);
}

abstract final class AppTypography {
  static const title =
      TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.5);
  static const eyebrow =
      TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.1);
}
