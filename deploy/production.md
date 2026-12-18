# Üretim ön kontrolü (#22)

Yalnız ayrılmış Linux sunucusu ve Compose içindeki PostgreSQL 16 içindir.
Bu dosyalar dağıtım yapmaz. Ödeme adaptörü sandbox adresine bağlı olduğu
ve SMS sağlayıcısı doğrulanmadığı sürece trafiği açmayın.

1. Ayrı proje adı sonlokma-production, ayrı disk, küme ve ağ kullanın.
   Şirket kasasından temiz bir sürece beş bağımsız 32 bayt rastgele küçük
   harf hex değer aktarın (POSTGRES_PASSWORD, RUNTIME_DB_PASSWORD,
   JWT_SECRET, OTP_SECRET, QR_SECRET). Shell geçmişi, .env ve CI çıktısı
   kullanmayın. BACKEND_PORT için boş bir yerel port ve PRODUCTION_HOST
   için onaylı DNS adı belirleyin. Karşılaştırma için STAGING_HOST verin.
   REVIEW ve IYZICO değişkenlerini bu kontrolde boş bırakın.
2. Kök dizinde Node 22 ile node deploy/preflight.mjs çalıştırın.
   Kontrol yalnız biçim ve Compose yapılandırmasını doğrular.
   Compose sırası docker-compose.yml, docker-compose.staging.yml,
   docker-compose.production.yml. Her çağrıda -p sonlokma-production
   ve --env-file /dev/null kullanın. Ara katmanın zorunlu DATABASE_URL
   alanı için postgresql://unused verin. Son katman migration bağlantısını
   yerel db üzerine sabitler. Migration hesabı yüksek yetkilidir.
   Backend yalnız sonlokma_runtime ile çalışmalı. Provision sonrası
   deploy/check-role.sql ve yeni tablo izinlerini kontrol edin.
3. Caddy için deploy/Caddyfile içindeki STAGING_HOST değişkenini yalnız
   Caddy işleminde PRODUCTION_HOST değerine eşleyin. Aynı portu kullanın.
   docs/docker-yerel.md içindeki TLS, dış erişim ve geri dönüş kontrollerini
   uygulayın. deploy/monitoring.md alarmlarını deneyin. Compose local log
   sınırı servis başına 3 × 10 MB. Caddy ve host loglarını ayrıca sınırlayın.
4. Yetkili zamanlayıcıya mutlak COMPOSE_ROOT, yalnız yedek hesabının
   yazabildiği şifreli ayrı bağlama noktası BACKUP_DIR ve yukarıdaki
   Compose ortamını sağlayın. Günlük ve migration öncesi çakışmayı
   engelleyen kilitle sh deploy/backup.sh çalıştırın. Çıkış hatası,
   kalan partial dosyası ve 24 saatten eski son başarılı yedek alarm üretmeli.
   Yalnız db.dump dosyalarını şirketin ikinci şifreli kasasına aktarın.
   Erişimleri, saklama süresini ve RPO/RTO hedefini şirket onaylamalı.
5. Katalog doğrulaması geri yükleme provası yerine geçmez. Ayrı boş
   kümeye docs/docker-yerel.md adımlarıyla dönün, izinleri yeniden kurun,
   kayıt sayılarını, migration sürümünü ve sağlık yanıtını doğrulayın.
   Geri dönüş için önceki imaj özetini ve SHA değerini saklayın.
   Uyumsuz şemada yazmayı durdurup kayıt farklarını uzlaştırmadan geçmeyin.

Sentetik kontroller için node --test deploy/preflight.test.mjs ve
Linux üzerinde sh deploy/backup.test.sh kullanın.
