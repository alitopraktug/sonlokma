import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_controller.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/auth/token_storage.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/auth/presentation/contact_phone_screen.dart';
import 'package:sonlokma/features/auth/presentation/login_input.dart';

class _Auth extends Mock implements AuthRepository {}

class _Api extends Mock implements ApiClient {}

class _Storage extends Mock implements TokenStorage {}

const _phone = '+905321234567';

Map<String, dynamic> _json({String role = 'CUSTOMER', String? login = 'a@ornek.com'}) => {
      'id': 'u1', 'phone': null, 'name': 'Ayşe', 'role': role, 'loginEmail': login,
    };

void main() {
  group('kime sorulur', () {
    bool asks(Map<String, dynamic> j) => AppUser.fromJson(j).needsContactPhone;

    test('e-postayla giren, numarası olmayan müşteri ve işletme', () {
      expect(asks({..._json(), 'contactPhone': null}), isTrue);
      expect(asks({..._json(role: 'BUSINESS'), 'contactPhone': null}), isTrue);
    });
    test('numarası olana, SMS ile girene ve yöneticiye sorulmaz', () {
      expect(asks({..._json(), 'contactPhone': _phone}), isFalse);
      expect(asks({..._json(login: null), 'phone': _phone, 'contactPhone': null}), isFalse);
      expect(asks({..._json(role: 'ADMIN'), 'contactPhone': null}), isFalse);
    });
    test('sunucu alanı tanımıyorsa sorulmaz', () => expect(asks(_json()), isFalse));
  });

  test('numara girilene kadar her adres numara ekranına gider', () {
    final waiting = AsyncData<AppUser?>(AppUser.fromJson({..._json(), 'contactPhone': null}));
    for (final at in [Routes.splash, Routes.otp, Routes.home, Routes.checkout('p1')]) {
      expect(authRedirect(waiting, at), Routes.contactPhone);
    }
    expect(authRedirect(waiting, Routes.contactPhone), isNull);

    AsyncValue<AppUser?> done(String role) =>
        AsyncData(AppUser.fromJson({..._json(role: role), 'contactPhone': _phone}));
    expect(authRedirect(done('CUSTOMER'), Routes.contactPhone), Routes.home);
    expect(authRedirect(done('BUSINESS'), Routes.contactPhone), Routes.business);
  });

  test('numara okunur biçimde gösterilir', () {
    expect(LoginInput.pretty(_phone), '+90 532 123 45 67');
  });

  test('PATCH /users/me yalnız contactPhone gönderir', () async {
    final api = _Api();
    when(() => api.patch<Map<String, dynamic>>('/users/me', data: any(named: 'data')))
        .thenAnswer((_) async => {..._json(), 'contactPhone': _phone});
    final user = await AuthRepository(api, _Storage()).saveContactPhone(_phone);
    expect(user.contactPhone, _phone);
    verify(() => api.patch<Map<String, dynamic>>('/users/me', data: {'contactPhone': _phone}))
        .called(1);
  });

  group('ekran', () {
    late _Auth auth;
    late ProviderContainer container;

    setUp(() {
      auth = _Auth();
      when(() => auth.restoreSession())
          .thenAnswer((_) async => AppUser.fromJson({..._json(), 'contactPhone': null}));
      when(() => auth.logout()).thenAnswer((_) async {});
      container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(auth)]);
      addTearDown(container.dispose);
    });

    Future<void> submit(WidgetTester t, String text) async {
      await container.read(authControllerProvider.future);
      await t.pumpWidget(UncontrolledProviderScope(
          container: container, child: const MaterialApp(home: ContactPhoneScreen())));
      await t.enterText(find.byKey(const Key('contact_phone_input')), text);
      await t.tap(find.byKey(const Key('contact_phone_submit')));
      await t.pumpAndSettle();
    }

    AppUser? user() => container.read(authControllerProvider).valueOrNull;

    testWidgets('geçersiz numarada onay sorulmaz', (t) async {
      await submit(t, '0212 123 45 67');
      expect(find.byKey(const Key('contact_phone_confirm')), findsNothing);
      verifyNever(() => auth.saveContactPhone(any()));
    });

    testWidgets('Düzelt deyince kaydedilmez ve numara ekranda kalır', (t) async {
      await submit(t, '0532 123 45 67');
      expect(find.text('+90 532 123 45 67'), findsOneWidget);
      await t.tap(find.text('Düzelt'));
      await t.pumpAndSettle();
      verifyNever(() => auth.saveContactPhone(any()));
      expect(find.text('0532 123 45 67'), findsOneWidget);
    });

    testWidgets('onaylayınca kaydedilir ve oturum güncellenir', (t) async {
      when(() => auth.saveContactPhone(_phone))
          .thenAnswer((_) async => AppUser.fromJson({..._json(), 'contactPhone': _phone}));
      await submit(t, '0532 123 45 67');
      await t.tap(find.byKey(const Key('contact_phone_confirm')));
      await t.pumpAndSettle();
      expect(user()?.contactPhone, _phone);
      expect(user()?.needsContactPhone, isFalse);
    });

    testWidgets('hata olursa mesaj çıkar ve tekrar denenebilir', (t) async {
      when(() => auth.saveContactPhone(_phone))
          .thenThrow(const ApiError(code: ApiErrorCode.network));
      await submit(t, '5321234567');
      await t.tap(find.byKey(const Key('contact_phone_confirm')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('contact_phone_error')), findsOneWidget);
      expect(t.widget<FilledButton>(find.byKey(const Key('contact_phone_submit'))).onPressed,
          isNotNull);
    });

    test('istek sürerken çıkış yapılırsa geç yanıt oturumu geri açmaz', () async {
      final late = Completer<AppUser>();
      when(() => auth.saveContactPhone(_phone)).thenAnswer((_) => late.future);
      await container.read(authControllerProvider.future);
      final ctrl = container.read(authControllerProvider.notifier);
      final saving = ctrl.saveContactPhone(_phone);
      await ctrl.logout();
      late.complete(AppUser.fromJson({..._json(), 'contactPhone': _phone}));
      await saving;
      expect(user(), isNull);
    });
  });
}
