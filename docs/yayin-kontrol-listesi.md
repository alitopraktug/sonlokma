# v1.0.0 yayın kontrol listesi

Mağazaya çıkmadan önce tamamlanması gerekenler. Bir adım bitince kutusunu işaretleyip PR'ını ya da issue'sunu yazın. Durum 15 Aralık 2026 itibarıyladır.

## Engeller

Bunlar bitmeden uygulama gerçek kullanıcıya açılamaz.

| Adım | Sahibi | Takip | Durum |
| --- | --- | --- | --- |
| SMS sağlayıcısı seçilip bağlanması; şu an development dışında OTP `503` döner | Siret, sağlayıcı hesabı şirketten | #84, #85 | #85 ve #86 main'e birleşti; gerçek SMS sağlayıcısı bekleniyor |
| Ödeme: iyzico geri dönüşü #93'te; checkout başlangıcı (`/orders/{id}/checkout`) ve gerçek ödeme entegrasyon testleri açık | Yusuf | #19, #93 | Kısmen devam ediyor |
| İşletme paket yönetimi #92'de; işletme başvurusu (`/business/apply`) açık | Yusuf | #19, #92 | Kısmen devam ediyor |
| Sunucunun herkese açık HTTPS adresi ve alan adı | Yusuf, DNS şirketten | #22, #88 | Staging CI kontrolleri geçti; gerçek DNS ve HTTPS doğrulaması bekleniyor |
| Production sırlarının ayrı ve güçlü olması | Yusuf | #87 | Onaylandı, merge bekliyor |
| Askıda yemek uçtan uca doğrulaması: gerçek ödeme sonrası bağış → askı kaydı → tekrar gelen callback'te çift kayıt olmaması → başka kullanıcının claim'i → gerçek FCM bildirimi → A çıkış / B giriş izolasyonu. Test edilmeden tamamlandı sayılmaz | Siret, Yusuf | #18 | #93'te PostgreSQL üzerinde callback, claim ve tek bildirim kaydı doğrulandı; gerçek iyzico ve FCM ile deneme bekliyor |
| Checkout ödeme alıcısı bilgileri: elden teslimde shippingAddress kaynağı ve identityNumber gerekliliğinin iyzico ile teyidi | Yusuf | #49 | Açık |

## Şirketten gelecekler

- [ ] Google Play ve App Store hesaplarına davet (ekibin Gmail ve iCloud adresleri Ümit Bey'e gönderilecek)
- [ ] Android imzalama anahtarı ve güvenli saklama yeri
- [ ] SMS sağlayıcı hesabı ve gönderici adı (sender ID)
- [ ] iyzico sandbox erişimi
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
- [ ] Mac ve Xcode ile derleme, App Store Connect kaydı (ekipte Mac yok, Emircan bekleniyor)

iOS tarafı Emircan'ı bekliyor. İlk sürüm Android ile çıkar, iOS sonraki sürüme kalır.

## Sunucu

- [ ] Staging Compose ile ayağa kalkar, `/health` yalnızca içeriden 200 döner (#88)
- [ ] Veritabanı yedeği alınır ve geri yükleme denenir
- [ ] Firebase bildirim kimlik dosyası sunucuya güvenli şekilde konur

## Yayın günü

- [ ] `main` üzerindeki bütün kontroller yeşil
- [ ] `CHANGELOG.md` son haliyle güncellenir
- [ ] `v1.0.0` etiketi ve GitHub Release açılır
- [ ] Tanıtım sayfasındaki "yakında" butonları mağaza bağlantısıyla değiştirilir
