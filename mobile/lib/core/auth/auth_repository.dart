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
  });

  final String id;

  /// E.164 (ör. +905321234567).
  final String phone;
  final String name;
  final UserRole role;
  final String? email;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        phone: (j['phone'] as String?) ?? '',
        name: (j['name'] as String?) ?? '',
        role: UserRole.values.byName(j['role'] as String),
        email: j['email'] as String?,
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

  /// POST /auth/otp/send — 204. 429 OTP_RATE_LIMITED → ApiError.
  Future<void> sendOtp(String phone) =>
      _api.post<dynamic>('/auth/otp/send', data: {'phone': phone}, skipAuth: true);

  /// POST /auth/otp/verify. Yeni kullanıcıda [name] ve [kvkkAccepted] zorunlu; [role] yalnız
  /// ilk kayıtta dikkate alınır (CUSTOMER veya BUSINESS, varsayılan CUSTOMER).
  Future<OtpResult> verifyOtp({
    required String phone,
    required String code,
    String? name,
    bool? kvkkAccepted,
    UserRole? role,
  }) async {
    final res = await _api.post<Map<String, dynamic>>(
      '/auth/otp/verify',
      data: {
        'phone': phone,
        'code': code,
        if (name != null) 'name': name,
        if (kvkkAccepted != null) 'kvkkAccepted': kvkkAccepted,
        if (role != null) 'role': role.name,
      },
      skipAuth: true,
    );
    await _storage.save(TokenPair.fromJson(res));
    return OtpResult(
      user: AppUser.fromJson(res['user'] as Map<String, dynamic>),
      isNewUser: res['isNewUser'] as bool? ?? false,
    );
  }

  /// Uygulama açılışında oturum var mı? Token yoksa ağa gitmeden null döner.
  Future<AppUser?> restoreSession() async {
    if (await _storage.readRefreshToken() == null) return null;
    final me = await _api.get<Map<String, dynamic>>('/users/me');
    return AppUser.fromJson(me);
  }

  /// Son kaydedilen FCM token'ı; çıkışta bu cihazın kaydını silmek için tutulur.
  String? _deviceToken;
  Future<void>? _registering;

  Future<void> registerDeviceToken(String fcmToken) {
    final registration = _register(fcmToken);
    late final Future<void> done;
    done = registration.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      if (identical(_registering, done)) _registering = null;
    });
    _registering = done;
    return registration;
  }

  Future<void> _register(String fcmToken) async {
    await _api.post<dynamic>('/users/me/device-token', data: {'token': fcmToken});
    _deviceToken = fcmToken;
  }

  /// Çıkışta önce sürmekte olan kayıt beklenir, sonra cihaz kaydı silinir
  /// (erişim token'ı hâlâ geçerliyken), en son oturum temizlenir.
  /// Kayıt silinemezse (ağ yok vb.) çıkış yine de tamamlanır; FCM token'ı
  /// PushRegistration.signedOut ile geçersiz kılınır.
  Future<void> logout() async {
    await _registering;
    final token = _deviceToken;
    _deviceToken = null;
    if (token != null) {
      try {
        await _api.delete<dynamic>('/users/me/device-token', data: {'token': token});
      } catch (_) {/* FCM token'ı çıkışta silindiği için eski kayda bildirim ulaşmaz */}
    }
    await _storage.clear();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiClientProvider), ref.watch(tokenStorageProvider)),
);
