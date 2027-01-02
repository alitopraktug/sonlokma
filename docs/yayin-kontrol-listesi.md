# v1.0.0 yayın kontrol listesi

Mağazaya çıkmadan önce tamamlanması gerekenler. Bir adım bitince kutusunu işaretleyip PR'ını ya da issue'sunu yazın. Durum 24 Aralık 2026 itibarıyladır.

İlk sürüm e-posta koduyla girişle çıkar; SMS sonraya kalır. E-postayla girenlerden iletişim numarası istenir, bu numara doğrulanmış kimlik sayılmaz.

## Önce demo

Canlı hesaplar gelmeden akışı baştan sona göstermek için (#136).

| Adım | Sahibi | Takip | Durum |
| --- | --- | --- | --- |
| Demo sunucusu, HTTPS ve SMTP | Yusuf, erişim şirketten | #130, #144, #171 | Kurulumu şirket yapacak; #144 ve kurulum rehberi (#171) birleşmeyi bekliyor |
| Demo kaydını izinli e-postalarla sınırlamak. Bitmeden sunucu herkese açılmaz | Siret | #171 | Açık |
| Havale/EFT ödemesi (iyzico sandbox) | Yusuf | #129, #93, #102, #145 | Taslak; rezervasyon süresi (#141) main'de |
| İşletme akışı: başvuru, siparişler, askı havuzu, gün sonu | Yusuf | #131, #100, #101, #110, #113, #119, #120 | Ekranlar taslakta, backend uçları açık |
| Demo APK ve gerçek telefonda deneme | Toprak | #135, #166 | Sunucuyu bekliyor |

## Engeller

Bunlar bitmeden uygulama gerçek kullanıcıya açılamaz.

| Adım | Sahibi | Takip | Durum |
| --- | --- | --- | --- |
| Yayında e-posta girişi | Siret | #160, #165 | Taslak; ayar varsayılan olarak kapalı |
| Ödeme başlatma, QR teslim ve yönetim paneli girişinin e-posta kimliğini yayında da kabul etmesi. Bitmeden e-posta girişi yayında açılmaz | Yusuf | #165 | Açık |
| İletişim numarasının sunucuda saklanması | Siret | #160, #164 | İncelemede; mobil ekran (#162) main'de |
| Ödeme: checkout başlatma, iyzico geri dönüşü ve gerçek ödeme denemesi | Yusuf | #19, #93, #102, #145 | Taslak |
| Checkout alıcı bilgileri: elden teslimde adres kaynağı, kimlik numarası ve telefon gerekliliğinin iyzico ile teyidi | Yusuf | #49 | Açık |
| İşletme başvurusu (`/business/apply`) | Yusuf | #19, #100, #101 | Kontrat onaylı, backend taslak |
| Sunucunun herkese açık HTTPS adresi ve alan adı | Yusuf, DNS şirketten | #22 | Staging hazırlığı (#88) main'de; gerçek DNS ve HTTPS bekleniyor |
| Askıda yemek uçtan uca doğrulaması: gerçek ödeme sonrası bağış → askı kaydı → tekrar gelen callback'te çift kayıt olmaması → başka kullanıcının claim'i → gerçek FCM bildirimi → A çıkış / B giriş izolasyonu. Test edilmeden tamamlandı sayılmaz | Siret, Yusuf | #18 | Gerçek iyzico ve FCM ile deneme bekliyor |

## Şirketten gelecekler

- [x] Google Play hesabına davet
- [ ] App Store hesabına davet (iOS sürümüyle birlikte)
- [ ] Android imzalama anahtarı ve güvenli saklama yeri
- [ ] Demo için sunucu erişimi ve alt alan adı
- [ ] SMTP hesabı ve gönderen adresi (giriş kodları için)
- [ ] SMS sağlayıcı hesabı ve gönderici adı (ilk sürüm için gerekli değil, #84)
- [ ] iyzico sandbox erişimi
- [ ] iyzico canlı hesap anahtarları
- [ ] `sonlokma.truncgil.com` için DNS kaydı
- [ ] Gizlilik politikası: Trunçgil'in politika sayfası kullanılacak, Play Console'a adresi girilir

## Android sürümü

- [x] Android projesi ve CI'da kurulabilir APK (#81)
- [x] Uygulama ikonu (#83)
- [x] Sürüm `1.0.0+1`
- [ ] Release APK/AAB gerçek imzalama anahtarıyla, gerçek API adresiyle derlenir (`android` iş akışı; #108)
- [x] Harita OpenStreetMap ile, anahtar gerekmez (#97)
- [ ] Gerçek bir telefonda kurulum, e-postayla giriş, iletişim numarası, satın alma, bağış, askıdan alma ve QR teslim denenir
- [ ] Play Console: uygulama adı, kısa ve uzun açıklama, ekran görüntüleri, gizlilik politikası adresi, veri güvenliği formu (iletişim numarası dahil), içerik derecelendirmesi, inceleme hesabı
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
