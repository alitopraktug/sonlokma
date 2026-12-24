import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_controller.dart';
import 'package:sonlokma/features/customer/checkout/presentation/payment_webview_screen.dart';
import 'package:sonlokma/features/customer/orders/data/order_dto.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/orders/presentation/awaiting_transfer_panel.dart';
import 'package:sonlokma/features/customer/orders/presentation/order_detail_screen.dart';
import 'package:sonlokma/features/customer/orders/presentation/orders_screen.dart';
import 'package:sonlokma/features/customer/suspended/data/suspended_repository.dart';

class MockOrders extends Mock implements OrdersRepository {}

class MockApi extends Mock implements ApiClient {}

const _qr = 'Teslim QR kodunu göster';

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  late MockOrders repo;
  late List<String> launched;

  Order order(OrderStatus status,
      {Duration left = const Duration(minutes: 40), OrderType type = OrderType.PURCHASE}) {
    final expires = DateTime.now().add(left);
    return Order(
      id: 'o1', packageId: 'p1', quantity: 1, totalPrice: 8990, status: status, type: type,
      paymentMethod: PaymentMethod.BANK_TRANSFER, packageTitle: 'Akşam paketi',
      reservationExpiresAt: expires, createdAt: expires.subtract(const Duration(hours: 1)),
    );
  }

  setUp(() {
    repo = MockOrders();
    launched = [];
  });

  Future<void> pump(WidgetTester t, Widget home, {Future<PaymentWebResult>? page}) async {
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        ordersRepositoryProvider.overrideWithValue(repo),
        paymentLauncherProvider.overrideWithValue((_, url) async {
          launched.add(url);
          return await page ?? PaymentWebResult.cancelled;
        }),
      ],
      child: MaterialApp(home: home),
    ));
    await t.pump();
    await t.pump();
  }

  Future<void> tap(WidgetTester t, String key) async {
    await t.tap(find.byKey(Key(key)));
    await t.pump();
    await t.pump();
  }

  const detail = OrderDetailScreen(orderId: 'o1');

  testWidgets('beklerken tutar, kalan süre ve havale düğmesi var; QR yok', (t) async {
    when(() => repo.getOrder('o1')).thenAnswer((_) async => order(OrderStatus.PENDING_PAYMENT));
    when(() => repo.startCheckout('o1')).thenAnswer((_) async => 'https://sandbox/form');
    await pump(t, detail);
    expect(t.widget<Text>(find.byKey(const Key('countdown'))).data, startsWith('39:'));
    expect(find.textContaining('Göndereceğin tutar'), findsOneWidget);
    expect(find.text(_qr), findsNothing);
    expect(find.byKey(const Key('resume_payment')), findsNothing);

    await tap(t, 'open_transfer');
    expect(launched, ['https://sandbox/form']);
    await tap(t, 'check_transfer');
    expect(find.textContaining('henüz görünmüyor'), findsOneWidget);
  });

  testWidgets('onay gelince kendiliğinden güncellenir ve QR açılır', (t) async {
    var status = OrderStatus.PENDING_PAYMENT;
    when(() => repo.getOrder('o1')).thenAnswer((_) async => order(status));
    await pump(t, detail);
    status = OrderStatus.PAID;
    await t.pump(AwaitingTransferPanel.checkInterval);
    await t.pump();
    await t.pump();
    expect(find.byType(AwaitingTransferPanel), findsNothing);
    expect(find.text(_qr), findsOneWidget);
  });

  testWidgets('bağlantı yoksa panel kalır ve durum söylenir', (t) async {
    var offline = false;
    when(() => repo.getOrder('o1')).thenAnswer((_) async => offline
        ? throw const ApiError(code: ApiErrorCode.network)
        : order(OrderStatus.PENDING_PAYMENT));
    await pump(t, detail);
    offline = true;
    await t.pump(AwaitingTransferPanel.checkInterval);
    await t.pump();
    expect(find.textContaining('İnternet bağlantını kontrol et'), findsOneWidget);
    expect(find.byKey(const Key('countdown')), findsOneWidget);
    offline = false;
    await t.pump(AwaitingTransferPanel.checkInterval);
    await t.pump();
    expect(find.byKey(const Key('transfer_message')), findsNothing);
  });

  testWidgets('süre dolunca havale düğmesi kalkar, "ücret alınmadı" denmez', (t) async {
    when(() => repo.getOrder('o1')).thenAnswer(
        (_) async => order(OrderStatus.PENDING_PAYMENT, left: const Duration(minutes: -1)));
    await pump(t, detail);
    expect(find.byType(LateTransferNote), findsOneWidget);
    expect(find.byKey(const Key('open_transfer')), findsNothing);
    expect(find.textContaining('ücret alınmadı'), findsNothing);
  });

  testWidgets('bağış: sayfa açıkken süre dolarsa kapanınca detayda uyarı görünür', (t) async {
    final page = Completer<PaymentWebResult>();
    var current = order(OrderStatus.PENDING_PAYMENT, type: OrderType.DONATION);
    when(() => repo.getOrder('o1')).thenAnswer((_) async => current);
    when(() => repo.startCheckout('o1')).thenAnswer((_) async => 'https://sandbox/form');
    await pump(t, detail, page: page.future);
    await tap(t, 'open_transfer');
    expect(launched, hasLength(1));
    current = order(OrderStatus.EXPIRED, type: OrderType.DONATION);
    await t.pump(AwaitingTransferPanel.checkInterval);
    await t.pump();
    page.complete(PaymentWebResult.cancelled);
    await t.pump();
    await t.pump();
    expect(t.takeException(), isNull);
    expect(find.byType(LateTransferNote), findsOneWidget);
    expect(find.byKey(const Key('open_transfer')), findsNothing);
  });

  testWidgets('sunucu ikinci sayfayı vermezse tekrar gönderme uyarısı çıkar', (t) async {
    when(() => repo.getOrder('o1')).thenAnswer((_) async => order(OrderStatus.PENDING_PAYMENT));
    when(() => repo.startCheckout('o1'))
        .thenThrow(const ApiError(code: ApiErrorCode.paymentFailed, statusCode: 409));
    await pump(t, detail);
    await tap(t, 'open_transfer');
    expect(launched, isEmpty);
    expect(find.textContaining('tekrar gönderme'), findsOneWidget);
  });

  testWidgets('Siparişlerim: ödeme bekleyen sipariş geçmişte değil, ayrı bölümde', (t) async {
    when(() => repo.myOrders(cursor: any(named: 'cursor'))).thenAnswer((_) async =>
        CursorPage(items: [order(OrderStatus.PENDING_PAYMENT)], nextCursor: null));
    await pump(t, const OrdersScreen());
    expect(find.text('Ödeme bekleyen'), findsOneWidget);
    expect(find.byKey(const ValueKey('continue_payment_o1')), findsOneWidget);
    expect(find.text('Geçmiş'), findsNothing);
  });

  test('havale yöntemi sipariş ve bağışta gönderilir, kartta istek değişmez', () async {
    final api = MockApi();
    final json = {
      'id': 'o1', 'packageId': 'p1', 'totalPrice': 8990, 'status': 'PENDING_PAYMENT',
      'paymentMethod': 'BANK_TRANSFER', 'reservationExpiresAt': '2026-12-21T16:00:00Z',
      'createdAt': '2026-12-21T15:00:00Z',
    };
    when(() => api.post<Map<String, dynamic>>(any(),
        data: any(named: 'data'), headers: any(named: 'headers'))).thenAnswer((_) async => json);
    const bank = PaymentMethod.BANK_TRANSFER;
    final o = await OrdersRepositoryImpl(api, method: bank)
        .createOrder(packageId: 'p1', quantity: 1, idempotencyKey: 'k');
    await SuspendedRepositoryImpl(api, method: bank)
        .donate(packageId: 'p1', quantity: 2, idempotencyKey: 'k');
    await OrdersRepositoryImpl(api).createOrder(packageId: 'p1', quantity: 1, idempotencyKey: 'k');
    expect(o.isBankTransfer, isTrue);
    expect(
      verify(() => api.post<Map<String, dynamic>>(any(),
          data: captureAny(named: 'data'), headers: any(named: 'headers'))).captured,
      [
        {'packageId': 'p1', 'quantity': 1, 'paymentMethod': 'BANK_TRANSFER'},
        {'packageId': 'p1', 'quantity': 2, 'paymentMethod': 'BANK_TRANSFER'},
        {'packageId': 'p1', 'quantity': 1},
      ],
    );
    expect(OrderDto.fromJson({...json, 'paymentMethod': null}).toEntity().isBankTransfer, isFalse);
  });
}
