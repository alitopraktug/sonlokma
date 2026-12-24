import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_controller.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/auth/token_storage.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/notifications/push_registration.dart';
import 'package:sonlokma/core/notifications/push_service.dart';

/// Gerçek AuthController + AuthRepository + pushBootstrapProvider akışı.
/// Yalnız ağ (ApiClient) ve FCM token kaynağı sahte.

class MockApiClient extends Mock implements ApiClient {}

class SlowTokens implements PushTokenSource {
  final calls = <Completer<String?>>[];
  int deleted = 0;
  bool failDelete = false;

  @override
  Future<String?> getToken() {
    final c = Completer<String?>();
    calls.add(c);
    return c.future;
  }

  @override
  Future<void> deleteToken() async {
    deleted++;
    if (failDelete) throw Exception('ağ yok');
  }

  @override
  Stream<String> get onTokenRefresh => const Stream.empty();
}

class TestPush implements PushService {
  TestPush(this.reg);
  final PushRegistration reg;
  @override
  Future<void> start() => reg.signedIn();
  @override
  Future<void> stop() => reg.signedOut();
}

const _path = '/users/me/device-token';

Map<String, dynamic> _login(String id) => {
      'accessToken': 'access-$id',
      'refreshToken': 'refresh-$id',
      'isNewUser': false,
      'user': {'id': id, 'phone': '+90', 'name': id, 'role': 'CUSTOMER'},
    };

void main() {
  late MockApiClient api;
  late SlowTokens tokens;
  late ProviderContainer c;
  late List<String> posted;
  late List<String> deleted;
  late String? currentAccess;
  late InMemoryTokenStorage storage;

  setUp(() {
    api = MockApiClient();
    tokens = SlowTokens();
    storage = InMemoryTokenStorage();
    posted = [];
    deleted = [];
    final repo = AuthRepository(api, storage);
    when(() => api.post<Map<String, dynamic>>('/auth/otp/verify',
        data: any(named: 'data'), skipAuth: true)).thenAnswer((inv) async {
      final phone = (inv.namedArguments[#data] as Map)['phone'] as String;
      return _login(phone);
    });
    when(() => api.post<dynamic>(_path, data: any(named: 'data'))).thenAnswer((inv) async {
      // Hangi hesabın erişim token'ıyla gönderildiğini kaydet.
      currentAccess = storage.access;
      posted.add('${(inv.namedArguments[#data] as Map)['token']}@$currentAccess');
      return null;
    });
    when(() => api.delete<dynamic>(_path, data: any(named: 'data'))).thenAnswer((inv) async {
      deleted.add('${(inv.namedArguments[#data] as Map)['token']}@${storage.access}');
      return null;
    });
    c = ProviderContainer(overrides: [
      authRepositoryProvider.overrideWithValue(repo),
      pushServiceProvider.overrideWith((ref) => TestPush(PushRegistration(repo, tokens))),
    ]);
    addTearDown(c.dispose);
    c.listen(pushBootstrapProvider, (_, __) {});
  });

  Future<void> login(String id) =>
      c.read(authControllerProvider.notifier).verifyOtp(identity: id, code: '123456');

  Future<void> settle() => pumpEventQueue(times: 50);

  test('A\'nın geciken getToken\'ı hızlı A→çıkış→B sonrası B\'nin oturumunda kayıt göndermez', () async {
    await c.read(authControllerProvider.future);
    await login('A');
    await settle();
    expect(tokens.calls, hasLength(1)); // A: getToken bekliyor

    await c.read(authControllerProvider.notifier).logout();
    await login('B');
    await settle();

    tokens.calls[0].complete('fcm-A'); // A'nın token'ı geç geldi
    await settle();
    expect(posted.where((p) => p.startsWith('fcm-A')), isEmpty);

    // B'nin kaydı B'nin erişim token'ıyla yapılır.
    expect(tokens.calls, hasLength(2));
    tokens.calls[1].complete('fcm-B');
    await settle();
    expect(posted, ['fcm-B@access-B']);
  });

  test('çıkış, sürmekte olan kaydı bekler ve o token\'ı A\'nın oturumu açıkken siler', () async {
    final post = Completer<void>();
    when(() => api.post<dynamic>(_path, data: any(named: 'data'))).thenAnswer((inv) async {
      await post.future;
      posted.add('${(inv.namedArguments[#data] as Map)['token']}');
      return null;
    });
    await c.read(authControllerProvider.future);
    await login('A');
    await settle();
    tokens.calls[0].complete('fcm-A');
    await settle(); // POST başladı, sunucu yanıtı bekleniyor

    final out = c.read(authControllerProvider.notifier).logout();
    await settle();
    expect(deleted, isEmpty); // POST bitmeden silme yok
    post.complete();
    await out;
    expect(deleted, ['fcm-A@access-A']); // oturum temizlenmeden, A'nın token'ıyla
    expect(storage.access, isNull);
  });

  test('silme ve FCM deleteToken başarısız olsa da çıkış tamamlanır, FCM silme denenir', () async {
    when(() => api.delete<dynamic>(_path, data: any(named: 'data')))
        .thenThrow(const ApiError(code: ApiErrorCode.network));
    tokens.failDelete = true;
    await c.read(authControllerProvider.future);
    await login('A');
    await settle();
    tokens.calls[0].complete('fcm-A');
    await settle();

    await c.read(authControllerProvider.notifier).logout();
    await settle();
    expect(c.read(authControllerProvider).valueOrNull, isNull);
    expect(tokens.deleted, 1);
    expect(storage.access, isNull);
  });

  test("A'nın getToken'ı hiç dönmese de B'nin kaydı engellenmez", () async {
    await c.read(authControllerProvider.future);
    await login('A');
    await settle();
    expect(tokens.calls, hasLength(1)); // A asılı kaldı, hiç tamamlanmayacak

    await c.read(authControllerProvider.notifier).logout();
    await login('B');
    await settle();
    expect(tokens.calls, hasLength(2), reason: "B'nin getToken'ı A'yı beklemeden çağrılmalı");
    tokens.calls[1].complete('fcm-B');
    await settle();
    expect(posted, ['fcm-B@access-B']);
  });
}
