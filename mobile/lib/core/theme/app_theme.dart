import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// SonLokma teması. Renkler ve ölçüler docs/design/tokens.json → AppPalette / AppSizes.
abstract final class AppTheme {
  static ThemeData light() => _base(Brightness.light);
  static ThemeData dark() => _base(Brightness.dark);

  static ColorScheme scheme(Brightness b) {
    final p = AppPalette.of(b);
    return ColorScheme(
      brightness: b,
      primary: p.brick,
      onPrimary: b == Brightness.light ? p.receipt : p.cream,
      secondary: p.olive,
      onSecondary: p.cream,
      tertiary: p.kraft,
      onTertiary: p.olive,
      error: const Color(0xFFB3261E),
      onError: Colors.white,
      surface: p.cream,
      onSurface: p.olive,
      onSurfaceVariant: p.oliveMuted,
      surfaceContainerLowest: p.receipt,
      surfaceContainerLow: p.receipt,
      surfaceContainer: p.receipt,
      outline: p.oliveMuted,
      outlineVariant: p.kraft,
    );
  }

  static ThemeData _base(Brightness b) {
    final p = AppPalette.of(b);
    final s = scheme(b);
    const radius = BorderRadius.all(Radius.circular(AppSizes.radius));
    const buttonSize = Size.fromHeight(AppSizes.buttonHeight);
    const buttonShape = RoundedRectangleBorder(borderRadius: radius);

    return ThemeData(
      useMaterial3: true,
      colorScheme: s,
      scaffoldBackgroundColor: p.cream,
      appBarTheme: AppBarTheme(backgroundColor: p.cream, foregroundColor: p.olive, elevation: 0),
      cardTheme: CardThemeData(
        color: p.receipt,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: radius),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: radius),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: buttonSize, shape: buttonShape),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: buttonSize, shape: buttonShape),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.receipt,
        indicatorColor: p.kraft,
      ),
    );
  }
}
