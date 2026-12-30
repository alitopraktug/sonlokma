import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import 'token_storage.dart';

enum UserRole { CUSTOMER, BUSINESS, ADMIN } // ignore: constant_identifier_names — kontrattaki adlar

class AppUser {
  const AppUser({
    required this.id,
    this.phone = '',
    required this.name,
    required this.role,
    this.email,
    this.loginEmail,
    this.contactPhone,
    this.asksContactPhone = false,
  });

  final String id;

  /// E.164 (ör. +905321234567). E-postayla açılan hesapta boş.
  final String phone;
  final String name;
  final UserRole role;
  final String? email;

  /// Kodla doğrulanmış giriş e-postası. Profildeki [email] alanından bağımsızdır.
  final String? loginEmail;

  /// Kullanıcının bildirdiği iletişim numarası (E.164). SMS ile doğrulanmamıştır ve giriş
  /// kimliği değildir; [phone] ile karıştırılmamalı.
  final String? contactPhone;

  /// Sunucu `contactPhone` alanını tanıyor mu? Tanımıyorsa numara kaydedilemez; kullanıcıyı
  /// geçemeyeceği bir ekranda bırakmamak için sorulmaz.
  final bool asksContactPhone;

  /// E-postayla giren ve numarası olmayan kullanıcı devam etmeden önce numara girer.
  bool get needsContactPhone =>
      asksContactPhone &&
      role != UserRole.ADMIN &&
      (loginEmail ?? '').isNotEmpty &&
      (contactPhone ?? '').isEmpty;

  /// Profilde gösterilecek giriş bilgisi.
  String get identity => (loginEmail ?? '').isEmpty ? phone : loginEmail!;

  /// Giriş kimliği e-posta mı? Telefon E.164 olduğu için "@" içermez.
  static bool isEmailIdentity(String value) => value.contains('@');

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        phone: (j['phone'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        role: UserRole.values.byName(j['role'] as String),
        email: j['email'] as String?,
        loginEmail: j['loginEmail'] as String?,
        contactPhone: j['contactPhone'] as String?,
        asksContactPhone: j.containsKey('contactPhone'),
      );
}

/// İlk girişte backend ad + KVKK onayı ister (`VALIDATION_ERROR`, kod harcanmaz).
class OtpResult {
  const OtpResult({required this.user, required this.isNewUser});
  final AppUser user;
  final bool isNewUser;
}

/// Core'da çünkü işletme modu da aynı oturumu kullanıyor (giriş tek noktadan, rol yönlendirir).
class AuthRepository {
  AuthRepository(this._api, this._storage);
  final ApiClient _api;
  final TokenStorage _storage;

  /// Kontrat tam olarak bir kimlik ister.
  static Map<String, String> _identity(String value) =>
      {AppUser.isEmailIdentity(value) ? 'email' : 'phone': value};

  /// POST /auth/otp/send — 204. 429 OTP_RATE_LIMITED → ApiError.
  Future<void> sendOtp(String identity) =>
      _api.post<dynamic>('/auth/otp/send', data: _identity(identity), skipAuth: true);

  /// POST /auth/otp/verify. Yeni kullanıcıda [name] ve [kvkkAccepted] zorunlu; [role] yalnız
  /// ilk kayıtta dikkate alınır (CUSTOMER veya BUSINESS, varsayılan CUSTOMER).
  Future<OtpResult> verifyOtp({
    required String identity,
    required String code,
    String? name,
    bool? kvkkAccepted,
    UserRole? role,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/otp/verify',
      data: {
        ..._identity(identity),
        'code': code,
        if (name != null) 'name': name,
        if (kvkkAccepted != null) 'kvkkAccepted': kvkkAccepted,
        if (role != null) 'role': role.name,
      },
      skipAuth: true,
    );
    await _storage.save(TokenPair.fromJson(res));
    beginSession();
    return OtpResult(
      user: AppUser.fromJson(res['user'] as Map<String, dynamic>),
      isNewUser: res['isNewUser'] as bool? ?? false,
    );
  }

  /// Uygulama açılışında oturum var mı? Token yoksa ağa gitmeden null döner.
  Future<AppUser?> restoreSession() async {
    if (await _storage.readRefreshToken() == null) return null;
    final me = await _api.get<Map<String, dynamic>>('/users/me');
    beginSession();
    return AppUser.fromJson(me);
  }

  /// PATCH /users/me — güncel kullanıcıyı döner.
  Future<AppUser> saveContactPhone(String phone) async => AppUser.fromJson(
      await _api.patch<Map<String, dynamic>>('/users/me', data: {'contactPhone': phone}));

  // ── Cihaz kaydı (push) ──────────────────────────────────────────────
  // Her oturumun numarası vardır. Çıkış başlar başlamaz kapı senkron kapanır; eski oturumdan
  // gelen geç bir kayıt (geciken getToken, token yenilemesi) yeni oturumda kabul edilmez.

  int _session = 0;
  bool _accepting = true;
  final _pending = <Future<void>>{};

  /// Bu oturumda sunucuya kaydedilen token'lar; çıkışta hepsi silinmeye çalışılır.
  final _registered = <String>{};

  /// Şu anki oturumun numarası. Kayıt isteği bu numarayla gönderilir.
  int get sessionId => _session;

  /// Giriş ya da oturum geri yükleme başarılı olunca çağrılır.
  void beginSession() {
    _session++;
    _accepting = true;
  }

  /// [session] verilirse yalnız o oturum hâlâ açıksa gönderilir.
  Future<void> registerDeviceToken(String fcmToken, {int? session}) {
    if (!_accepting || (session != null && session != _session)) return Future.value();
    final registration = _register(fcmToken);
    final done = registration.then<void>((_) {}, onError: (_) {});
    _pending.add(done);
    done.whenComplete(() => _pending.remove(done));
    return registration;
  }

  Future<void> _register(String fcmToken) async {
    await _api.post<dynamic>('/users/me/device-token', data: {'token': fcmToken});
    _registered.add(fcmToken);
  }

  /// Çıkış sırası: (1) kayıt kapısı senkron kapanır, (2) sürmekte olan tüm kayıtlar beklenir,
  /// (3) bu oturumda kaydedilen her token silinmeye çalışılır (erişim token'ı hâlâ geçerliyken),
  /// (4) oturum temizlenir. Silme ağ hatası verebilir; o durumda kaydın silindiği varsayılmaz,
  /// ama FCM token'ı da PushRegistration.signedOut ile geçersiz kılınır ve aynı cihazda
  /// sonraki girişte backend upsert'i kaydı yeni kullanıcıya taşır.
  Future<void> logout() async {
    _accepting = false;
    _session++;
    await Future.wait(_pending.toList());
    final tokens = _registered.toList();
    _registered.clear();
    for (final token in tokens) {
      try {
        await _api.delete<dynamic>('/users/me/device-token', data: {'token': token});
      } catch (_) {/* bkz. yukarıdaki not */}
    }
    await _storage.clear();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider)),
);
