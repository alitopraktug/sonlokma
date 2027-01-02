import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/notifications/push_events.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/orders/presentation/qr_screen.dart';

class MockOrders extends Mock implements OrdersRepository {}

/// Sunucunun gönderdiği biçim (#150): sipariş kimliği yok.
final _pickup = PushEvent.fromData(const {'type': 'ORDER_PICKED_UP', 'eventId': 'e1'});

void main() {
  late MockOrders repo;
  late OrderStatus status;
  late PushEventBus bus;

  Future<void> pump(WidgetTester t) async {
    when(() => repo.getQr('o1')).thenAnswer((_) async => QrTicket(
        token: 'tok', shortCode: 'K7M2Q9', expiresAt: DateTime.now().add(const Duration(minutes: 10))));
    when(() => repo.getOrder('o1')).thenAnswer((_) async => Order(
        id: 'o1', packageId: 'p1', quantity: 1, totalPrice: 8990, status: status,
        createdAt: DateTime(2026, 12, 21, 18), reservationExpiresAt: DateTime(2026, 12, 21, 18, 10)));
    final router = GoRouter(initialLocation: '/qr', routes: [
      GoRoute(path: '/qr', builder: (_, __) => const QrScreen(orderId: 'o1')),
      GoRoute(path: Routes.orderDetail('o1'), builder: (_, __) => const Text('detay o1')),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(ProviderScope(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(routerConfig: router),
    ));
    await t.pump();
    await t.pump();
    bus = ProviderScope.containerOf(t.element(find.byType(QrScreen))).read(pushEventBusProvider);
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
  }

  setUp(() {
    repo = MockOrders();
    status = OrderStatus.PAID;
  });

  testWidgets('sunucu teslimi doğrularsa bir kez haber verir, sonra detaya gider', (t) async {
    await pump(t);
    status = OrderStatus.PICKED_UP;
    bus.emit(_pickup);
    bus.emit(_pickup); // en az bir kez teslim: aynı olay tekrar gelebilir
    await settle(t);
    expect(find.text('Afiyet olsun!'), findsOneWidget);
    bus.emit(_pickup);
    await settle(t);
    await t.tap(find.text('Tamam'));
    await settle(t);
    expect(find.text('Afiyet olsun!'), findsNothing);
    expect(find.text('detay o1'), findsOneWidget);
  });

  testWidgets('başka hesabın ya da siparişin olayı "teslim edildi" dedirtmez', (t) async {
    await pump(t);
    bus.emit(_pickup);
    await settle(t);
    expect(find.text('Afiyet olsun!'), findsNothing);
    expect(find.byKey(const Key('qr_image')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('arka plandan dönünce teslim sunucudan öğrenilir', (t) async {
    await pump(t);
    status = OrderStatus.PICKED_UP;
    for (final s in [
      AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused,
      AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t);
    expect(find.text('Afiyet olsun!'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
