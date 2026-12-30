# SonLokma Mobile

## Kurulum
```powershell
cd mobile
flutter pub get
dart run build_runner build                                   # freezed / json kodunu üretir
flutter analyze
flutter test
```
CI (`.github/workflows/mobile.yml`) aynı adımları her PR'da çalıştırır; yerelde Flutter kurulu olmadan da sonuç görülebilir.

## Çalıştırma
```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:4010          # Prism mock
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000/api/v1   # gerçek backend
```

## Platform ayarları
**Android:** `android/` klasörü repodadır. `ios/` henüz yok; Mac'te `flutter create --org com.truncgil --project-name sonlokma --platforms=ios .` ile üretilir (konum için `NSLocationWhenInUseUsageDescription`, QR okutma için `NSCameraUsageDescription` gerekir).

- Harita OpenStreetMap karolarıyla (`flutter_map`) çizilir, API anahtarı gerekmez. Haritada "© OpenStreetMap" yazısı kalmalı; kullanıcı artarsa karo adresi `osm_tiles.dart` içinden ücretli ya da kendi sunucumuzla değiştirilir.
- Mağaza imzası `android/key.properties` dosyasından gelir (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`; commit edilmez). Dosya yoksa paket debug anahtarıyla imzalanır ve mağazaya yüklenemez.

**Telefonda deneme (yerel kurulum gerekmez):** GitHub → Actions → **android** → Run workflow, sunucu adresini yaz. Biten çalışmanın altındaki `sonlokma-apk` dosyasını telefona yükle.

**Firebase (push):** `flutterfire configure` → `android/app/google-services.json`. Dosya yoksa uygulama
bildirimsiz çalışır (çökmez).

**Testler:**
```powershell
flutter test                                          # unit + widget
flutter test integration_test/customer_flows_test.dart # emülatör açıkken
```

Konum yoksa varsayılan merkez: `--dart-define=DEFAULT_LAT=.. --dart-define=DEFAULT_LNG=..`

Harita benchmark'ı (sunum): bkz. [PERF.md](PERF.md). Kontrat taslağı: `../api-contract/openapi.draft.yaml`.

## Core katmanı (`lib/core/`) — Yusuf da kullanır
| Dosya | Görev |
|---|---|
| `network/api_client.dart` | Tek Dio girişi; `DioException` → `ApiError` |
| `network/auth_interceptor.dart` | Bearer ekler; 401'de **tek** refresh (QueuedInterceptor) |
| `network/api_error.dart` | Kontrat hata kodları + Türkçe mesajlar |
| `auth/` | Token saklama (secure storage), login/register, oturum durumu |
| `router/app_router.dart` | Role göre yönlendirme: CUSTOMER → alt menülü kabuk, BUSINESS → `/business` |
| `notifications/push_service.dart` | FCM token kaydı, bildirime tıklayınca ekrana yönlendirme |
| `notifications/push_events.dart` | Ön plandaki bildirimleri feature'lara taşıyan olay akışı (core feature'ları import etmez) |
| `network/request_metrics.dart` | Yol başına istek sayacı (harita benchmark'ı) |
| `utils/poll.dart` | Ödeme doğrulama gibi "durum değişene kadar sorgula" işleri |
| `ui/skeleton.dart` | Liste yüklenirken iskelet görünüm |

İşletme ekranlarında hata göstermek için: `try { ... } on ApiError catch (e) { e.userMessage }`.
