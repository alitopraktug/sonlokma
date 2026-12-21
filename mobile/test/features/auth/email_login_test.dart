import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_controller.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/auth/token_storage.dart';
import 'package:sonlokma/core/network/api_client.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/auth/presentation/login_screen.dart';
import 'package:sonlokma/features/auth/presentation/otp_screen.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockApiClient extends Mock implements ApiClient {}

class MockTokenStorage extends Mock implements TokenStorage {}

const _email = 'ayse@ornek.com';

void main() {
  late MockAuthRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = MockAuthRepository();
    when(() => repo.restoreSession()).thenAnswer((_) async => null);
    container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(repo)]);
  });
  tearDown(() => container.dispose());

  Future<void> pumpLogin(WidgetTester t) async {
    final router = GoRouter(initialLocation: Routes.login, routes: [
      GoRoute(
        path: Routes.login,
        builder: (_, __) => const LoginScreen(useEmail: true),
        routes: [GoRoute(path: 'otp', builder: (_, s) => OtpScreen(identity: s.extra! as String))],
      ),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
  }

  Future<void> sendCode(WidgetTester t, String input) async {
    await t.enterText(find.byKey(const Key('email_input')), input);
    await t.tap(find.byKey(const Key('login_submit')));
    await t.pumpAndSettle(const Duration(milliseconds: 100));
  }

  testWidgets('geçersiz e-postada kod istenmez', (t) async {
    await pumpLogin(t);
    await sendCode(t, 'ayse@ornek');
    expect(find.textContaining('Geçerli bir e-posta'), findsOneWidget);
    verifyNever(() => repo.sendOtp(any()));
  });

  testWidgets('e-posta normalize edilir, kodla giriş yapılır', (t) async {
    when(() => repo.sendOtp(any())).thenAnswer((_) async {});
    when(() => repo.verifyOtp(identity: _email, code: '123456')).thenAnswer((_) async =>
        const OtpResult(
            user: AppUser(id: 'u1', name: 'Ayşe', role: UserRole.CUSTOMER, loginEmail: _email),
            isNewUser: false));
    await pumpLogin(t);
    await sendCode(t, ' Ayse@Ornek.com ');
    verify(() => repo.sendOtp(_email)).called(1);
    expect(find.text('$_email adresine gelen 6 haneli kodu gir.'), findsOneWidget);
    expect(find.text('E-postayı değiştir'), findsOneWidget);
    expect(find.textContaining('SMS'), findsNothing);

    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(container.read(authControllerProvider).valueOrNull?.identity, _email);
  });

  testWidgets('süresi dolan kodda mesaj çıkar, 60 sn sonra yeni kod istenir', (t) async {
    when(() => repo.sendOtp(any())).thenAnswer((_) async {});
    when(() => repo.verifyOtp(identity: _email, code: '123456'))
        .thenThrow(const ApiError(code: ApiErrorCode.otpExpired, statusCode: 400));
    await pumpLogin(t);
    await sendCode(t, _email);
    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(find.text('Kodun süresi doldu, yeni kod iste.'), findsOneWidget);

    for (var i = 0; i < 61; i++) {
      await t.pump(const Duration(seconds: 1));
    }
    await t.tap(find.byKey(const Key('otp_resend')));
    await t.pump();
    verify(() => repo.sendOtp(_email)).called(2);
  });

  test('istekte yalnız bir kimlik alanı gider', () async {
    final api = MockApiClient();
    when(() => api.post<dynamic>(any(), data: any(named: 'data'), skipAuth: true))
        .thenAnswer((_) async {});
    final auth = AuthRepository(api, MockTokenStorage());
    await auth.sendOtp(_email);
    await auth.sendOtp('+905321234567');
    expect(
      verify(() => api.post<dynamic>('/auth/otp/send',
          data: captureAny(named: 'data'), skipAuth: true)).captured,
      [
        {'email': _email},
        {'phone': '+905321234567'},
      ],
    );
  });

  test('telefonu olmayan kullanıcı okunur, profilde giriş e-postası görünür', () {
    final user = AppUser.fromJson({
      'id': 'u1', 'phone': null, 'phoneVerified': false, 'name': 'Ayşe',
      'role': 'BUSINESS', 'email': null, 'loginEmail': _email,
    });
    expect(user.phone, '');
    expect(user.identity, _email);
    const byPhone = AppUser(
        id: 'u2', name: 'Ali', role: UserRole.CUSTOMER, phone: '+905321234567', loginEmail: '');
    expect(byPhone.identity, '+905321234567');
  });
}
