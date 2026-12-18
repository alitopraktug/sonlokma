import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/notifications/push_service.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_controller.dart';
import 'package:sonlokma/features/customer/checkout/presentation/payment_webview_screen.dart';
import 'package:sonlokma/features/customer/discover/data/discover_repository_impl.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/location_provider.dart';
import 'package:sonlokma/features/customer/orders/data/orders_repository_impl.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/package_detail/data/package_detail_repository_impl.dart';
import 'package:sonlokma/features/customer/suspended/data/suspended_repository.dart';
import 'package:sonlokma/main.dart';

import 'fake_backend.dart';

/// Müşteri akışları, girişten sonuca kadar gerçek ekranlar ve yönlendirmeyle.
/// CI'da `test/e2e/`, telefonda `integration_test/` üzerinden aynı kod koşar.
/// Ağ ve iyzico sahtedir; gerçek sunucu bağlantısını doğrulamaz.
void customerFlows() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  testWidgets('satın alma: giriş → paket → ödeme → teslim QR', (t) async {
    final api = FakeBackend();
    await _loginAndOpenPackage(t, api);

    await t.tap(find.byKey(const Key('buy_button')));
    await _pumpUntil(t, find.byKey(const Key('pay_button')));
    expect(find.byKey(const Key('countdown')), findsOneWidget);
    await t.tap(find.byKey(const Key('pay_button')));
    await _pumpUntil(t, find.byKey(const Key('qr_image')));

    expect(api.idempotencyKeys, hasLength(1), reason: 'tek sipariş, tek Idempotency-Key');
    expect(api.orders.single.status, OrderStatus.PAID);
    expect(api.checkouts, ['o1']);
  });

  testWidgets('bağış: 2 paket askıya bırakılır, ödenir, QR gösterilmez', (t) async {
    final api = FakeBackend();
    await _loginAndOpenPackage(t, api);

    await _tapVisible(t, const Key('donate_button'));
    await _pumpUntil(t, find.byKey(const Key('donate_submit')));
    await t.pump(const Duration(milliseconds: 400)); // sayfa açılış animasyonu
    await t.tap(find.byKey(const Key('donate_plus')));
    await t.pump();
    await t.tap(find.byKey(const Key('donate_submit')));
    await _pumpUntil(t, find.byKey(const Key('resume_payment')));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('resume_payment')));
    await _pumpUntil(t, find.byKey(const Key('donation_thanks')));

    final order = api.orders.single;
    expect((order.type, order.quantity, order.totalPrice, order.status),
        (OrderType.DONATION, 2, 17980, OrderStatus.PAID));
    expect(find.text('Askıda'), findsOneWidget);
    expect(find.text('Teslim QR kodunu göster'), findsNothing);
    expect(api.qrRequests, isEmpty, reason: 'bağışçı paket teslim almaz');
  });

  testWidgets('askıdan alma: ödeme istenmeden teslim QR açılır', (t) async {
    final api = FakeBackend(suspendedAvailable: 1);
    await _loginAndOpenPackage(t, api);

    await _tapVisible(t, const Key('claim_button'));
    await _pumpUntil(t, find.byKey(const Key('claim_confirm')));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('claim_confirm')));
    await _pumpUntil(t, find.text('Teslim QR kodunu göster'));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('Teslim QR kodunu göster'));
    await _pumpUntil(t, find.byKey(const Key('qr_image')));

    expect((api.orders.single.type, api.orders.single.totalPrice), (OrderType.CLAIM, 0));
    expect(api.checkouts, isEmpty, reason: 'askıdan alım ücretsiz');
    expect(api.suspendedAvailable, 0);
  });
}

Future<void> _loginAndOpenPackage(WidgetTester t, FakeBackend api) async {
  final auth = MockAuth();
  when(() => auth.restoreSession()).thenAnswer((_) async => null);
  when(() => auth.sendOtp(any())).thenAnswer((_) async {});
  when(() => auth.verifyOtp(
        identity: any(named: 'identity'),
        code: any(named: 'code'),
        name: any(named: 'name'),
        kvkkAccepted: any(named: 'kvkkAccepted'),
      )).thenAnswer((_) async => const OtpResult(
        user: AppUser(id: 'u1', phone: '+905321234567', name: 'Ali', role: UserRole.CUSTOMER),
        isNewUser: false,
      ));

  await t.pumpWidget(ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(auth),
      pushServiceProvider.overrideWithValue(NoPush()),
      locationServiceProvider.overrideWithValue(FixedLocation()),
      discoverRepositoryProvider.overrideWithValue(api),
      packageDetailRepositoryProvider.overrideWithValue(api),
      ordersRepositoryProvider.overrideWithValue(api),
      suspendedRepositoryProvider.overrideWithValue(api),
      pollConfigProvider.overrideWithValue(
          const PollConfig(interval: Duration(milliseconds: 100))),
      // WebView yerine: kullanıcı ödemeyi tamamladı ve callback'e dönüldü.
      paymentLauncherProvider.overrideWithValue((_, __) async => PaymentWebResult.completed),
    ],
    child: const SonLokmaApp(),
  ));
  await _pumpUntil(t, find.byKey(const Key('phone_input')));
  await t.enterText(find.byKey(const Key('phone_input')), '0532 123 45 67');
  await t.tap(find.byKey(const Key('login_submit')));
  await _pumpUntil(t, find.byKey(const Key('otp_input')));
  await t.pump(const Duration(milliseconds: 400));
  await t.enterText(find.byKey(const Key('otp_input')), '123456');
  await t.tap(find.byKey(const Key('otp_submit')));

  final card = find.byKey(const ValueKey('p1'), skipOffstage: false);
  await _pumpUntil(t, card);
  await t.pump(const Duration(milliseconds: 400));
  await t.ensureVisible(card);
  await t.pump();
  await t.tap(card);
  await _pumpUntil(t, find.byKey(const Key('buy_button')));
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> _tapVisible(WidgetTester t, Key key) async {
  final target = find.byKey(key, skipOffstage: false);
  await _pumpUntil(t, target);
  await t.ensureVisible(target);
  await t.pump();
  await t.tap(target);
}

/// Geri sayım gibi sürekli Timer'lar yüzünden pumpAndSettle bitmez; beklenen öğe gelene kadar pump.
Future<void> _pumpUntil(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsOneWidget);
}
