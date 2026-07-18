import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Central Material 3 themes used throughout the app.
abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.teal,
      brightness: brightness,
      surface: dark ? AppColors.night : AppColors.cream,
    ).copyWith(
      primary: dark ? const Color(0xFF8BCBC7) : AppColors.teal,
      secondary: dark ? const Color(0xFFF2A985) : AppColors.coral,
      tertiary: dark ? const Color(0xFF8FC2E2) : AppColors.blue,
      onSurface: dark ? const Color(0xFFF2F5F3) : AppColors.ink,
      surfaceContainerLow: dark ? AppColors.nightSurface : AppColors.paper,
      surfaceContainer:
          dark ? const Color(0xFF20343D) : const Color(0xFFF0ECE3),
      surfaceContainerHigh:
          dark ? const Color(0xFF29414B) : const Color(0xFFE8E3D9),
    );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      visualDensity: VisualDensity.standard,
    );
    final textTheme = base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(
          fontWeight: FontWeight.w800, letterSpacing: -1.2, height: 1.05),
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w800, letterSpacing: -.8, height: 1.1),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w800, letterSpacing: -.5, height: 1.15),
      headlineSmall: base.textTheme.headlineSmall
          ?.copyWith(fontWeight: FontWeight.w700, height: 1.2),
      titleLarge:
          base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium:
          base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.45),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.4),
      labelLarge:
          base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    );
    return base.copyWith(
      scaffoldBackgroundColor: scheme.surface,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
          margin: EdgeInsets.zero,
          color: scheme.surfaceContainerLow,
          elevation: dark ? 0 : 2,
          shadowColor: AppColors.ink.withValues(alpha: .12),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              minimumSize: const Size(48, 54),
              textStyle: textTheme.labelLarge?.copyWith(fontSize: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)))),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 54),
              side: BorderSide(color: scheme.outlineVariant),
              textStyle: textTheme.labelLarge?.copyWith(fontSize: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button)))),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surfaceContainerLow,
          border: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(AppRadius.button)),
          enabledBorder: OutlineInputBorder(
              borderSide: BorderSide(color: scheme.outlineVariant),
              borderRadius: BorderRadius.circular(AppRadius.button)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
      chipTheme: base.chipTheme.copyWith(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.pill)),
          side: BorderSide.none,
          labelStyle: textTheme.labelLarge),
      navigationBarTheme: NavigationBarThemeData(
          height: 72,
          elevation: 0,
          backgroundColor: Colors.transparent,
          indicatorColor: scheme.primaryContainer,
          indicatorShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.button)),
          labelTextStyle: WidgetStateProperty.resolveWith((states) =>
              textTheme.labelMedium?.copyWith(
                  fontWeight: states.contains(WidgetState.selected)
                      ? FontWeight.w800
                      : FontWeight.w600,
                  color: scheme.onSurface))),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
    );
  }
}
