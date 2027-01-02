import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_controller.dart';
import '../auth/auth_repository.dart';
import '../router/app_router.dart';
import '../ui/messenger.dart';
import 'push_events.dart';
import 'push_registration.dart';

/// Kontrat §7 push formatı: `{ data: { type, orderId } }` → hedef rota. Saf fonksiyon → test edilir.
String? routeForPush(Map<String, dynamic> data) {
  final id = data['orderId'] as String?;
  return switch (data['type']) {
    'ORDER_PAID' when id != null => Routes.orderQr(id),
    'PICKUP_REMINDER' when id != null => Routes.orderDetail(id),
    'ORDER_PICKED_UP' when id != null => Routes.orderDetail(id),
    'NEW_ORDER' => Routes.business, // işletme tarafı (Yusuf) kendi alt rotasını ekleyebilir
    _ => null,
  };
}

/// Uygulama açıkken gösterilecek metin; null ise yalnız ekranlar yenilenir.
///
/// Teslim bildirimi eski hesaba ait olabilir (cihazda A çıkıp B girdiyse). Metin göstermeyiz:
/// ekranlar siparişi açık oturumla sorar, teslim onayını QR ekranı sunucu yanıtına göre verir.
String? foregroundText(String? type) => switch (type) {
      'ORDER_PAID' => 'Ödemen onaylandı! QR kodun hazır.',
      'PICKUP_REMINDER' => 'Paketini teslim almayı unutma.',
      'ORDER_PICKED_UP' => null,
      'NEW_ORDER' => 'Yeni sipariş geldi.',
      _ => 'Yeni bildirim',
    };

abstract class PushService {
  /// Her girişte çağrılır (device-token endpoint'i auth ister).
  Future<void> start();

  /// Her çıkışta çağrılır.
  Future<void> stop();
}

class _FirebaseTokens implements PushTokenSource {
  @override
  Future<String?> getToken() => FirebaseMessaging.instance.getToken();
  @override
  Future<void> deleteToken() => FirebaseMessaging.instance.deleteToken();
  @override
  Stream<String> get onTokenRefresh => FirebaseMessaging.instance.onTokenRefresh;
}

class FirebasePushService implements PushService {
  FirebasePushService(this._ref);
  final Ref _ref;
  Future<bool>? _ready;
  PushRegistration? _registration;
  final _subs = <StreamSubscription<dynamic>>[];

  GoRouter get _router => _ref.read(appRouterProvider);

  @override
  Future<void> start() async {
    if (!await (_ready ??= _setUp())) return;
    await _registration!.signedIn();
  }

  @override
  Future<void> stop() async => _registration?.signedOut();

  /// Tek seferlik: Firebase, izin ve bildirim dinleyicileri. Oturumdan bağımsız.
  Future<bool> _setUp() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (e) {
      // google-services.json yoksa (ör. ilk kurulum, CI) uygulama bildirimsiz çalışmaya devam eder.
      debugPrint('Firebase başlatılamadı, push kapalı: $e');
      return false;
    }

    final fm = FirebaseMessaging.instance;
    await fm.requestPermission(); // Android 13+ ve iOS için
    _registration = PushRegistration(_ref.read(authRepositoryProvider), _FirebaseTokens());

    // Uygulama kapalıyken bildirime tıklanıp açıldıysa
    final initial = await fm.getInitialMessage();
    if (initial != null) _open(initial.data);

    // Arka plandayken tıklandı
    _subs.add(FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data)));

    // Ön plandayken sistem bildirimi gösterilmez → snackbar
    _subs.add(FirebaseMessaging.onMessage.listen((m) {
      if (_ref.read(authControllerProvider).valueOrNull == null) return; // oturum yok
      _ref.read(pushEventBusProvider).emit(PushEvent.fromData(m.data)); // ekranlar yenilensin
      final text = foregroundText(m.data['type'] as String?);
      if (text == null) return;
      final route = routeForPush(m.data);
      scaffoldMessengerKey.currentState?.showSnackBar(SnackBar(
        content: Text(text),
        action: route == null ? null : SnackBarAction(label: 'Göster', onPressed: () => _router.push(route)),
      ));
    }));
    return true;
  }

  void _open(Map<String, dynamic> data) {
    _ref.read(pushEventBusProvider).emit(PushEvent.fromData(data));
    final route = routeForPush(data);
    if (route != null) _router.push(route);
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
  }
}

final pushServiceProvider = Provider<PushService>((ref) {
  final s = FirebasePushService(ref);
  ref.onDispose(s.dispose);
  return s;
});

/// Push kaydını oturuma bağlar: hesap değişince önce eski oturum kapatılır, sonra yenisi
/// kaydedilir. Geçişler sırayla çalışır, iç içe geçmez. main.dart'ta watch edilir.
final pushBootstrapProvider = Provider<void>((ref) {
  var queue = Future<void>.value();
  ref.listen<AsyncValue<AppUser?>>(authControllerProvider, (prev, next) {
    if (next.isLoading) return;
    final before = prev?.valueOrNull?.id;
    final after = next.valueOrNull?.id;
    if (before == after) return;
    final push = ref.read(pushServiceProvider);
    queue = queue.then((_) async {
      if (before != null) await push.stop();
      // start beklenmez: eski oturumun geciken getToken'ı sonraki geçişleri kilitlemesin.
      // Oturum numaraları geç gelen sonucun yanlış hesaba yazılmasını zaten engeller.
      if (after != null) unawaited(push.start().catchError((Object e) => debugPrint('Push kaydı başarısız: $e')));
    }).catchError((Object e) => debugPrint('Push oturum geçişi başarısız: $e'));
  }, fireImmediately: true);
});
