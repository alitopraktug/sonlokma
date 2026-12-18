# Play inceleme ortamı

Normal Compose ve staging dosyaları REVIEW_* değerlerini aktarmaz.
Bu katman yalnız #112'yi içeren, şirketçe onaylanmış, gerçek kullanıcılar ve
ödeme hesaplarından ayrılmış inceleme ortamı içindir. NODE_ENV=production
gereklidir. Varsayılan geliştirme modunu değiştirmez.

Örnek değişken adları (boş değerler etkinleştirmez)

```dotenv
REVIEW_PHONE=
REVIEW_OTP=
REVIEW_USER_ID=
```

Yetkili operatör üç değeri yalnız backend için korumalı ortamdan sağlamalı.
Ayrı, doğrulanmış CUSTOMER hesabının UUID'si, şirket kontrolündeki E.164
telefonu ve rastgele altı haneli kod kullanılmalı. ADMIN veya BUSINESS
hesabı, kişisel veri ve gerçek ödeme bağlantısı kullanılmamalı.
Sırları komut satırı argümanına, Git'e, CI çıktısına veya mobil pakete koymayın.
Docker yönetim erişimini sınırlandırın. Ortam değerleri yetkili operatörlerce okunabilir.

Yalnız doğrulama

```sh
docker compose -f docker-compose.yml -f docker-compose.staging.yml -f docker-compose.review.yml config --quiet
```

Eksik veya boş değer yapılandırmayı durdurur. Biçim ve kimlik eşleşmesini
#112 denetler. Sadece bu denetimin geçmesi girişin çalıştığını göstermez.
İzole kurulumda yanlış kod, süre, tekrar, rol ve normal SMS yolunu sınayın.
Kodları yalnız onaylı mağaza sorumlusuyla güvenli kanaldan paylaşın.

Kapatırken katmanı ve üç değişkeni çıkarıp backend kapsayıcısını yeniden
oluşturun. Eski kodu döndürün, gerekiyorsa demo hesabının oturumlarını
iptal edin. Önceden verilmiş tokenlar yalnız yapılandırma değişimiyle sonlanmaz.
