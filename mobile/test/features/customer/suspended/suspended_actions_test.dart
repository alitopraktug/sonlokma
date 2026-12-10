import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/customer/checkout/presentation/checkout_controller.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/package_detail/domain/package_detail.dart';
import 'package:sonlokma/features/customer/suspended/data/suspended_repository.dart';
import 'package:sonlokma/features/customer/suspended/presentation/suspended_actions.dart';

class MockApiClient extends Mock implements ApiClient {}

class FakeSuspended implements SuspendedRepository {
  final claimKeys = <String>[];
  final donations = <(int, String)>[];
  final claimErrors = <ApiError>[];
  final donateErrors = <ApiError>[];

  Order _order(String id, OrderType type, int qty, OrderStatus status) => Order(
        id: id,
        packageId: 'p1',
        type: type,
        quantity: qty,
        totalPrice: type == OrderType.CLAIM ? 0 : 8990 * qty,
        status: status,
        reservationExpiresAt: DateTime(2030),
        createdAt: DateTime(2026, 12, 7),
      );

  @override
  Future<Order> claim({required String businessId, required String idempotencyKey}) async {
    claimKeys.add(idempotencyKey);
    if (claimErrors.isNotEmpty) throw claimErrors.removeAt(0);
    return _order('claim-1', OrderType.CLAIM, 1, OrderStatus.PAID);
  }

  @override
  Future<Order> donate({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  }) async {
    donations.add((quantity, idempotencyKey));
    if (donateErrors.isNotEmpty) throw donateErrors.removeAt(0);
    return _order('don-1', OrderType.DONATION, quantity, OrderStatus.PENDING_PAYMENT);
  }
}

PackageDetail detail({bool suspendable = true, int suspendedAvailable = 2}) => PackageDetail(
      id: 'p1',
      title: 'Akşam paketi',
      description: '',
      imageUrl: null,
      price: 8990,
      originalPrice: 25000,
      totalQuantity: 5,
      availableQuantity: 3,
      pickupStart: DateTime.now(),
      pickupEnd: DateTime.now().add(const Duration(hours: 2)),
      status: PackageStatus.ACTIVE,
      business: const BusinessInfo(
        id: 'b1',
        name: 'Mahalle Fırını',
        category: BusinessCategory.BAKERY,
        address: 'Caferağa',
        location: GeoPoint(40.98, 29.02),
      ),
      suspendable: suspendable,
      suspendedAvailable: suspendedAvailable,
    );

