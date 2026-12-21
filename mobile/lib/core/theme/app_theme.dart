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

  /// Gövde Inter; başlıklar ve kart başlıkları Bricolage Grotesque (sıkı harf aralığıyla).
  static TextTheme textTheme(Brightness b) {
    final base = ThemeData(useMaterial3: true, brightness: b, fontFamily: AppFonts.body).textTheme;
    TextStyle display(TextStyle? s, FontWeight w, double spacing) =>
        s!.copyWith(fontFamily: AppFonts.display, fontWeight: w, letterSpacing: spacing);
    return base.copyWith(
      displayLarge: display(base.displayLarge, FontWeight.w800, -1.5),
      displayMedium: display(base.displayMedium, FontWeight.w800, -1.2),
      displaySmall: display(base.displaySmall, FontWeight.w700, -1),
      headlineLarge: display(base.headlineLarge, FontWeight.w700, -0.8),
      headlineMedium: display(base.headlineMedium, FontWeight.w700, -0.6),
      headlineSmall: display(base.headlineSmall, FontWeight.w700, -0.5),
      titleLarge: display(base.titleLarge, FontWeight.w700, -0.4),
      titleMedium: display(base.titleMedium, FontWeight.w700, -0.2),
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
      fontFamily: AppFonts.body,
      textTheme: textTheme(b),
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
