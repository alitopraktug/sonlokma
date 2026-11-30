import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/core/theme/app_theme.dart';
import 'package:sonlokma/core/theme/app_tokens.dart';

void main() {
  test('light theme uses design palette', () {
    final t = AppTheme.light();
    expect(t.colorScheme.primary, AppPalette.light.brick);
    expect(t.colorScheme.onSurface, AppPalette.light.olive);
    expect(t.scaffoldBackgroundColor, AppPalette.light.cream);
  });

  test('dark theme uses dark palette', () {
    final t = AppTheme.dark();
    expect(t.brightness, Brightness.dark);
    expect(t.colorScheme.primary, AppPalette.dark.brick);
    expect(t.scaffoldBackgroundColor, AppPalette.dark.cream);
  });

  test('buttons are 52px high with 12px radius', () {
    final style = AppTheme.light().filledButtonTheme.style!;
    expect(style.minimumSize!.resolve({})!.height, AppSizes.buttonHeight);
    final shape = style.shape!.resolve({})! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(AppSizes.radius));
  });
}
