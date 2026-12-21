import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/notifications/push_registration.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class FakeTokens implements PushTokenSource {
  String token = 'fcm-1';
  Completer<String?>? pending;
  int deleted = 0;
  final refresh = StreamController<String>.broadcast();

  @override
  Future<String?> getToken() => pending?.future ?? Future.value(token);
  @override
  Future<void> deleteToken() async => deleted++;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
}

void main() {
  late MockAuthRepository repo;
  late FakeTokens tokens;
  late PushRegistration push;

  setUp(() {
    repo = MockAuthRepository();
    tokens = FakeTokens();
    push = PushRegistration(repo, tokens);
    when(() => repo.sessionId).thenReturn(1);
    when(() => repo.registerDeviceToken(any(), session: any(named: 'session'))).thenAnswer((_) async {});
  });

  test('A çıkıp B girince aynı cihaz B için yeniden kaydedilir', () async {
    await push.signedIn(); // A
    await push.signedOut();
    tokens.token = 'fcm-2'; // deleteToken sonrası FCM yeni token verir
    await push.signedIn(); // B

    verifyInOrder([
      () => repo.registerDeviceToken('fcm-1', session: any(named: 'session')),
      () => repo.registerDeviceToken('fcm-2', session: any(named: 'session')),
    ]);
  });

  test('çıkışta FCM token geçersiz kılınır (sunucu silmesi başarısız olsa bile)', () async {
    await push.signedIn();
    await push.signedOut();
    expect(tokens.deleted, 1);
  });

  test('giriş yokken çıkış token silmez', () async {
    await push.signedOut();
    expect(tokens.deleted, 0);
  });

  test("önceki oturumun geciken getToken'ı yeni oturuma kayıt göndermez", () async {
    tokens.pending = Completer();
    final lateA = push.signedIn(); // A: token henüz gelmedi
    await push.signedOut();

    tokens.pending!.complete('fcm-A');
    await lateA;
    verifyNever(() => repo.registerDeviceToken(any(), session: any(named: 'session')));

    tokens.pending = null;
    tokens.token = 'fcm-B';
    await push.signedIn(); // B
    verify(() => repo.registerDeviceToken('fcm-B', session: any(named: 'session'))).called(1);
  });

  test('token yenilenince oturum açıkken kaydedilir, çıkıştan sonra kaydedilmez', () async {
    await push.signedIn();
    tokens.refresh.add('fcm-yeni');
    await pumpEventQueue();
    verify(() => repo.registerDeviceToken('fcm-yeni', session: any(named: 'session'))).called(1);

    await push.signedOut();
    tokens.refresh.add('fcm-sonra');
    await pumpEventQueue();
    verifyNever(() => repo.registerDeviceToken('fcm-sonra', session: any(named: 'session')));
  });

  test('kayıt hatası girişi bozmaz', () async {
    when(() => repo.registerDeviceToken(any(), session: any(named: 'session'))).thenThrow(Exception('ağ yok'));
    await expectLater(push.signedIn(), completes);
  });
}
