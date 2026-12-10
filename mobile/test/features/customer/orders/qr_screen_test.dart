import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/orders/presentation/qr_screen.dart';

class MockOrdersRepository extends Mock implements OrdersRepository {}

void main() {
  testWidgets('QR gelir ama sipariş detayı hata verirse QR ve kısa kod yine görünür', (t) async {
    final repo = MockOrdersRepository();
    when(() => repo.getQr('o1')).thenAnswer((_) async => QrTicket(
          token: 'tok',
          shortCode: 'K7M2Q9',
          expiresAt: DateTime.now().add(const Duration(minutes: 10)),
        ));
    when(() => repo.getOrder('o1'))
        .thenThrow(const ApiError(code: ApiErrorCode.notFound, statusCode: 404));

    await t.pumpWidget(ProviderScope(
      overrides: [ordersRepositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: QrScreen(orderId: 'o1')),
    ));
    await t.pump();
    await t.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byKey(const Key('qr_image')), findsOneWidget);
    expect(find.text('K7M2Q9'), findsOneWidget);
    expect(find.byKey(const Key('receipt_no')), findsNothing);

    // Yenileme zamanlayıcısını kapat.
    await t.pumpWidget(const SizedBox());
  });
}
