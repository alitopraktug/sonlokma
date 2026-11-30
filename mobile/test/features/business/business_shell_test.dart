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

  testWidgets('dashboard has no fake data and creation is disabled', (tester) async {
    await mount(tester);
    expect(find.text('Paket bilgileri henüz kullanılabilir değil'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Paket oluştur'),
    );
    expect(button.onPressed, isNull);
    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 0);
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor, AppPalette.light.cream);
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
