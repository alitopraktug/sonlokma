import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_controller.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_screen.dart';
import 'package:sonlokma/features/customer/checkout/presentation/payment_webview_screen.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/package_detail/data/package_detail_repository_impl.dart';

class MockOrders extends Mock implements OrdersRepository {}

void main() {
  late MockOrders repo;
  late List<Completer<PaymentWebResult>> pages;

  setUp(() {
    repo = MockOrders();
    pages = [];
    when(() => repo.startCheckout('o1')).thenAnswer((_) async => 'https://sandbox/form');
  });

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  Future<void> pump(WidgetTester t, {Duration left = const Duration(hours: 1)}) async {
    final now = DateTime.now();
    when(() => repo.createOrder(
          packageId: 'p1', quantity: 1, idempotencyKey: any(named: 'idempotencyKey'),
        )).thenAnswer((_) async => Order(
          id: 'o1', packageId: 'p1', quantity: 1, totalPrice: 8990,
          status: OrderStatus.PENDING_PAYMENT, paymentMethod: PaymentMethod.BANK_TRANSFER,
          createdAt: now, reservationExpiresAt: now.add(left),
        ));
    final router = GoRouter(initialLocation: '/pay', routes: [
      GoRoute(path: '/pay', builder: (_, __) => const CheckoutScreen(packageId: 'p1')),
      GoRoute(path: Routes.orderDetail('o1'), builder: (_, __) => const Text('detay o1')),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(ProviderScope(
      overrides: [
        ordersRepositoryProvider.overrideWithValue(repo),
        packageDetailProvider('p1')
            .overrideWith((_) async => throw const ApiError(code: ApiErrorCode.network)),
        paymentLauncherProvider.overrideWithValue((_, __) {
          pages.add(Completer());
          return pages.last.future;
        }),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await settle(t);
  }

  /// Gerçek saati ilerletir (geri sayım DateTime.now kullanır), sonra sayacı tetikler.
  Future<void> letItExpire(WidgetTester t) async {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2100)));
    await t.pump(const Duration(seconds: 1));
    await settle(t);
  }

  void verifySingleOrder() => verify(() => repo.createOrder(
      packageId: 'p1', quantity: 1, idempotencyKey: any(named: 'idempotencyKey'))).called(1);

  for (final result in PaymentWebResult.values) {
    testWidgets('havale sayfası ${result.name} kapanınca sipariş detayında beklenir', (t) async {
      await pump(t);
      expect(find.textContaining('kendi bankandan'), findsOneWidget);
      expect(find.textContaining('kart bilgilerin'), findsNothing);
      await t.tap(find.byKey(const Key('pay_button')));
      await settle(t);
      pages.single.complete(result);
      await settle(t);
      expect(find.text('detay o1'), findsOneWidget);
      verifyNever(() => repo.getOrder(any())); // sonucu detay ekranı sorar
    });
  }

  testWidgets('sayfa açıkken süre dolarsa yine AYNI siparişin detayına gidilir', (t) async {
    await pump(t, left: const Duration(seconds: 2));
    await t.tap(find.byKey(const Key('pay_button')));
    await settle(t);
    expect(pages, hasLength(1));
    await letItExpire(t);
    expect(find.text('Tekrar dene'), findsOneWidget); // sayfanın altındaki ekran süresi doldu
    pages.single.complete(PaymentWebResult.cancelled);
    await settle(t);
    expect(find.text('detay o1'), findsOneWidget);
    verifySingleOrder();
  });

  testWidgets('açılış isteği sürerken süre dolarsa sayfa açılmaz, sipariş detayına gidilir', (t) async {
    final url = Completer<String>();
    when(() => repo.startCheckout('o1')).thenAnswer((_) => url.future);
    await pump(t, left: const Duration(seconds: 2));
    await t.tap(find.byKey(const Key('pay_button')));
    await letItExpire(t);
    // İstek sürerken yeni sipariş ya da ikinci ödeme başlatılamaz.
    expect(find.text('Tekrar dene'), findsNothing);
    expect(t.widget<FilledButton>(find.byKey(const Key('pay_button'))).onPressed, isNull);
    await t.tap(find.byKey(const Key('pay_button')), warnIfMissed: false);
    await settle(t);
    url.complete('https://sandbox/form');
    await settle(t);
    expect(pages, isEmpty);
    expect(find.text('detay o1'), findsOneWidget);
    verifySingleOrder();
    verify(() => repo.startCheckout('o1')).called(1);
  });

  testWidgets('istek sürerken süre dolar ve istek hata verirse de ilk sipariş izlenir', (t) async {
    final url = Completer<String>();
    when(() => repo.startCheckout('o1')).thenAnswer((_) => url.future);
    await pump(t, left: const Duration(seconds: 2));
    await t.tap(find.byKey(const Key('pay_button')));
    await letItExpire(t);
    url.completeError(const ApiError(code: ApiErrorCode.network));
    await settle(t);
    expect(find.text('detay o1'), findsOneWidget);
    verifySingleOrder();
  });

  testWidgets('sayfa açılamazsa hata bu ekranda kalır', (t) async {
    when(() => repo.startCheckout('o1')).thenThrow(const ApiError(code: ApiErrorCode.network));
    await pump(t);
    await t.tap(find.byKey(const Key('pay_button')));
    await settle(t);
    expect(find.textContaining('İnternet bağlantını'), findsOneWidget);
    expect(find.text('detay o1'), findsNothing);
  });
}
