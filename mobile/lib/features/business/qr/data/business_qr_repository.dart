import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_error.dart';

class BusinessQrRepository {
  const BusinessQrRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> verifyToken(String token) {
    final value = token.trim();

    if (value.isEmpty || value.length > 128) {
      throw const ApiError(code: ApiErrorCode.qrInvalid);
    }

    return _verify({'token': value});
  }

  Future<Map<String, dynamic>> verifyShortCode(String shortCode) {
    final value = shortCode.trim().toUpperCase();

    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(value)) {
      throw const ApiError(code: ApiErrorCode.qrInvalid);
    }

    return _verify({'shortCode': value});
  }

  Future<Map<String, dynamic>> _verify(Map<String, dynamic> payload) async {
    try {
      return await _api.post<Map<String, dynamic>>(
        '/business/orders/verify-qr',
        data: payload,
      );
    } on ApiError catch (error) {
      if (error.statusCode == 429) {
        throw const ApiError(code: ApiErrorCode.rateLimited, statusCode: 429);
      }
      rethrow;
    }
  }
}

final businessQrRepositoryProvider = Provider<BusinessQrRepository>(
  (ref) => BusinessQrRepository(ref.watch(apiClientProvider)),
);
