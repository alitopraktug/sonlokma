import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/orders/presentation/delivery_receipt.dart';

Order order({OrderType type = OrderType.PURCHASE}) => Order(
      id: 'ab12-cd34-ef56-7890',
      packageId: 'p1',
      type: type,
      quantity: 2,
      totalPrice: 8990,
      status: OrderStatus.PAID,
      reservationExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
      createdAt: DateTime.now(),
    );

final ticket = QrTicket(
  token: 'tok',
  shortCode: 'K7M2Q9',
  expiresAt: DateTime.now().add(const Duration(minutes: 2)),
);

Future<void> pump(WidgetTester t, Order o) => t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(child: DeliveryReceipt(order: o, ticket: ticket)),
      ),
    ));

void main() {
  test('receiptNo tireleri atar, büyütür, 8 karakter alır', () {
    expect(DeliveryReceipt.receiptNo('ab12-cd34-ef56'), 'AB12CD34');
    expect(DeliveryReceipt.receiptNo('a-b'), 'AB');
  });

  testWidgets('satın alımda tutar gösterilir', (t) async {
    await pump(t, order());
    expect(find.byKey(const Key('receipt_no')), findsOneWidget);
    expect(find.textContaining('89,90'), findsOneWidget);
    expect(find.text('Ücretsiz · Askıdan'), findsNothing);
  });

  testWidgets('askıdan alımda ücretsiz yazar', (t) async {
    await pump(t, order(type: OrderType.CLAIM));
    expect(find.text('Ücretsiz · Askıdan'), findsOneWidget);
  });

  testWidgets('QR, kısa kod ve süre görünür', (t) async {
    await pump(t, order());
    expect(find.byKey(const Key('qr_image')), findsOneWidget);
    expect(find.text('K7M2Q9'), findsOneWidget);
    expect(find.byKey(const Key('receipt_expiry')), findsOneWidget);
  });
}
