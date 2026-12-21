import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/network/cursor_page.dart';
import 'package:sonlokma/core/notifications/push_service.dart';
import 'package:sonlokma/features/customer/discover/domain/discover_repository.dart';
import 'package:sonlokma/features/customer/discover/domain/geo_point.dart';
import 'package:sonlokma/features/customer/discover/domain/nearby_package.dart';
import 'package:sonlokma/features/customer/discover/domain/neighborhood.dart';
import 'package:sonlokma/features/customer/discover/presentation/providers/location_provider.dart';
import 'package:sonlokma/features/customer/orders/domain/order.dart';
import 'package:sonlokma/features/customer/package_detail/domain/package_detail.dart';
import 'package:sonlokma/features/customer/suspended/data/suspended_repository.dart';

class MockAuth extends Mock implements AuthRepository {}

class NoPush implements PushService {
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
}

class FixedLocation implements LocationService {
  @override
  Future<LocationReading> read() async => const LocationReading.ok(GeoPoint(41.0422, 29.0094));
  @override
  Future<void> openSettings(LocationIssue issue) async {}
}

const packageTitle = 'Akşam Sürpriz Paketi';
const _point = GeoPoint(41.043, 29.01);

/// Üç akışın paylaştığı durumlu sahte sunucu. Kurallar backend ile aynı: ödeme sipariş
/// sorgulanınca (2. GET) PAID olur, askıdan alım ücretsiz ve doğrudan PAID açılır,
/// bağış siparişine QR verilmez.
class FakeBackend
    implements DiscoverRepository, PackageDetailRepository, OrdersRepository, SuspendedRepository {
  FakeBackend({this.suspendedAvailable = 0});

  int suspendedAvailable;
  final idempotencyKeys = <String>[];
  final checkouts = <String>[];
  final qrRequests = <String>[];
  final _orders = <String, Order>{};
  final _pollsAfterCheckout = <String, int>{};

  final DateTime _start = DateTime.now().add(const Duration(hours: 1));
  DateTime get _end => _start.add(const Duration(hours: 1));

  List<Order> get orders => _orders.values.toList();

  Order _open(OrderType type, String key, {int quantity = 1}) {
    idempotencyKeys.add(key);
    final claim = type == OrderType.CLAIM;
    final id = 'o${_orders.length + 1}';
    return _orders[id] = _order(id, type, quantity, claim ? 0 : 8990 * quantity,
        claim ? OrderStatus.PAID : OrderStatus.PENDING_PAYMENT);
  }

  Order _order(String id, OrderType type, int quantity, int total, OrderStatus status) => Order(
        id: id,
        packageId: 'p1',
        type: type,
        quantity: quantity,
        totalPrice: total,
        status: status,
        reservationExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
        createdAt: DateTime.now(),
        packageTitle: packageTitle,
        businessName: 'Mahalle Fırını',
        pickupStart: _start,
        pickupEnd: _end,
      );

  @override
  Future<List<Neighborhood>> neighborhoods(String q) async => const [];

  @override
  Future<CursorPage<NearbyPackage>> nearby(NearbyQuery q) async => CursorPage(items: [
        NearbyPackage(
          id: 'p1',
          title: packageTitle,
          imageUrl: null,
          price: 8990,
          originalPrice: 25000,
          availableQuantity: 3,
          pickupStart: _start,
          pickupEnd: _end,
          distanceMeters: 350,
          suspendedAvailable: suspendedAvailable,
          businessId: 'b1',
          businessName: 'Mahalle Fırını',
          category: BusinessCategory.BAKERY,
          location: _point,
        ),
      ], nextCursor: null);

  @override
  Future<PackageDetail> getById(String id) async => PackageDetail(
        id: id,
        title: packageTitle,
        description: 'Günün taze ürünleri',
        imageUrl: null,
        price: 8990,
        originalPrice: 25000,
        totalQuantity: 5,
        availableQuantity: 3,
        pickupStart: _start,
        pickupEnd: _end,
        status: PackageStatus.ACTIVE,
        suspendable: true,
        suspendedAvailable: suspendedAvailable,
        business: const BusinessInfo(
          id: 'b1',
          name: 'Mahalle Fırını',
          category: BusinessCategory.BAKERY,
          address: 'Çarşı Cd. No:1',
          location: _point,
        ),
      );

  @override
  Future<Order> createOrder({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  }) async =>
      _open(OrderType.PURCHASE, idempotencyKey, quantity: quantity);

  @override
  Future<Order> donate({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  }) async =>
      _open(OrderType.DONATION, idempotencyKey, quantity: quantity);

  @override
  Future<Order> claim({required String businessId, required String idempotencyKey}) async {
    suspendedAvailable--;
    return _open(OrderType.CLAIM, idempotencyKey);
  }

  @override
  Future<String> startCheckout(String orderId) async {
    checkouts.add(orderId);
    _pollsAfterCheckout[orderId] = 0;
    return 'https://sandbox.example/checkout';
  }

  @override
  Future<Order> getOrder(String id) async {
    final polls = _pollsAfterCheckout[id];
    final o = _orders[id]!;
    if (polls == null || o.status != OrderStatus.PENDING_PAYMENT) return o;
    _pollsAfterCheckout[id] = polls + 1;
    if (polls < 1) return o;
    return _orders[id] = _order(id, o.type, o.quantity, o.totalPrice, OrderStatus.PAID);
  }

  @override
  Future<CursorPage<Order>> myOrders({String? cursor}) async =>
      CursorPage(items: orders, nextCursor: null);

  @override
  Future<QrTicket> getQr(String orderId) async {
    qrRequests.add(orderId);
    if (_orders[orderId]!.type == OrderType.DONATION) throw StateError('bağışın QR kodu olmaz');
    return QrTicket(
      token: 'eyJvaWQiOiJvMSJ9.c2ln',
      shortCode: 'K7M2Q9',
      expiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }
}
