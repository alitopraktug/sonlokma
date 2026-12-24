import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sonlokma/core/auth/auth_repository.dart';
import 'package:sonlokma/core/network/api_error.dart';
import 'package:sonlokma/features/customer/profile/data/profile_repository_impl.dart';
import 'package:sonlokma/features/customer/profile/domain/profile.dart';
import 'package:sonlokma/features/customer/profile/presentation/profile_screen.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Açılan adresi ve modu kaydeder; [opens] false ise tarayıcı açılamaz.
class _FakeBrowser extends UrlLauncherPlatform {
  _FakeBrowser({required this.opens});
  final bool opens;
  final launched = <(String, PreferredLaunchMode)>[];

  @override
  LinkDelegate? get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add((url, options.mode));
    return opens;
  }
}

class MockProfileRepository extends Mock implements ProfileRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

const _user = AppUser(
    id: 'u1', email: 'ali@example.com', name: 'Ali', role: UserRole.CUSTOMER);

void main() {
  setUpAll(() => initializeDateFormatting('tr_TR'));

  late MockProfileRepository profile;
  late MockAuthRepository auth;

  setUp(() {
    profile = MockProfileRepository();
    auth = MockAuthRepository();
    when(() => profile.me()).thenAnswer((_) async => const Profile(
        user: _user, impact: Impact(packagesSaved: 3, moneySaved: 15000)));
    when(() => auth.restoreSession()).thenAnswer((_) async => _user);
    when(() => auth.logout()).thenAnswer((_) async {});
  });

  Future<void> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        profileRepositoryProvider.overrideWithValue(profile),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: const MaterialApp(home: ProfileScreen()),
    ));
    await t.pumpAndSettle();
  }

  Future<void> openDelete(WidgetTester t) async {
    await t.tap(find.text('Hesabımı sil'));
    await t.pumpAndSettle();
  }

  testWidgets('profil gösterilir, öğrenci rozeti yok', (t) async {
    await pump(t);
    expect(find.text('Ali'), findsOneWidget);
    expect(find.text('Öğrenci'), findsNothing);
    expect(find.text('Sosyal etki'), findsOneWidget);
    expect(find.byKey(const Key('privacy_policy')), findsOneWidget);
  });

  testWidgets('kayıtlı iletişim numarası gösterilir ve değiştirilebilir', (t) async {
    const saved = AppUser(id: 'u1', name: 'Ali', role: UserRole.CUSTOMER,
        loginEmail: 'ali@example.com', contactPhone: '+905321234567');
    when(() => profile.me()).thenAnswer((_) async =>
        const Profile(user: saved, impact: Impact(packagesSaved: 0, moneySaved: 0)));
    when(() => auth.saveContactPhone('+905551112233')).thenAnswer((_) async => saved);
    await pump(t);
    expect(find.text('+90 532 123 45 67'), findsOneWidget);
    await t.tap(find.byKey(const Key('contact_phone')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('contact_phone_input')), '555 111 22 33');
    await t.tap(find.byKey(const Key('contact_phone_submit')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('contact_phone_confirm')));
    await t.pumpAndSettle();
    verify(() => auth.saveContactPhone('+905551112233')).called(1);
    verify(() => profile.me()).called(2);
    expect(find.byKey(const Key('contact_phone')), findsOneWidget);
  });

  testWidgets('hesap silmede vazgeç → istek gitmez', (t) async {
    await pump(t);
    await openDelete(t);
    await t.tap(find.text('Vazgeç'));
    await t.pumpAndSettle();
    verifyNever(() => profile.deleteAccount());
    verifyNever(() => auth.logout());
  });

  testWidgets('onaylayınca hesap silinir ve oturum kapanır', (t) async {
    when(() => profile.deleteAccount()).thenAnswer((_) async {});
    await pump(t);
    await openDelete(t);
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    verify(() => profile.deleteAccount()).called(1);
    verify(() => auth.logout()).called(1);
  });

  testWidgets('silme başarısızsa oturum açık kalır, hata gösterilir', (t) async {
    when(() => profile.deleteAccount()).thenThrow(const ApiError(code: ApiErrorCode.network));
    await pump(t);
    await openDelete(t);
    await t.tap(find.text('Sil'));
    await t.pumpAndSettle();
    verifyNever(() => auth.logout());
    expect(find.byType(SnackBar), findsOneWidget);
  });

  Future<_FakeBrowser> openPolicy(WidgetTester t, {required bool opens}) async {
    final previous = UrlLauncherPlatform.instance;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    final browser = _FakeBrowser(opens: opens);
    UrlLauncherPlatform.instance = browser;
    await pump(t);
    await t.ensureVisible(find.byKey(const Key('privacy_policy')));
    await t.tap(find.byKey(const Key('privacy_policy')));
    await t.pumpAndSettle();
    return browser;
  }

  testWidgets('gizlilik linki dış tarayıcıda açılır', (t) async {
    final browser = await openPolicy(t, opens: true);
    expect(browser.launched,
        [('https://truncgil.com/privacy', PreferredLaunchMode.externalApplication)]);
    expect(find.byKey(const Key('privacy_policy_error')), findsNothing);
  });

  testWidgets('gizlilik linki açılamazsa adres gösterilir', (t) async {
    await openPolicy(t, opens: false);
    expect(find.byKey(const Key('privacy_policy_error')), findsOneWidget);
    expect(find.textContaining('truncgil.com/privacy'), findsOneWidget);
  });
}
