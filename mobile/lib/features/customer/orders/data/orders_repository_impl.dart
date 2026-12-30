import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/env.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/cursor_page.dart';
import '../domain/order.dart';
import 'order_dto.dart';

/// Kart varsayılan olduğu için gönderilmez; istek kart akışında değişmez.
Map<String, String> paymentMethodField(PaymentMethod method) =>
    {if (method != PaymentMethod.CARD) 'paymentMethod': method.name};

class OrdersRepositoryImpl implements OrdersRepository {
  OrdersRepositoryImpl(this._api, {this.method = PaymentMethod.CARD});
  final ApiClient _api;
  final PaymentMethod method;

  @override
  Future<Order> createOrder({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  }) async {
    final json = await _api.post<Map<String, dynamic>>(
      '/orders',
      data: {'packageId': packageId, 'quantity': quantity, ...paymentMethodField(method)},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return OrderDto.fromJson(json).toEntity();
  }

  @override
  Future<Order> getOrder(String id) async =>
      OrderDto.fromJson(await _api.get<Map<String, dynamic>>('/orders/$id')).toEntity();

  @override
  Future<CursorPage<Order>> myOrders({String? cursor}) async {
    final json = await _api.get<Map<String, dynamic>>(
      '/orders/me',
      query: {'cursor': cursor, 'limit': 20},
    );
    return CursorPage.fromJson(json, (e) => OrderDto.fromJson(e).toEntity());
  }

  @override
  Future<String> startCheckout(String orderId) async {
    final json = await _api.post<Map<String, dynamic>>(
      '/orders/$orderId/checkout',
    );
    return json['paymentPageUrl'] as String;
  }

  @override
  Future<QrTicket> getQr(String orderId) async =>
      QrTicketDto.fromJson(await _api.get<Map<String, dynamic>>('/orders/$orderId/qr')).toEntity();
}

/// Yeni siparişlerin ödeme yöntemi. Var olan siparişte her zaman sunucudaki değer geçerlidir.
final paymentMethodProvider = Provider<PaymentMethod>(
    (_) => Env.bankTransfer ? PaymentMethod.BANK_TRANSFER : PaymentMethod.CARD);

final ordersRepositoryProvider = Provider<OrdersRepository>((ref) =>
    OrdersRepositoryImpl(ref.watch(apiClientProvider), method: ref.watch(paymentMethodProvider)));
