# v1.0.0 yayın kontrol listesi

Mağazaya çıkmadan önce tamamlanması gerekenler. Bir adım bitince kutusunu işaretleyip PR'ını ya da issue'sunu yazın. Durum 15 Aralık 2026 itibarıyladır.

## Engeller

Bunlar bitmeden uygulama gerçek kullanıcıya açılamaz.

| Adım | Sahibi | Takip | Durum |
| --- | --- | --- | --- |
| SMS sağlayıcısı seçilip bağlanması; şu an development dışında OTP `503` döner | Siret, sağlayıcı hesabı şirketten | #84, #85 | PR onaylı, sağlayıcı bekleniyor |
| Ödeme başlatma ve iyzico geri dönüş uçları (`/orders/{id}/checkout`, `/payments/callback`) | Yusuf | #19 | Yapılacak |
| İşletme başvurusu ve paket uçları (`/business/apply`, `/business/packages`) | Yusuf | #19 | Yapılacak |
| Sunucunun herkese açık HTTPS adresi ve alan adı | Yusuf, DNS şirketten | #22, #88 | Staging hazırlanıyor |
| Production sırlarının ayrı ve güçlü olması | Yusuf | #87 | İncelemede |

## Şirketten gelecekler

- [ ] Google Play ve App Store hesaplarına davet (ekibin Gmail ve iCloud adresleri Ümit Bey'e gönderilecek)
- [ ] Android imzalama anahtarı ve güvenli saklama yeri
- [ ] iyzico canlı hesap anahtarları
- [ ] `sonlokma.truncgil.com` için DNS kaydı
- [ ] Gizlilik politikası: Trunçgil'in politika sayfası kullanılacak, Play Console'a adresi girilir

## Android sürümü

- [x] Android projesi ve CI'da kurulabilir APK (#81)
- [x] Uygulama ikonu (#83)
- [x] Sürüm `1.0.0+1`
- [ ] Release APK/AAB gerçek imzalama anahtarıyla, gerçek API adresiyle derlenir (`android` iş akışı, `api_base_url` girdisi)
- [ ] Harita OpenStreetMap ile, anahtar gerekmez (#96)
- [ ] Gerçek bir telefonda kurulum, giriş, satın alma, bağış, askıdan alma ve QR teslim denenir
- [ ] Play Console: uygulama adı, kısa ve uzun açıklama, ekran görüntüleri, gizlilik politikası adresi, veri güvenliği formu, içerik derecelendirmesi
- [ ] İlk olarak kapalı test kanalına yüklenir

## iOS sürümü

- [ ] `mobile/ios` projesi oluşturulur (şu an yok)
- [ ] Mac ve Xcode ile derleme (ekipte Mac yok; GitHub Actions macOS makinesi denenebilir), App Store Connect kaydı

iOS ilk sürüme yetişmezse Android ile çıkılır, iOS sonraki sürüme kalır.

## Sunucu

- [ ] Staging Compose ile ayağa kalkar, `/health` yalnızca içeriden 200 döner (#88)
- [ ] Veritabanı yedeği alınır ve geri yükleme denenir
- [ ] Firebase bildirim kimlik dosyası sunucuya güvenli şekilde konur

## Yayın günü

- [ ] `main` üzerindeki bütün kontroller yeşil
- [ ] `CHANGELOG.md` son haliyle güncellenir
- [ ] `v1.0.0` etiketi ve GitHub Release açılır
- [ ] Tanıtım sayfasındaki "yakında" butonları mağaza bağlantısıyla değiştirilir
