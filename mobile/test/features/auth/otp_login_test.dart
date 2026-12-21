import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_controller.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/core/router/app_router.dart';
import 'package:sonlokma/features/auth/presentation/otp_screen.dart';
import 'package:sonlokma/features/auth/presentation/login_screen.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

const _phone = '+905321234567';
const _user = AppUser(id: 'u1', phone: _phone, name: 'Ali', role: UserRole.CUSTOMER);

void main() {
  late MockAuthRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = MockAuthRepository();
    when(() => repo.restoreSession()).thenAnswer((_) async => null);
    container = ProviderContainer(overrides: [authRepositoryProvider.overrideWithValue(repo)]);
  });
  tearDown(() => container.dispose());

  Future<void> pump(WidgetTester t, Widget home) => t.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: home),
      ));

  When<Future<OtpResult>> verifyCall({String? name, bool? kvkk, UserRole? role}) =>
      when(() => repo.verifyOtp(
            identity: _phone,
            code: '123456',
            name: name,
            kvkkAccepted: kvkk,
            role: role,
          ));

  testWidgets('geçersiz numarada SMS gönderilmez', (t) async {
    await pump(t, const LoginScreen());
    await t.enterText(find.byKey(const Key('phone_input')), '212 123');
    await t.tap(find.byKey(const Key('login_submit')));
    await t.pump();
    expect(find.textContaining('Geçerli bir cep telefonu'), findsOneWidget);
    verifyNever(() => repo.sendOtp(any()));
  });

  testWidgets('baştaki 0 ile yazılan numara E.164 olarak gönderilir', (t) async {
    when(() => repo.sendOtp(any())).thenAnswer((_) async {});
    final router = GoRouter(initialLocation: Routes.login, routes: [
      GoRoute(path: Routes.login, builder: (_, __) => const LoginScreen(), routes: [
        GoRoute(path: 'otp', builder: (_, s) => Text('otp:${s.extra}')),
      ]),
    ]);
    addTearDown(router.dispose);
    await t.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await t.enterText(find.byKey(const Key('phone_input')), '0532 123 45 67');
    await t.tap(find.byKey(const Key('login_submit')));
    await t.pumpAndSettle();
    verify(() => repo.sendOtp(_phone)).called(1);
    expect(find.text('otp:$_phone'), findsOneWidget);
  });

  testWidgets('mevcut kullanıcı kodla giriş yapar', (t) async {
    verifyCall().thenAnswer((_) async => const OtpResult(user: _user, isNewUser: false));
    await pump(t, const OtpScreen(identity: _phone));
    expect(find.textContaining('45 67'), findsOneWidget);
    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(container.read(authControllerProvider).valueOrNull?.id, 'u1');
  });

  testWidgets('yeni kullanıcıda ad + KVKK istenir, aynı kodla tamamlanır', (t) async {
    verifyCall().thenThrow(const ApiError(code: ApiErrorCode.validationError, statusCode: 400));
    verifyCall(name: 'Ayşe', kvkk: true, role: UserRole.CUSTOMER)
        .thenAnswer((_) async => const OtpResult(user: _user, isNewUser: true));
    await pump(t, const OtpScreen(identity: _phone));
    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();

    expect(find.byKey(const Key('otp_name')), findsOneWidget);
    await t.enterText(find.byKey(const Key('otp_name')), 'Ayşe');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(find.byKey(const Key('otp_error')), findsOneWidget); // KVKK işaretlenmedi

    await t.tap(find.byKey(const Key('otp_kvkk')));
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    verify(() => repo.verifyOtp(
        identity: _phone,
        code: '123456',
        name: 'Ayşe',
        kvkkAccepted: true,
        role: UserRole.CUSTOMER)).called(1);
    expect(container.read(authControllerProvider).valueOrNull, isNotNull);
  });

  testWidgets('yeni kullanıcı İşletmeyim seçerse BUSINESS olarak kaydolur', (t) async {
    const biz = AppUser(id: 'b1', phone: _phone, name: 'Fırın', role: UserRole.BUSINESS);
    verifyCall().thenThrow(const ApiError(code: ApiErrorCode.validationError, statusCode: 400));
    verifyCall(name: 'Fırın', kvkk: true, role: UserRole.BUSINESS)
        .thenAnswer((_) async => const OtpResult(user: biz, isNewUser: true));
    await pump(t, const OtpScreen(identity: _phone));
    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();

    await t.enterText(find.byKey(const Key('otp_name')), 'Fırın');
    await t.tap(find.byKey(const Key('otp_role_business')));
    await t.pump();
    expect(find.textContaining('başvurun onaylanınca'), findsOneWidget);
    await t.tap(find.byKey(const Key('otp_kvkk')));
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(container.read(authControllerProvider).valueOrNull?.role, UserRole.BUSINESS);
  });

  testWidgets('hatalı kodda mesaj gösterilir, yeniden gönderim 60 sn kilitli', (t) async {
    verifyCall().thenThrow(const ApiError(code: ApiErrorCode.otpInvalid, statusCode: 400));
    await pump(t, const OtpScreen(identity: _phone));
    final resend = t.widget<TextButton>(find.byKey(const Key('otp_resend')));
    expect(resend.onPressed, isNull);

    await t.enterText(find.byKey(const Key('otp_input')), '123456');
    await t.tap(find.byKey(const Key('otp_submit')));
    await t.pump();
    expect(find.text('Kod hatalı, tekrar dene.'), findsOneWidget);
    expect(find.byKey(const Key('otp_name')), findsNothing);
  });

  test('backend {code, message} hata gövdesi okunur', () {
    expect(ApiErrorCode.fromWire('OTP_RATE_LIMITED'), ApiErrorCode.otpRateLimited);
    expect(ApiErrorCode.fromWire('OTP_EXPIRED'), ApiErrorCode.otpExpired);
  });
}
