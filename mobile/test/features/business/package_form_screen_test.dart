import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/business/package_form/presentation/package_form_screen.dart';
import 'package:sonlokma/features/business/package_form/presentation/package_preview_screen.dart';

void main() {
  Future<void> pumpForm(WidgetTester t) async {
    t.view.physicalSize = const Size(800, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: PackageFormScreen())));
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> fillContent(WidgetTester t) async {
    await t.enterText(field('Paket başlığı'), ' Akşam paketi ');
    await tap(t, find.text('Fırın'));
    await t.enterText(field('Genellikle içinde'), 'Ekmek\n\n Simit ');
  }

  testWidgets('eksik içerikle sonraki adıma geçilmez', (t) async {
    await pumpForm(t);
    await tap(t, find.text('Alerjenleri seç'));
    expect(find.text('Paket başlığını gir.'), findsOneWidget);
    expect(find.text('Kategori seç.'), findsOneWidget);
    expect(find.text('Olası alerjenler'), findsNothing);
  });

  testWidgets('adımlar arasında dönünce girilenler korunur', (t) async {
    await pumpForm(t);
    await fillContent(t);
    await tap(t, find.text('Alerjenleri seç'));
    await tap(t, find.text('Gluten'));
    expect(find.text('1 alerjen seçili'), findsOneWidget);
    await tap(t, find.text('Fiyat ve teslime geç'));
    await tap(t, find.text('Alerjenlere dön'));
    expect(find.text('1 alerjen seçili'), findsOneWidget);
    await tap(t, find.text('İçeriğe dön'));
    expect(find.text(' Akşam paketi '), findsOneWidget);
    expect(t.widget<ChoiceChip>(find.byKey(const ValueKey('BAKERY'))).selected, isTrue);
  });

  testWidgets('teslim zamanı seçilmeden önizleme açılmaz, seçilince doğru değerler gider', (t) async {
    await pumpForm(t);
    await fillContent(t);
    await tap(t, find.text('Alerjenleri seç'));
    await tap(t, find.text('Gluten'));
    await tap(t, find.text('Fiyat ve teslime geç'));
    await t.enterText(field('Normal fiyat'), '200');
    await t.enterText(field('Satış fiyatı'), '89,90');
    await t.enterText(field('Paket adedi'), '4');
    await tap(t, find.text('Askıya açık'));
    await tap(t, find.text('Önizle'));
    expect(find.text('Teslim tarihini, başlangıç ve bitiş saatlerini seç.'), findsOneWidget);
    expect(find.byType(PackagePreviewScreen), findsNothing);

    await tap(t, find.text('Tarih seç'));
    await tap(t, find.byTooltip('Next month'));
    await tap(t, find.text('15'));
    await tap(t, find.text('OK'));
    // İlk düğme başlangıç; seçilince metni değişir, kalan tek düğme bitiştir.
    await tap(t, find.text('Saat seç').first);
    await tap(t, find.text('OK'));
    await tap(t, find.text('Saat seç'));
    await tap(t, find.text('OK'));
    await tap(t, find.text('Önizle'));

    final p = t.widget<PackagePreviewScreen>(find.byType(PackagePreviewScreen));
    expect(p.title, 'Akşam paketi');
    expect(p.category.code, 'BAKERY');
    expect(p.contentHints, ['Ekmek', 'Simit']);
    expect(p.allergens.map((a) => a.code), ['GLUTEN']);
    expect([p.originalPrice, p.price, p.quantity], [20000, 8990, 4]);
    expect(p.pickupDate.day, 15);
    expect(p.pickupStart, const TimeOfDay(hour: 18, minute: 0));
    expect(p.pickupEnd, const TimeOfDay(hour: 20, minute: 0));
    expect(p.suspendable, isTrue);
  });
}