void main() {
  group('SuspendedRepositoryImpl', () {
    late MockApiClient api;
    final orderJson = {
      'id': 'o1',
      'userId': 'u1',
      'packageId': 'p1',
      'type': 'DONATION',
      'quantity': 3,
      'totalPrice': 26970,
      'status': 'PENDING_PAYMENT',
      'reservationExpiresAt': '2026-12-07T17:10:00Z',
      'createdAt': '2026-12-07T17:00:00Z',
      'pickedUpAt': null,
    };
    setUp(() => api = MockApiClient());

    test('bağış POST /donations, adet ve Idempotency-Key ile gider', () async {
      when(() => api.post<Map<String, dynamic>>(any(),
              data: any(named: 'data'), headers: any(named: 'headers')))
          .thenAnswer((_) async => orderJson);
      final o = await SuspendedRepositoryImpl(api)
          .donate(packageId: 'p1', quantity: 3, idempotencyKey: 'k1');
      expect(o.type, OrderType.DONATION);
      expect(o.status, OrderStatus.PENDING_PAYMENT);
      verify(() => api.post<Map<String, dynamic>>('/donations',
          data: {'packageId': 'p1', 'quantity': 3}, headers: {'Idempotency-Key': 'k1'})).called(1);
    });

    test('askıdan alma POST /suspended/claim, işletme kimliğiyle gider', () async {
      when(() => api.post<Map<String, dynamic>>(any(),
              data: any(named: 'data'), headers: any(named: 'headers')))
          .thenAnswer((_) async => {...orderJson, 'type': 'CLAIM', 'status': 'PAID', 'totalPrice': 0});
      final o = await SuspendedRepositoryImpl(api).claim(businessId: 'b1', idempotencyKey: 'k2');
      expect(o.type, OrderType.CLAIM);
      verify(() => api.post<Map<String, dynamic>>('/suspended/claim',
          data: {'businessId': 'b1'}, headers: {'Idempotency-Key': 'k2'})).called(1);
    });
  });

  group('SuspendedActions', () {
    late FakeSuspended repo;
    late int keyN;

    Future<GoRouter> mount(WidgetTester t, PackageDetail p) async {
      repo = FakeSuspended();
      keyN = 0;
      final router = GoRouter(initialLocation: '/', routes: [
        GoRoute(path: '/', builder: (_, __) => Scaffold(body: SuspendedActions(p))),
        GoRoute(path: '/orders/:id', builder: (_, s) => Text('order:${s.pathParameters['id']}')),
      ]);
      addTearDown(router.dispose);
      await t.pumpWidget(ProviderScope(
        overrides: [
          suspendedRepositoryProvider.overrideWithValue(repo),
          idempotencyKeyGeneratorProvider.overrideWithValue(() => 'key-${++keyN}'),
        ],
        child: MaterialApp.router(routerConfig: router),
      ));
      return router;
    }

    testWidgets('askı yoksa ve paket askıya kapalıysa düğme görünmez', (t) async {
      await mount(t, detail(suspendable: false, suspendedAvailable: 0));
      expect(find.byKey(const Key('claim_button')), findsNothing);
      expect(find.byKey(const Key('donate_button')), findsNothing);
    });

    testWidgets('askıdan al: onaydan sonra sipariş detayına gider', (t) async {
      await mount(t, detail());
      await t.tap(find.byKey(const Key('claim_button')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('claim_confirm')));
      await t.pumpAndSettle();
      expect(find.text('order:claim-1'), findsOneWidget);
    });

    testWidgets('ağ hatasında aynı anahtarla tekrar denenir, günlük limit mesajı gösterilir',
        (t) async {
      await mount(t, detail());
      repo.claimErrors.addAll(const [
        ApiError(code: ApiErrorCode.network),
        ApiError(code: ApiErrorCode.claimLimitReached, statusCode: 409),
      ]);
      for (var i = 0; i < 2; i++) {
        await t.tap(find.byKey(const Key('claim_button')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('claim_confirm')));
        await t.pumpAndSettle();
      }
      expect(repo.claimKeys, ['key-1', 'key-1']);
      expect(find.text('Bugün askıdan zaten bir paket aldın.'), findsOneWidget);
    });

    testWidgets('askıya bırak: adet 1–10 arasında, toplam tutar gösterilir', (t) async {
      await mount(t, detail(suspendedAvailable: 0));
      expect(find.byKey(const Key('claim_button')), findsNothing);
      await t.tap(find.byKey(const Key('donate_button')));
      await t.pumpAndSettle();

      expect(t.widget<IconButton>(find.byKey(const Key('donate_minus'))).onPressed, isNull);
      for (var i = 0; i < 12; i++) {
        await t.tap(find.byKey(const Key('donate_plus')), warnIfMissed: false);
        await t.pump();
      }
      expect(find.text('10'), findsOneWidget);
      expect(t.widget<IconButton>(find.byKey(const Key('donate_plus'))).onPressed, isNull);
      await t.tap(find.byKey(const Key('donate_minus')));
      await t.pump();
      expect(find.textContaining('809,10'), findsOneWidget); // 9 × 89,90 TL

      await t.tap(find.byKey(const Key('donate_submit')));
      await t.pumpAndSettle();
      expect(repo.donations.single.$1, 9);
      expect(find.text('order:don-1'), findsOneWidget);
    });

    testWidgets('askıdan alma 5xx sonrası aynı anahtarla, 4xx sonrası yeni anahtarla denenir',
        (t) async {
      await mount(t, detail());
      repo.claimErrors.addAll(const [
        ApiError(code: ApiErrorCode.unknown, statusCode: 503),
        ApiError(code: ApiErrorCode.noSuspendedAvailable, statusCode: 409),
      ]);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.byKey(const Key('claim_button')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const Key('claim_confirm')));
        await t.pumpAndSettle();
      }
      // 503 → belirsiz, aynı anahtar; 409 → kesin, sonraki deneme yeni anahtar.
      expect(repo.claimKeys, ['key-1', 'key-1', 'key-2']);
      expect(find.text('order:claim-1'), findsOneWidget);
    });

    testWidgets('bağış 5xx sonrası adet sorulmadan aynı adet ve anahtarla yinelenir', (t) async {
      await mount(t, detail(suspendedAvailable: 0));
      repo.donateErrors.add(const ApiError(code: ApiErrorCode.unknown, statusCode: 500));
      await t.tap(find.byKey(const Key('donate_button')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('donate_plus')));
      await t.pump();
      await t.tap(find.byKey(const Key('donate_submit')));
      await t.pumpAndSettle();
      expect(find.text('Bağışı tekrar dene (2)'), findsOneWidget);

      await t.tap(find.byKey(const Key('donate_button')));
      await t.pumpAndSettle();
      expect(find.byType(DonateSheet), findsNothing); // adet değiştirilemez
      expect(repo.donations, [(2, 'key-1'), (2, 'key-1')]);
      expect(find.text('order:don-1'), findsOneWidget);
    });
  });
}
