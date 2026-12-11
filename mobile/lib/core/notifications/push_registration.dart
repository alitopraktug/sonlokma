import 'dart:async';

import 'package:flutter/foundation.dart';

import '../auth/auth_repository.dart';

/// Cihaz token'ının kaynağı (üretimde FirebaseMessaging). Testte sahte verilir.
abstract class PushTokenSource {
  Future<String?> getToken();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;
}

/// Cihaz kaydını oturum yaşam döngüsüne bağlar.
///
/// Her girişte token yeniden kaydedilir (aynı cihazda A çıkıp B girerse B de kaydolur).
/// Her oturumun bir numarası vardır; çıkıştan sonra tamamlanan eski bir
/// `getToken` ya da token yenilemesi yeni oturuma kayıt göndermez.
class PushRegistration {
  PushRegistration(this._repo, this._tokens);

  final AuthRepository _repo;
  final PushTokenSource _tokens;

  int _session = 0;
  bool _signedIn = false;
  StreamSubscription<String>? _refresh;

  Future<void> signedIn() async {
    final session = ++_session;
    // Deponun oturum numarası: çıkış başlayınca depo bu numaralı kayıtları reddeder.
    final repoSession = _repo.sessionId;
    _signedIn = true;
    await _refresh?.cancel();
    _refresh = _tokens.onTokenRefresh.listen((t) => _register(session, repoSession, t));
    String? token;
    try {
      token = await _tokens.getToken();
    } catch (e) {
      debugPrint('FCM token alınamadı: $e');
    }
    await _register(session, repoSession, token);
  }

  /// Çıkışta çağrılır. Sunucudaki kayıt AuthRepository.logout'ta silinir;
  /// burada ayrıca FCM token'ı geçersiz kılınır. Böylece silme isteği ağ hatası
  /// verse bile önceki hesaba bu cihazdan bildirim gitmez.
  Future<void> signedOut() async {
    if (!_signedIn) return;
    _signedIn = false;
    _session++;
    await _refresh?.cancel();
    _refresh = null;
    try {
      await _tokens.deleteToken();
    } catch (e) {
      debugPrint('FCM token silinemedi: $e');
    }
  }

  Future<void> _register(int session, int repoSession, String? token) async {
    if (token == null || session != _session) return;
    try {
      await _repo.registerDeviceToken(token, session: repoSession);
    } catch (e) {
      debugPrint('FCM token kaydedilemedi: $e'); // bir sonraki girişte tekrar denenir
    }
  }
}
