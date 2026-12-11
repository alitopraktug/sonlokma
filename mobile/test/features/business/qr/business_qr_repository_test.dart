import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/business/qr/data/business_qr_repository.dart';

class MockApiClient extends Mock implements ApiClient {}

void main() {
  late MockApiClient api;
  late BusinessQrRepository repository;

  const path = '/business/orders/verify-qr';

  setUp(() {
    api = MockApiClient();
    repository = BusinessQrRepository(api);
  });

  test('sends QR token to verification endpoint', () async {
    when(
      () => api.post<Map<String, dynamic>>(path, data: {'token': 'test-token'}),
    ).thenAnswer((_) async => {'status': 'PICKED_UP'});

    final result = await repository.verifyToken('test-token');

    expect(result['status'], 'PICKED_UP');

    verify(
      () => api.post<Map<String, dynamic>>(path, data: {'token': 'test-token'}),
    ).called(1);
  });

  test('normalizes manual short code', () async {
    when(
      () => api.post<Map<String, dynamic>>(path, data: {'shortCode': 'ABC123'}),
    ).thenAnswer((_) async => {'status': 'PICKED_UP'});

    await repository.verifyShortCode(' abc123 ');

    verify(
      () => api.post<Map<String, dynamic>>(path, data: {'shortCode': 'ABC123'}),
    ).called(1);
  });

  test('rejects invalid short code without network request', () {
    expect(() => repository.verifyShortCode('123'), throwsA(isA<ApiError>()));

    verifyZeroInteractions(api);
  });

  test('rejects empty QR token', () {
    expect(() => repository.verifyToken(' '), throwsA(isA<ApiError>()));

    verifyZeroInteractions(api);
  });

  for (final code in [
    ApiErrorCode.qrInvalid,
    ApiErrorCode.qrExpired,
    ApiErrorCode.qrAlreadyUsed,
    ApiErrorCode.forbidden,
    ApiErrorCode.network,
  ]) {
    test('preserves ${code.wire} error', () async {
      when(
        () =>
            api.post<Map<String, dynamic>>(path, data: {'shortCode': 'ABC123'}),
      ).thenThrow(ApiError(code: code));

      await expectLater(
        repository.verifyShortCode('ABC123'),
        throwsA(isA<ApiError>().having((error) => error.code, 'code', code)),
      );
    });
  }

  test('maps HTTP 429 to rate limited error', () async {
    when(
      () => api.post<Map<String, dynamic>>(path, data: {'shortCode': 'ABC123'}),
    ).thenThrow(const ApiError(code: ApiErrorCode.qrInvalid, statusCode: 429));

    await expectLater(
      repository.verifyShortCode('ABC123'),
      throwsA(
        isA<ApiError>().having(
          (error) => error.code,
          'code',
          ApiErrorCode.rateLimited,
        ),
      ),
    );
  });
}
