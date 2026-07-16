import 'package:flutter/material.dart';

/// Shared spacing, shape, typography, and motion values.
abstract final class AppColors {
  static const ink = Color(0xFF18313D);
  static const cream = Color(0xFFF7F3EA);
  static const paper = Color(0xFFFFFCF6);
  static const teal = Color(0xFF397F82);
  static const tealSoft = Color(0xFFB9DDD7);
  static const blue = Color(0xFF3979A5);
  static const blueSoft = Color(0xFFC8E0F0);
  static const coral = Color(0xFFE98E67);
  static const peach = Color(0xFFF4C39D);
  static const amber = Color(0xFFE8B85A);
  static const night = Color(0xFF101C22);
  static const nightSurface = Color(0xFF192A32);
}

abstract final class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 40.0;
}

abstract final class AppRadius {
  static const card = 24.0;
  static const hero = 28.0;
  static const button = 16.0;
  static const tile = 20.0;
  static const pill = 999.0;
}

abstract final class AppMotion {
  static const quick = Duration(milliseconds: 180);
  static const standard = Duration(milliseconds: 280);
}

abstract final class AppLayout {
  static EdgeInsets pagePadding(BuildContext context, {double bottom = 32}) {
    final width = MediaQuery.sizeOf(context).width;
    final horizontal = width > 720 ? (width - 680) / 2 : AppSpacing.md;
    return EdgeInsets.fromLTRB(horizontal, AppSpacing.md, horizontal, bottom);
  }
}

abstract final class AppTypography {
  static const title =
      TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -0.8);
  static const eyebrow =
      TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1.1);
}
