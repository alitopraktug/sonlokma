# SonLokma sunucu kurulumu

Boş bir Linux sunucuda SonLokma demosunu `https://sonlokma.truncgil.com` adresinde açar.

| Adres | Ne var |
| --- | --- |
| `/` | Tanıtım sayfası |
| `/api/v1` | Mobil uygulamanın bağlandığı API |
| `/health` | Sağlık kontrolü, `{"status":"ok"}` döner |

Bu kurulum deneme verisiyle çalışır. Gerçek para alınmaz, gerçek müşteri kaydı tutulmamalıdır.

## 1. Gerekenler

- Ubuntu 24.04 veya benzeri bir Linux sunucu. Öneri: 2 çekirdek, 4 GB bellek, 20 GB boş disk.
- `sonlokma.truncgil.com` için sunucunun IP adresine giden bir DNS A kaydı.
- Dışarıya açık 80 ve 443 portları. 3301 ve veritabanı portu dışarı açılmaz.
- Giriş kodlarını gönderecek SMTP hesabı (587 STARTTLS veya 465 TLS).
- Birbirinden farklı üç e-posta kutusu: demo müşteri, demo işletme, demo yönetici. Adresleri ekip özelden iletir.

Sunucuda şunlar kurulu olmalı:

| Araç | Sürüm | Kaynak |
| --- | --- | --- |
| Docker Engine ve Compose | Compose 2.17 veya üstü | https://docs.docker.com/engine/install/ |
| Node.js | 22 | https://nodejs.org/en/download |
| Caddy | 2 | https://caddyserver.com/docs/install |
| Git, OpenSSL, curl | dağıtımın sürümü | `sudo apt install git openssl curl` |

```sh
docker compose version
node --version
caddy version
```

## 2. Kodu indir

Aşağıdaki komutlar `root` olarak çalışır (`sudo -i`).

```sh
git clone https://github.com/alitopraktug/sonlokma.git /opt/sonlokma
cd /opt/sonlokma
```

## 3. Ayar dosyasını oluştur

```sh
sh deploy/demo.sh init
nano /etc/sonlokma/demo.env
```

`init` parolaları kendisi üretir. Sizin dolduracaklarınız:

| Alan | Değer |
| --- | --- |
| `SMTP_HOST`, `SMTP_USER`, `SMTP_PASSWORD` | SMTP hesabının bilgileri |
| `SMTP_PORT` | `587` veya `465` |
| `SMTP_FROM` | Yalnız adres, örneğin `sonlokma@sirket-alani.com` |
| `DEMO_CUSTOMER_EMAIL`, `DEMO_BUSINESS_EMAIL`, `DEMO_ADMIN_EMAIL` | Üç demo kutusu |

iyzico anahtarları şimdilik olduğu gibi kalabilir. Bu dosyayı repoya eklemeyin ve mesajla göndermeyin.

## 4. Başlat

```sh
sh deploy/demo.sh check
sh deploy/demo.sh start
sh deploy/demo.sh seed
curl http://127.0.0.1:3301/health
```

- `check` ayarları denetler, hiçbir şey başlatmaz. `Demo preflight passed` yazmalı.
- `start` veritabanını kurar ve backend'i açar. İlk seferde birkaç dakika sürebilir.
- `seed` demo hesaplarını, beş örnek işletmeyi ve bugünün paketlerini ekler. `Demo seed applied.` yazmalı.
- Son komut `{"status":"ok"}` dönmeli.

## 5. Alan adını ve HTTPS'i bağla

> **Önce okuyun:** Bu bölümdeki adımlar `/api/v1` adresini internete açar. Demo şu an e-postayla kayda açık, adresi bilen herkes yeni müşteri veya işletme hesabı açabilir. Kayıt izinli adres listesiyle sınırlanmadan ya da sunucuya erişim kısıtı konulmadan, bu kısıt denenip doğrulanmadan ve ekipten onay gelmeden aşağıdaki komutların hiçbirini çalıştırmayın. Bu uyarı Caddy, Nginx veya başka bir vekil, hangi yolu seçerseniz seçin geçerlidir.

**Sunucuda başka site yoksa:**

```sh
cp deploy/Caddyfile.sonlokma /etc/caddy/Caddyfile
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl reload caddy
```

Caddy sertifikayı kendisi alır ve yeniler.

**Caddy'de başka siteler varsa** mevcut dosyayı ezmeyin, `deploy/Caddyfile.sonlokma` içindeki bloğu dosyanın sonuna ekleyin.

