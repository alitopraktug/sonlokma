import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/orders/presentation/order_cards.dart';
import 'package:sonlokma/features/customer/orders/presentation/orders_screen.dart';

class MockOrders extends Mock implements OrdersRepository {}

Order order(String id, OrderStatus s, {OrderType type = OrderType.PURCHASE, int price = 8990}) => Order(
      id: id, packageId: 'p', type: type, quantity: 1, totalPrice: price, status: s,
      reservationExpiresAt: DateTime(2026, 12, 11, 19), createdAt: DateTime(2026, 12, 11, 18),
      packageTitle: 'Paket $id', businessName: 'Fırın',
    );

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  test('yalnız ödenmiş satın alma ve askıdan alım teslim bekler; bağış beklemez', () {
    expect(isAwaitingPickup(order('a', OrderStatus.PAID)), isTrue);
    expect(isAwaitingPickup(order('b', OrderStatus.PAID, type: OrderType.CLAIM)), isTrue);
    expect(isAwaitingPickup(order('c', OrderStatus.PAID, type: OrderType.DONATION)), isFalse);
    expect(isAwaitingPickup(order('d', OrderStatus.PICKED_UP)), isFalse);
  });

  test('ödenmiş bağış "Askıda" görünür, diğerleri durum etiketini kullanır', () {
    expect(statusText(order('a', OrderStatus.PAID, type: OrderType.DONATION)), 'Askıda');
    expect(statusText(order('b', OrderStatus.PAID)), OrderStatus.PAID.label);
    expect(orderTypeNote(OrderType.PURCHASE), isNull);
    expect(orderTypeNote(OrderType.CLAIM), 'Askıdan aldın');
  });

  testWidgets('bekleyen siparişler üstte, geçmiş altta; ücretsiz alım "Ücretsiz" yazar', (t) async {
    final repo = MockOrders();
    when(() => repo.myOrders(cursor: any(named: 'cursor'))).thenAnswer((_) async => CursorPage(items: [
          order('aktif', OrderStatus.PAID),
          order('eski', OrderStatus.PICKED_UP),
          order('askidan', OrderStatus.PICKED_UP, type: OrderType.CLAIM, price: 0),
        ], nextCursor: null));
    await t.pumpWidget(ProviderScope(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: OrdersScreen()),
    ));
    await t.pumpAndSettle();

    expect(find.text('Teslim alınmayı bekleyen'), findsOneWidget);
    expect(find.byKey(const ValueKey('show_receipt_aktif')), findsOneWidget);
    expect(find.text('Geçmiş'), findsOneWidget);
    expect(find.byKey(const ValueKey('show_receipt_eski')), findsNothing);
    expect(find.text('Ücretsiz'), findsOneWidget);
    expect(find.text('Askıdan aldın'), findsOneWidget);
  });

  testWidgets('sipariş yoksa ana sayfaya yönlendiren boş durum', (t) async {
    final repo = MockOrders();
    when(() => repo.myOrders(cursor: any(named: 'cursor')))
        .thenAnswer((_) async => const CursorPage<Order>(items: [], nextCursor: null));
    await t.pumpWidget(ProviderScope(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: OrdersScreen()),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('Henüz siparişin yok'), findsOneWidget);
    expect(find.text('Paketlere göz at'), findsOneWidget);
  });
}
