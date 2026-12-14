# SonLokma Docker ve dağıtım

## Yerel geliştirme

1. Repo kökündeki `.env.example` dosyasını `.env` olarak kopyala. URL güvenli bir PostgreSQL parolası ve birbirinden bağımsız en az 32 karakterli JWT ve OTP sırları üret.
2. `docker compose config --quiet` ve `docker compose up --build --wait` çalıştır.
3. `curl --fail http://127.0.0.1:3000/health` ile HTTP 200 durumunu, `/docs` ve `/docs/openapi.yaml` ile Scalar ve kontratı kontrol et.

Node.js 22 ve PostgreSQL 16 kullanılır. Prisma istemcisi image build sırasında üretilir. Ayrı migration servisi PostgreSQL hazır olduktan sonra `prisma migrate deploy` komutunu çalıştırır. Backend migration başarıyla bittikten sonra açılır. PostgreSQL verileri `postgres_data` volume'unda tutulur. Normal durdurma için `docker compose down` yeterlidir.

## Staging ve production

Onaylı bir Git SHA'sı seç ve staging için ayrı host, Compose proje adı, PostgreSQL volume'u ve sırlar kullan. Host üzerindeki TLS reverse proxy, backend'i yalnızca loopback üzerinden yayınlasın. PostgreSQL portu host'a açılmaz. `DATABASE_URL` staging PostgreSQL'i göstermeli. `JWT_SECRET` ve `QR_SECRET` farklı olmalı. Firebase kullanılıyorsa en az yetkili kimlik ve `FCM_PROJECT_ID` ayarla. Dosya tabanlı kimlik için `docker-compose.firebase.yml` katmanını ekle ve `FCM_CREDENTIALS_FILE` değerini servis kullanıcısının okuyabildiği korumalı dosyaya yönelt.

```sh
docker compose --env-file /secure/sonlokma-staging.env -p sonlokma-staging -f docker-compose.yml -f docker-compose.staging.yml config --quiet
docker compose --env-file /secure/sonlokma-staging.env -p sonlokma-staging -f docker-compose.yml -f docker-compose.staging.yml up --build --wait --wait-timeout 180
curl --fail https://STAGING_HOST/health
curl --fail https://STAGING_HOST/docs/openapi.yaml
```

Production için aynı servis düzenini ayrı ortam dosyası, host, volume ve sırlarla kullan. Sürümü ve oluşturulan backend image digest'ini kaydet. Migration loglarında başarısızlık varsa backend'i yükseltmeden önce dur. İşletme/admin arayüzü Flutter uygulamasının parçası ve yetkilendirilmiş API erişimi gerektiriyor. Bir web yayını için ayrıca Flutter web çıktısı, TLS ve API kaynak yapılandırması gerekir. QR backend, admin ve ödeme kontratı kendi PR onay ve dağıtım sıralarına bağlıdır. iyzico HTTPS callback ve sandbox kimlik bilgileriyle doğrulanmalıdır. Production modunda geliştirme SMS çıktısı devre dışıdır. Staging'de gerçek OTP girişini açmak için SMS sağlayıcısı entegrasyonu gerekir.

## Yedekleme ve geri alma

Migration öncesi şifreli ve erişimi sınırlı bir konuma PostgreSQL custom-format dump al. Aşağıdaki komutlarda ortamın Compose proje adı ve dosyalarını aynı şekilde kullan. Yedeğin zamanını, Git SHA'sını ve image kimliğini kaydet. Saklama ve log erişimini ortam bazında sınırla.

```sh
umask 077
docker compose exec -T db pg_dump -U sonlokma -d sonlokma --format=custom > "$BACKUP_FILE"
pg_restore --list "$BACKUP_FILE"
```

Yedeği ayrı bir boş PostgreSQL 16 veritabanına prova amaçlı geri yükle. Hedefi doğruladıktan sonra işlem içinde geri yükle.

```sh
pg_restore --exit-on-error --single-transaction --no-owner --no-privileges --dbname="$ISOLATED_RESTORE_DATABASE_URL" "$BACKUP_FILE"
```

Şema geriye uyumluysa önceki onaylı backend image'ına dön ve health ile Scalar kontrollerini tekrarla. Geriye uyumsuz migration için yazmayı durdur, önceki sağlıklı yedeği ayrı veritabanına geri yükle, veriyi doğrula ve ekip onayıyla trafiği taşı. Yedek sonrası yazılan kayıtların nasıl ele alınacağına geçişten önce karar ver. Staging ve production volume'larında `down --volumes` kullanma.

## Staging hesapları ve TLS (#22)

Bu katman yalnız Compose içindeki db:5432/sonlokma içindir. DATABASE_URL bu veritabanının migration hesabına ait olmalı. Dış veritabanında bu katmanı kullanmayın. Ayrılmış PostgreSQL kümesi kullanın, rol ve parolası küme genelindedir. Uygulamayı durdurup yedeği izole kopyada doğruladıktan sonra geçiş yapın.

- POSTGRES_PASSWORD ve RUNTIME_DB_PASSWORD ayrı olmalı. Runtime için openssl rand -hex 32 çıktısı kullanın. JWT_SECRET, QR_SECRET, OTP_SECRET için de komutu ayrı ayrı çalıştırın. Çıktıları loglamayın. SMS_PROVIDER sağlayıcı onayına dek boş, SMS_TIMEOUT_MS varsayılanı 5000. #85 olmadan SMS kullanıma hazır sayılmaz.
- Önce db sağlıklı olur, migrate şemayı günceller, provision sınırlı rolü hazırlar, ardından backend açılır. Yeni tabloları deploy/runtime.sql yetki listesine açıkça ekleyin. ACL içermeyen restore sonrası provision adımını tekrar çalıştırın. Rol parolasını aynı kümeye yapılan deneme restore işleminde değiştirmeyin.
- Host üzerinde Caddy için deploy/Caddyfile örneğini kullanın. STAGING_HOST onaylı DNS adı olmalı. BACKEND_PORT Compose ile aynı olmalı. Yalnız 80/443 dışarı açık olmalı. Önce caddy validate --config deploy/Caddyfile --adapter caddyfile çalıştırın. DNS, sertifika ve HTTP yönlendirmesini doğrulayın. /health yalnız loopback üzerinden 200, dışarıdan /docs ve /health 404 vermeli. Sağlayıcı callback adresini HTTPS üzerinden ayrıca doğrulayın.
- Geçiş başarısızsa trafiği kapalı tutun. Eski sürüm şemayla uyumlu değilse doğrulanmış yedeği ayrı bir kümeye geri yükleyin. Önceki imaj ve ona ait sırlarla sağlık kontrolü geçmeden trafiği açmayın.
