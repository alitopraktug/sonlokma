# Değişiklik günlüğü

Sürümler [Semantic Versioning](https://semver.org/lang/tr/) kurallarına göre numaralanır. Parantez içindeki numaralar birleşen PR'lardır.

## [1.0.0] - 2026-12-16 (hazırlanıyor)

İlk sürüm. Mağazaya çıkmadan önce kalan adımlar [yayın kontrol listesinde](docs/yayin-kontrol-listesi.md).

### Müşteri uygulaması (Flutter)

- Telefon ve SMS koduyla giriş, ilk girişte ad, rol seçimi ve KVKK onayı (#38, #40, #28)
- Akşam vitrini olarak tasarlanan keşfet ekranı, mahalle seçimi ve yalnızca askıdaki paketler filtresi (#72, #44)
- Paket detayı: içerik notu, alerjenler ve askı bilgisi (#46)
- Satın alma, ödeme ekranı ve yarım kalan ödemeye devam etme (#3, #28, #33)
- Askıya paket bırakma ve askıdan ücretsiz alma (#50)
- QR kodlu teslim fişi ve sipariş geçmişi (#53)
- Bildirim cihaz kaydı, çıkışta kaldırma (#60)
- Marka renkleri, fontları, fotoğrafsız paketler için çizimler ve Android uygulama ikonu (#30, #36, #64, #65, #83)

### İşletme uygulaması (Flutter)

- İşletme kabuğu, telefon ile giriş bileşenleri ve paket oluşturma formu (#34, #37, #42, #69)
- Paket önizleme, askı yönetimi ve QR ile teslim okutma (#45, #51, #56)

### Backend (Express, Prisma, PostgreSQL)

- Telefon OTP, JWT ve yenileme token rotasyonu (#35, #39)
- Katalog, stok rezervasyonu ve siparişler (#43)
- Askıda yemek: bağış, günlük sınırla alım, teslim saatleri arasında devir ve bağışçıya bildirim (#47, #52, #57)
- iyzico sandbox ödeme doğrulaması (#48)
- Güvenli QR teslim doğrulaması (#55, #58)
- Profil, sosyal etki ve KVKK hesap silme (#74, #76)
- Denetim kaydı tutulan işletme onayları (#75, #77)
- Scalar ile API belgesi `/docs` adresinde (#32, #59, #70)

### Altyapı ve kalite

- GitHub Actions ile mobil, backend ve dağıtım kontrolleri (#7)
- Docker Compose ile yerel kurulum ve staging hazırlığı (#31, #61)
- Satın alma, bağış ve askıdan alma için uçtan uca testler, ödenen bağışın QR akışına girmemesi (#79)
- Android projesi ve CI'da kurulabilir APK (#81)
- Tanıtım sayfası (#63)

### Bilinen eksikler

- SMS sağlayıcısı bağlı değil; development dışında kod gönderimi `503` döner.
- İşletme başvurusu, işletme paket uçları ve ödeme başlatma/geri dönüş uçları backend'de henüz yayında değil.
- iOS projesi yok; ilk sürüm Android ile çıkacak.
