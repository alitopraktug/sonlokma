import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/auth/token_storage.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockTokenStorage extends Mock implements TokenStorage {}

const _path = '/users/me/device-token';

void main() {
  late MockApiClient api;
  late MockTokenStorage storage;
  late AuthRepository repo;

  setUp(() {
    api = MockApiClient();
    storage = MockTokenStorage();
    repo = AuthRepository(api, storage);
    when(() => api.post<dynamic>(any(), data: any(named: 'data'))).thenAnswer((_) async => null);
    when(() => api.delete<dynamic>(any(), data: any(named: 'data'))).thenAnswer((_) async => null);
    when(() => storage.clear()).thenAnswer((_) async {});
  });

  test('token kontrattaki "token" alanıyla kaydedilir', () async {
    await repo.registerDeviceToken('fcm-1');
    verify(() => api.post<dynamic>(_path, data: {'token': 'fcm-1'})).called(1);
  });

  test('çıkışta önce cihaz kaydı silinir, sonra oturum temizlenir', () async {
    await repo.registerDeviceToken('fcm-1');
    await repo.logout();
    verifyInOrder([
      () => api.delete<dynamic>(_path, data: {'token': 'fcm-1'}),
      () => storage.clear(),
    ]);
  });

  test('kayıtlı token yoksa silme isteği atılmaz', () async {
    await repo.logout();
    verifyNever(() => api.delete<dynamic>(any(), data: any(named: 'data')));
    verify(() => storage.clear()).called(1);
  });

  test('silme hata verse de çıkış tamamlanır', () async {
    when(() => api.delete<dynamic>(any(), data: any(named: 'data')))
        .thenThrow(const ApiError(code: ApiErrorCode.network));
    await repo.registerDeviceToken('fcm-1');
    await repo.logout();
    verify(() => storage.clear()).called(1);
  });

  test("çıkış, sürmekte olan kaydı bekler ve o token'ı siler", () async {
    final post = Completer<dynamic>();
    when(() => api.post<dynamic>(any(), data: any(named: 'data'))).thenAnswer((_) => post.future);
    final register = repo.registerDeviceToken('fcm-1');
    final logout = repo.logout();
    await pumpEventQueue();
    verifyNever(() => api.delete<dynamic>(any(), data: any(named: 'data')));

    post.complete(null);
    await register;
    await logout;
    verifyInOrder([
      () => api.delete<dynamic>(_path, data: {'token': 'fcm-1'}),
      () => storage.clear(),
    ]);
  });

  test('silme başarısız olsa da eski token sonraki çıkışta tekrar gönderilmez', () async {
    when(() => api.delete<dynamic>(any(), data: any(named: 'data')))
        .thenThrow(const ApiError(code: ApiErrorCode.network));
    await repo.registerDeviceToken('fcm-1');
    await repo.logout();
    await repo.logout();
    verify(() => api.delete<dynamic>(any(), data: any(named: 'data'))).called(1);
  });
}
