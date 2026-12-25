# Demo provası (#130)

Yalnız ayrı ve sentetik bir Linux ortamı kullanın. Canlı katmanı veya üretim
yedekleme betiğini eklemeyin. Temiz oturumda yalnız demo değerlerini gizli değişken
deposundan sağlayın. Paylaşılan .env kullanmayın. Proje ve volume adlarının daha
önce başka bir ortama ait olmadığını, BACKEND_PORT değerinin boşta ve 3000 dışında
olduğunu doğrulayın. DATABASE_URL ilk katmanların interpolasyonu için de gereklidir.
Ayrı hex POSTGRES_PASSWORD ve RUNTIME_DB_PASSWORD (en az 32 karakter), JWT_SECRET,
OTP_SECRET ve QR_SECRET belirleyin. Runtime rolünü deploy/check-role.sql ile inceleyin.

DEMO_IYZICO_API_KEY ve DEMO_IYZICO_SECRET_KEY yalnız sandbox panelinden alınır.
İki farklı sandbox- önekli değer zorunludur. Önek hesabı doğrulamaz. Panelde
doğrulanamayan veya farklı biçimdeki anahtarlarla ilerlemeyin. Adaptör yalnız
sandbox-api.iyzipay.com kullanır. DEMO_IYZICO_CALLBACK_URL, DEMO_HOST üzerinde
HTTPS ile onaylı callback yoluna gitmelidir. Yol ve sandbox yetkisi teyit edilene
kadar ödeme denemeyin. SMTP_HOST, SMTP_USER, SMTP_PASSWORD ve SMTP_FROM demo
hesabına ait olmalıdır. SMTP_PORT için 465 veya 587 kullanın.

İlk up öncesinde depo kökünde aşağıdaki kontrol zorunlu. Ortamı değiştirmeden
aynı Compose katmanları ve proje adı ile devam edin. DATABASE_URL yalnız
postgresql://sonlokma:<POSTGRES_PASSWORD>@db:5432/sonlokma_demo olmalı.
İki DB parolası birbirinden farklı 32–128 hex karakter olmalı. Preflight
hata verirse up, migrate, provision ve seed çalıştırmayın. Mevcut volume
beklenen proje ve volume etiketlerini taşımıyorsa silmeyin, incelemeye alın.

    node deploy/demo-preflight.mjs

    docker compose -p sonlokma-demo -f docker-compose.yml -f docker-compose.staging.yml -f docker-compose.demo.yml --env-file /dev/null config -q

Bu kontroller değerleri yazdırmaz. Compose içindeki ağsız preflight hizmeti de veritabanından önce tamamlanır. --no-deps kullanmayın. Uygulama başlamadan önce Node ek kontrol yapar.
Başarısızlıkta servisi açmayın. Migration ve provision çıkış kodları sıfır,
backend healthy olmalıdır. Caddyfile.demo için DEMO_HOST ve BACKEND_PORT
değerlerini eşleştirin. HTTPS sertifikasını, GET /health için 200 ve düz ok
yanıtını, /docs için 404 yanıtını kontrol edin.

Yalnız onaylı, çalışan sentetik prova ortamında şifreli TMPDIR ayarlayın ve
repo kökünden DEMO_REHEARSAL=synthetic-only sh deploy/demo-rehearsal.sh çalıştırın.
Bu işlem ayrı geçici DB'ye restore eder, migration ve altı sentetik tablo sayısını denetler ve demo
backend'i yeniden başlatır. İş verisi tutarlılığını ayrıca kontrol edin.
Başarısızlıkta trafik açmayın. Önceki doğrulanmış imaja dönmeden önce şema
uyumluluğunu kontrol edin. Volume silmeyin.

## APK ve bildirim kabulü (#135, #150, #154)

1. Şirketin onayladığı ayrı demo alan adıyla HTTPS üzerinden GET /health
   yanıtının 200 ve düz ok, /docs yanıtının 404 olduğunu harici ağdan denetleyin.
   Ters vekil, backend ile aynı makinede loopback portuna erişmeli. Yalnız admin
   statik dosyalarını ayrı, erişimi kısıtlı bir yola bağlayın. admin/session.mjs
   aynı origin üzerinde /api/v1 çağırır. Oturumsuz admin verisi dönmemeli.
2. APK için API_BASE_URL=https://<onaylı-demo-hostu>/api/v1, EMAIL_LOGIN=true
   kullanın. BANK_TRANSFER=true ancak demo bayrağı, gerçek sandbox yetkisi ve
   checkout bağlantısı onaylanınca kullanılmalı. Sunucu sırlarını APK içine
   koymayın. SMTP 587 STARTTLS veya 465 TLS, yetkili gönderen ve test kutusu
   ile kod, tekrar gönderme, süre aşımı ve yanlış kod denemelerini doğrulayın.
3. Bu Compose katmanında FCM_PROJECT_ID boş kalır. #140 ile doğrulanmış
   giriş e-postası ve #150 ile teslim worker modülü main'e alındı. Demo seed
   için #142'yi içeren bir ağaç kullanın. Worker başlangıcı ve kapanışı için
   #157 dahil edilene ve mobil hesap izolasyonu doğrulanana kadar teslim
   bildirimlerini kapalı tutun. Aktivasyon desteği bulunan bir sürümde yalnız
   demo ortamında PICKUP_NOTIFICATIONS_ENABLED=true ve ayrı FCM_PROJECT_ID
   kullanın. Android paket eşleşmesini doğrulayın. Firebase Admin için yalnız
   gönderim yetkili çalışma kimliği ve ADC kullanın. Kimlik dosyası gerekiyorsa
   sadece runtime'a salt okunur bağlayın. Repoya koymayın.
4. Ön planda A hesabıyla ödeme beklerken QR kapalı olmalı. Ödeme sonrası teslimde
   sunucu PICKED_UP döndürünce tek uyarı görülmeli. Aynı olayın tekrarı, farklı
   sipariş, ağ kesintisi, A çıkışından sonra B girişi ve eski token ile bildirimde
   yanlış teslim görünmemeli. Arka planda görünür bildirim beklemeyin. Uygulamaya
   dönünce durumu yeniden sorgulayın. FCM izni kapalı ve cihaz çevrimdışı iken de
   sunucu kaydı geçerli kalmalı. Gerçek cihaz kabulünü mock sonuçlarından ayrı tutun.
5. Restore provasında migration sayısına ek olarak sentetik sipariş, paket stok
   ve outbox adetlerini yeniden başlatma öncesi ve sonrası karşılaştırın. Uyuşmazlıkta
   trafiği açmayın. Deneme kayıtlarında OTP, URL, token ve cihaz bilgisi paylaşmayın.