**Nginx veya başka bir vekil kullanıyorsanız** `/api/v1/` ve `/health` isteklerini yolu değiştirmeden `http://127.0.0.1:3301` adresine yönlendirin, kalan istekler için `/opt/sonlokma/landing` klasörünü yayınlayın.

## 6. Dışarıdan kontrol et

Başka bir bilgisayardan:

```sh
curl https://sonlokma.truncgil.com/health
curl -i https://sonlokma.truncgil.com/api/v1/neighborhoods
```

İlki `{"status":"ok"}` döner. İkincisi giriş yapılmadığı için `401` döner, bu doğrudur. Tarayıcıda `https://sonlokma.truncgil.com` tanıtım sayfasını açmalı.

Bu üçü tamamsa kurulum bitti. Ekibe haber verin, demo uygulaması bu adresle derlenecek.

## Uygulama nasıl denenir

1. Ekipten gelen demo APK'yı Android telefona kurun.
2. Demo müşteri e-postasıyla giriş yapın. Kod e-postaya gelir, 3 dakika geçerlidir.
3. Örnek paketleri keşfedin ve birini ayırın.
4. İşletme tarafı için çıkış yapıp demo işletme e-postasıyla girin.

5. Ödeme adımında **Deneme ödemesi** sayfası açılır. Para çekilmez, kart bilgisi istenmez. **Ödenmiş say** düğmesi siparişi onaylar ve QR kodu açılır.
6. QR kodunu ikinci bir telefonda demo işletme hesabıyla okutup teslimi deneyin.

Deneme ödemesi `DEMO_PAYMENT_ENABLED` ayarıyla açılır. `init` bu ayarı yeni kurulumlarda açık yazar. Ayar dosyası daha önce oluşturulduysa içine `DEMO_PAYMENT_ENABLED='true'` satırını ekleyip `sh deploy/demo.sh start` çalıştırın. iyzico sandbox bağlanınca `'false'` yapın. Bu ayar demo dışındaki ortamlarda çalışmaz.

Bildirimler bu kurulumda kapalıdır.

## Günlük işler

Tüm komutlar `/opt/sonlokma` içinde çalışır.

| İş | Komut |
| --- | --- |
| Durumu gör | `sh deploy/demo.sh status` |
| Son kayıtları gör | `sh deploy/demo.sh logs` |
| Bugünün paketlerini ekle | `sh deploy/demo.sh seed` |
| Durdur (veri kalır) | `sh deploy/demo.sh stop` |
| Yeniden başlat | `sh deploy/demo.sh start` |
| Yeni sürüme geç | `git pull --ff-only && sh deploy/demo.sh start` |

Örnek paketler gece yarısı biter. Her sabah yenilensin isterseniz `crontab -e` ile ekleyin (sunucu saat dilimine göre):

```cron
PATH=/usr/local/bin:/usr/bin:/bin
0 8 * * * cd /opt/sonlokma && sh deploy/demo.sh seed
```

`command -v node` başka bir klasör gösteriyorsa onu da `PATH` satırına ekleyin.

`docker compose down --volumes` çalıştırmayın, veritabanını siler.

## Sorun giderme

| Belirti | Bakılacak yer |
| --- | --- |
| `Boş alanlar: ...` | `/etc/sonlokma/demo.env` içinde yazılan alanları doldurun |
| `Demo preflight failed` | Docker çalışıyor mu, `SMTP_PORT` 587 veya 465 mi, `SMTP_FROM` yalnız adres mi |
| `Demo seed failed` | Üç demo e-postası farklı mı. Adresler ilk `seed` sonrasında değiştirilemez |
| `/health` sunucuda çalışıyor, dışarıdan çalışmıyor | DNS kaydı, 80 ve 443 portları, `systemctl status caddy` |
| Dışarıdan `502` | `sh deploy/demo.sh status` ile backend'in `healthy` olduğuna bakın |
| Giriş kodu gelmiyor | SMTP bilgileri, istenmeyen posta klasörü, sunucudan SMTP portuna çıkış izni |

## Canlı yayına geçerken

Mağaza sürümü de `https://sonlokma.truncgil.com/api/v1` adresini kullanacak. Canlıya geçmeden önce bu demo kapatılır ve ayrı, boş bir veritabanıyla üretim kurulumu yapılır (`deploy/production.md`). Demo verisi ve parolaları canlıya taşınmaz.
