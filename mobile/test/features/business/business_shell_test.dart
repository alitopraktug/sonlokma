import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sonlokma/core/theme/app_theme.dart';
import 'package:sonlokma/core/theme/app_tokens.dart';
import 'package:sonlokma/features/business/navigation/business_destination.dart';
import 'package:sonlokma/features/business/navigation/business_routes.dart';

void main() {
  Future<GoRouter> mount(
    WidgetTester tester, {
    String location = '/business',
    bool dark = false,
  }) async {
    final router = GoRouter(
      initialLocation: location,
      routes: [businessShellRoute()],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      theme: dark ? AppTheme.dark() : AppTheme.light(),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('dashboard opens the package form without fake data', (tester) async {
    final router = await mount(tester);
    expect(find.text('Paket bilgileri henüz kullanılabilir değil'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Paket oluştur'),
    );
    expect(button.onPressed, isNotNull);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppPalette.light.cream);
    await tester.tap(find.text('Paket oluştur'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, businessPackageCreatePath);
    expect(find.text('Paket başlığı'), findsOneWidget);
  });

  testWidgets('required fields block progression', (tester) async {
    await mount(tester, location: businessPackageCreatePath);
    await tester.ensureVisible(find.text('Alerjenleri seç'));
    await tester.tap(find.text('Alerjenleri seç'));
    await tester.pumpAndSettle();
    expect(find.text('Paket başlığını gir.'), findsOneWidget);
    expect(find.text('Kategori seç.'), findsOneWidget);
  });

  testWidgets('keeps the draft across steps and business tabs', (tester) async {
    await mount(tester, location: businessPackageCreatePath);
    await tester.enterText(find.byType(TextFormField).first, 'Sürpriz paket');
    await tester.tap(find.text('Fırın'));
    await tester.ensureVisible(find.text('Alerjenleri seç'));
    await tester.tap(find.text('Alerjenleri seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gluten'));
    await tester.tap(find.widgetWithText(NavigationDestination, 'Siparişler'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Paketler'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Paketler'));
    await tester.pumpAndSettle();
    expect(find.text('1 alerjen seçili'), findsOneWidget);
    await tester.ensureVisible(find.text('İçeriğe dön'));
    await tester.tap(find.text('İçeriğe dön'));
    await tester.pumpAndSettle();
    expect(find.text('Sürpriz paket'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Fırın')).selected, isTrue);
  });

  testWidgets('reports invalid price, stock and missing pickup window', (tester) async {
    await mount(tester, location: businessPackageCreatePath);
    await tester.enterText(find.byType(TextFormField).first, 'Sürpriz paket');
    await tester.tap(find.text('Fırın'));
    await tester.ensureVisible(find.text('Alerjenleri seç'));
    await tester.tap(find.text('Alerjenleri seç'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Fiyat ve teslime geç'));
    await tester.tap(find.text('Fiyat ve teslime geç'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), '110');
    await tester.enterText(fields.at(2), '1,5');
    await tester.ensureVisible(find.text('Bilgileri kontrol et'));
    await tester.tap(find.text('Bilgileri kontrol et'));
    await tester.pumpAndSettle();

    expect(find.text('Satış fiyatı normal fiyattan düşük olmalı.'), findsOneWidget);
    expect(find.text('En az 1 olan geçerli bir tam sayı gir.'), findsOneWidget);
    expect(find.text('Teslim tarihini, başlangıç ve bitiş saatlerini seç.'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('navigation changes route and selected tab', (tester) async {
    final router = await mount(tester);
    for (final destination in BusinessDestination.values.skip(1)) {
      await tester.tap(find.widgetWithText(NavigationDestination, destination.label));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, destination.path);
      expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, destination.index);
      expect(find.text('Henüz kullanılamıyor'), findsOneWidget);
    }
  });

  testWidgets('suspended pool opens and returns to dashboard', (tester) async {
    final router = await mount(tester);
    await tester.tap(find.text('Askı havuzunu aç'));
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, businessSuspendedPath);
    expect(find.text('Askı havuzu'), findsOneWidget);
    await tester.tap(find.text('Paketlere dön'));
    await tester.pumpAndSettle();
    expect(find.text('Paket bilgileri henüz kullanılabilir değil'), findsOneWidget);
  });

  testWidgets('direct summary route uses dark palette and selected tab', (tester) async {
    await mount(tester, location: '/business/summary', dark: true);
    expect(find.text('Gün sonu özeti'), findsOneWidget);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 3);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppPalette.dark.cream);
  });
}
