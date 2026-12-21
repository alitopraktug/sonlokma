import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});
  final String accessToken;
  final String refreshToken;

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        accessToken: json['accessToken'] as String,
        refreshToken: json['refreshToken'] as String,
      );
}

/// Tek seferde okunan oturum durumu: erişim + yenileme token'ı ve oturum kuşağı.
class TokenSnapshot {
  const TokenSnapshot(this.accessToken, this.refreshToken, this.generation);
  final String? accessToken;
  final String? refreshToken;

  /// Giriş ve çıkışta artar; token yenilemesinde (aynı oturum) değişmez.
  final int generation;
}

/// Token deposu. Tüm okuma/yazmalar tek sırada (serileştirilmiş) çalışır; böylece erişim ve
/// yenileme token'ı hiçbir zaman farklı oturumlardan karışık okunmaz, yenileme sonucu da
/// yalnız aynı oturum kuşağı hâlâ geçerliyse yazılır (bkz. AuthInterceptor).
///
/// Alt sınıflar yalnız ham okuma/yazmayı sağlar. Soyut tutuyoruz ki testlerde bellek içi
/// sahte sürüm kullanılabilsin.
abstract class TokenStorage {
  int _generation = 0;
  Future<void> _tail = Future.value();

  Future<T> _serial<T>(Future<T> Function() op) {
    final result = _tail.then((_) => op());
    _tail = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  // ── Alt sınıfın sağladığı ham işlemler (kendi başına çağrılmaz) ──
  Future<String?> readAccessRaw();
  Future<String?> readRefreshRaw();
  Future<void> writeRaw(TokenPair pair);
  Future<void> deleteRaw();

  Future<String?> readAccessToken() => _serial(readAccessRaw);
  Future<String?> readRefreshToken() => _serial(readRefreshRaw);

  Future<TokenSnapshot> snapshot() =>
      _serial(() async => TokenSnapshot(await readAccessRaw(), await readRefreshRaw(), _generation));

  /// Girişte: yeni oturum kuşağı başlar.
  Future<void> save(TokenPair pair) => _serial(() async {
        _generation++;
        await writeRaw(pair);
      });

  /// Çıkışta: oturum kuşağı kapanır.
  Future<void> clear() => _serial(() async {
        _generation++;
        await deleteRaw();
      });

  /// Token yenilemesi: yalnız [generation] hâlâ geçerliyse yazar. Arada çıkış ya da başka
  /// hesapla giriş olduysa hiçbir şey yazmaz ve false döner.
  Future<bool> saveIfCurrent(TokenPair pair, int generation) => _serial(() async {
        if (generation != _generation) return false;
        await writeRaw(pair);
        return true;
      });

  /// Oturum düştüğünde: yalnız aynı kuşaksa temizler (yeni girilmiş oturumu silmez).
  Future<bool> clearIfCurrent(int generation) => _serial(() async {
        if (generation != _generation) return false;
        _generation++;
        await deleteRaw();
        return true;
      });
}

/// Keychain (iOS) / EncryptedSharedPreferences (Android). SharedPreferences düz metindir,
/// refresh token 30 gün geçerli olduğu için orada tutulmaz.
class SecureTokenStorage extends TokenStorage {
  SecureTokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;
  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';

  // Her istekte keychain'e gitmemek için bellek önbelleği.
  String? _accessCache;

  @override
  Future<String?> readAccessRaw() async => _accessCache ??= await _storage.read(key: _kAccess);

  @override
  Future<String?> readRefreshRaw() => _storage.read(key: _kRefresh);

  @override
  Future<void> writeRaw(TokenPair pair) async {
    _accessCache = pair.accessToken;
    await _storage.write(key: _kAccess, value: pair.accessToken);
    await _storage.write(key: _kRefresh, value: pair.refreshToken);
  }

  @override
  Future<void> deleteRaw() async {
    _accessCache = null;
    await _storage.delete(key: _kAccess);
    await _storage.delete(key: _kRefresh);
  }
}

class InMemoryTokenStorage extends TokenStorage {
  String? access;
  String? refresh;

  /// Testte iki okuma/yazma arasına gecikme koymak için.
  Future<void> Function()? delay;

  @override
  Future<String?> readAccessRaw() async {
    await delay?.call();
    return access;
  }

  @override
  Future<String?> readRefreshRaw() async {
    await delay?.call();
    return refresh;
  }

  @override
  Future<void> writeRaw(TokenPair pair) async {
    access = pair.accessToken;
    await delay?.call();
    refresh = pair.refreshToken;
  }

  @override
  Future<void> deleteRaw() async {
    access = null;
    await delay?.call();
    refresh = null;
  }
}
