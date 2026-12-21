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
  testWidgets('havale sayfası kapanınca sipariş detayında beklenir', (t) async {
    final repo = MockOrders();
    final now = DateTime.now();
    when(() => repo.createOrder(
          packageId: 'p1', quantity: 1, idempotencyKey: any(named: 'idempotencyKey'),
        )).thenAnswer((_) async => Order(
          id: 'o1', packageId: 'p1', quantity: 1, totalPrice: 8990,
          status: OrderStatus.PENDING_PAYMENT, paymentMethod: PaymentMethod.BANK_TRANSFER,
          createdAt: now, reservationExpiresAt: now.add(const Duration(hours: 1)),
        ));
    when(() => repo.startCheckout('o1')).thenAnswer((_) async => 'https://sandbox/form');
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
        paymentLauncherProvider.overrideWithValue((_, __) async => PaymentWebResult.cancelled),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('kendi bankandan'), findsOneWidget);
    expect(find.textContaining('kart bilgilerin'), findsNothing);
    expect(find.textContaining('Havale bilgilerini aç'), findsOneWidget);

    await t.tap(find.byKey(const Key('pay_button')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('detay o1'), findsOneWidget);
    verifyNever(() => repo.getOrder(any())); // sonucu detay ekranı sorar
  });
}
