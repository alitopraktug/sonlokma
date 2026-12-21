import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/core/theme/app_theme.dart';
import 'package:sonlokma/core/theme/app_tokens.dart';

void main() {
  for (final b in Brightness.values) {
    group('${b.name} tema', () {
      final t = b == Brightness.light ? AppTheme.light() : AppTheme.dark();

      test('gövde metinleri Inter', () {
        expect(t.textTheme.bodyMedium!.fontFamily, AppFonts.body);
        expect(t.textTheme.labelLarge!.fontFamily, AppFonts.body);
      });

      test('başlıklar Bricolage Grotesque', () {
        for (final s in [t.textTheme.headlineSmall, t.textTheme.titleLarge, t.textTheme.titleMedium]) {
          expect(s!.fontFamily, AppFonts.display);
          expect(s.fontWeight, FontWeight.w700);
        }
      });
    });
  }

  test('pubspec temada kullanılan her font ailesini tanımlar', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final f in [AppFonts.display, AppFonts.body, AppFonts.mono]) {
      expect(pubspec, contains('family: $f'), reason: f);
    }
  });

  testWidgets('font dosyaları uygulamaya paketlenmiş', (t) async {
    final manifest = await rootBundle.loadString('FontManifest.json');
    for (final f in [AppFonts.display, AppFonts.body, AppFonts.mono]) {
      expect(manifest, contains('"family":"$f"'), reason: f);
    }
  });
}
