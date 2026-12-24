# Yerel servis kontrolü

Node 22 bulunan sunucuda depo kökünden `node deploy/probe.mjs` çalıştırın.
BACKEND_PORT, Caddy ve Compose ile aynı yerel port olmalı. Varsayılan 3000.
Bu kontrol görev zamanlayıcı kurmaz. Test için `node --test deploy/probe.test.mjs` çalıştırın.

- Çıkış 0 yalnız HTTP 200 ve status=ok olduğunda üretilir. Diğer sonuçlar 1 döndürür.
- Her çalıştırma UTC zaman, süre ve sınırlı hata sınıfı içeren tek JSON satırı üretir.
  Gövdeyi, telefonları, tokenları veya ortam değişkenlerini izleme servisine göndermeyin.
- Öneri olarak dakikada bir kontrol edin. Art arda üç hatada nöbetçiyi uyarın.
  Yeniden başlatmayı veya migration işlemini otomatik tetiklemeyin.
- configuration için portu, unreachable ve timeout için `docker compose ps` ve kaynakları,
  http ve invalid için son dağıtım ile uygulama sağlığını inceleyin.
  Logları yalnız yetkili ortamda, kısa zaman aralığıyla inceleyin.
- Staging ve üretim için ayrı hedefler, alarm kanalları ve erişim yetkileri tanımlayın.
  Dışarıdan /health açmayın. Sertifika süresi, disk, PostgreSQL, son yedek tarihi,
  ödeme uzlaştırma kuyruğu ve bildirim gecikmeleri ayrıca izlenmeli.
  Bu kontrol yalnızca uygulama sürecinin yanıtını ölçer.
