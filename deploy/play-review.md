# Play inceleme ortamı

Normal Compose ve staging dosyaları REVIEW_* değerlerini aktarmaz.
Bu katman yalnız #112'yi içeren, şirketçe onaylanmış, gerçek kullanıcılar ve
ödeme hesaplarından ayrılmış inceleme ortamı içindir. NODE_ENV=production
gereklidir. Varsayılan geliştirme modunu değiştirmez.

Örnek değişken adları (boş değerler etkinleştirmez)

```dotenv
REVIEW_PHONE=
REVIEW_EMAIL=
REVIEW_OTP=
REVIEW_USER_ID=
```

Yetkili operatör üç değeri yalnız backend için korumalı ortamdan sağlamalı.
Ayrı, aktif CUSTOMER hesabının UUID'si, şirket kontrolündeki E.164 telefonu
veya giriş e-postası (yalnız biri) ve rastgele altı haneli kod kullanılmalı.
E-posta, hesabın loginEmail alanıyla aynı olmalı. Telefon doğrulaması olmayan
e-posta hesabı yalnız APP_ENV=demo olan izole demo katmanında çalışır;
normal staging veya production kimlik politikası değişmez. ADMIN veya BUSINESS
hesabı, kişisel veri ve gerçek ödeme bağlantısı kullanılmamalı.
Sırları komut satırı argümanına, Git'e, CI çıktısına veya mobil pakete koymayın.
Docker yönetim erişimini sınırlandırın. Ortam değerleri yetkili operatörlerce okunabilir.

Yalnız doğrulama

```sh
docker compose -f docker-compose.yml -f docker-compose.staging.yml -f docker-compose.review.yml config --quiet
```

Eksik kod veya hesap ID Compose yapılandırmasını durdurur. Telefon ve e-postadan
yalnız biri dolu olmalı; ikisi de boş veya ikisi de doluysa backend inceleme
girişini kapalı tutar. Biçim ve kimlik eşleşmesini backend denetler. Sadece bu denetimin geçmesi girişin çalıştığını göstermez.
İzole kurulumda yanlış kod, süre, tekrar, rol ve normal giriş yolunu sınayın.
Kodları yalnız onaylı mağaza sorumlusuyla güvenli kanaldan paylaşın.

Kapatırken katmanı ve tüm REVIEW_* değişkenlerini çıkarıp backend kapsayıcısını yeniden
oluşturun. Eski kodu döndürün, gerekiyorsa demo hesabının oturumlarını
iptal edin. Önceden verilmiş tokenlar yalnız yapılandırma değişimiyle sonlanmaz.
