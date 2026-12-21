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

    docker compose -p sonlokma-demo -f docker-compose.yml -f docker-compose.staging.yml -f docker-compose.demo.yml --env-file /dev/null config -q

Bu kontrol değerleri yazdırmaz. Uygulama başlamadan önce Node ek kontrol yapar.
Başarısızlıkta servisi açmayın. Migration ve provision çıkış kodları sıfır,
backend healthy olmalıdır. Caddyfile.demo için DEMO_HOST ve BACKEND_PORT
değerlerini eşleştirin. HTTPS sertifikasını, GET /health için 200 ve düz ok
yanıtını, /docs için 404 yanıtını kontrol edin.

Yalnız onaylı, çalışan sentetik prova ortamında şifreli TMPDIR ayarlayın ve
repo kökünden DEMO_REHEARSAL=synthetic-only sh deploy/demo-rehearsal.sh çalıştırın.
Bu işlem ayrı geçici DB'ye restore eder, migration sayısını denetler ve demo
backend'i yeniden başlatır. İş verisi tutarlılığını ayrıca kontrol edin.
Başarısızlıkta trafik açmayın. Önceki doğrulanmış imaja dönmeden önce şema
uyumluluğunu kontrol edin. Volume silmeyin.
