import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../orders/data/order_dto.dart';
import '../../orders/data/orders_repository_impl.dart' show paymentMethodField, paymentMethodProvider;
import '../../orders/domain/order.dart';

/// Askıda yemek uçları (#18). Her iki istek de Idempotency-Key ister: ağ hatasında aynı
/// anahtarla tekrar denenirse sunucu ikinci bağış/alım oluşturmaz.
abstract class SuspendedRepository {
  /// `POST /donations` → DONATION siparişi (PENDING_PAYMENT). Ödeme sipariş detayından yapılır.
  Future<Order> donate({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  });

  /// `POST /suspended/claim` → CLAIM siparişi (PAID, ücretsiz). Günde 1 hak (TR saati).
  Future<Order> claim({required String businessId, required String idempotencyKey});
}

class SuspendedRepositoryImpl implements SuspendedRepository {
  SuspendedRepositoryImpl(this._api, {this.method = PaymentMethod.CARD});
  final ApiClient _api;
  final PaymentMethod method;

  /// Kontrat: tek ödemede 1–10 askı.
  static const maxDonation = 10;

  @override
  Future<Order> donate({
    required String packageId,
    required int quantity,
    required String idempotencyKey,
  }) async {
    assert(quantity >= 1 && quantity <= maxDonation);
    final json = await _api.post<Map<String, dynamic>>(
      '/donations',
      data: {'packageId': packageId, 'quantity': quantity, ...paymentMethodField(method)},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return OrderDto.fromJson(json).toEntity();
  }

  @override
  Future<Order> claim({required String businessId, required String idempotencyKey}) async {
    final json = await _api.post<Map<String, dynamic>>(
      '/suspended/claim',
      data: {'businessId': businessId},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return OrderDto.fromJson(json).toEntity();
  }
}

final suspendedRepositoryProvider =
    Provider<SuspendedRepository>((ref) => SuspendedRepositoryImpl(ref.watch(apiClientProvider),
        method: ref.watch(paymentMethodProvider)));
