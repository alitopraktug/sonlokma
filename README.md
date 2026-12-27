<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/logo-koyu.png">
    <img src="docs/brand/logo-acik.png" alt="SonLokma" width="420">
  </picture>
</p>

<p align="center"><strong>Gün sonunda kalan yemek çöpe gitmesin.</strong></p>

<p align="center">
  <a href="https://github.com/alitopraktug/sonlokma/actions/workflows/backend.yml"><img src="https://github.com/alitopraktug/sonlokma/actions/workflows/backend.yml/badge.svg?branch=main" alt="Backend testleri"></a>
  <a href="https://github.com/alitopraktug/sonlokma/actions/workflows/mobile.yml"><img src="https://github.com/alitopraktug/sonlokma/actions/workflows/mobile.yml/badge.svg?branch=main" alt="Mobil testleri"></a>
</p>

<p align="center">
  <a href="https://sonlokma.truncgil.com">Tanıtım sayfası</a> ·
  <a href="docs/is-surecleri.md">İş süreçleri</a> ·
  <a href="docs/development.md">Development guide (English)</a>
</p>

SonLokma; fırın, kafe, lokanta ve marketlerin gün sonunda satamadığı yemekleri indirimli sürpriz pakete dönüştüren mobil uygulamadır. Müşteri yakınındaki paketi ayırır, öder ve QR kodla işletmeden teslim alır. İsterse bir paketi de askıya bırakır.

| Kim | Ne kazanır |
| --- | --- |
| **İşletme** | Çöpe gidecek üründen gelir elde eder, yeni müşteriye ulaşır |
| **Müşteri** | Mahallesindeki yemeği daha uygun fiyata alır |
| **İhtiyaç sahibi** | Askıdaki paketi ücretsiz teslim alır |

## Ekranlar

| Keşfet | Paket | Teslim fişi |
| :---: | :---: | :---: |
| <img src="docs/screenshots/kesfet-vitrin.png" alt="Yakındaki paketlerin listesi" width="230"> | <img src="docs/screenshots/paket-detay.png" alt="Paket ayrıntısı" width="230"> | <img src="docs/screenshots/teslim-fisi.png" alt="QR kodlu teslim fişi" width="230"> |

Ekranlardaki işletmeler ve fiyatlar örnektir.

## Nasıl çalışır

```mermaid
flowchart TD
    subgraph HAZIRLIK["1 · İşletme hazırlığı"]
        A[İşletme başvurur] --> B{Yönetici onayladı mı?}
        B -- Hayır --> C[Başvuru reddedilir]
        B -- Evet --> D[Gün sonunda kalan ürünü<br/>paket olarak yayınlar]
    end

    subgraph SATIS["2 · Satın alma"]
        E[Müşteri yakınındaki paketi bulur] --> F{Stok var mı?}
        F -- Hayır --> G[Paket tükendi]
        F -- Evet --> H[Paket 10 dakika ayrılır]
        H --> I{Süresinde ödendi mi?}
        I -- Hayır --> J[Stok yeniden satışa açılır]
        I -- Evet --> K[Sipariş onaylanır]
    end

    subgraph TESLIM["4 · Teslim"]
        L[Müşteri teslim saatinde<br/>QR veya kısa kodu gösterir] --> M{Kod geçerli mi?}
        M -- Hayır --> N[Teslim yapılmaz,<br/>kod yenilenebilir]
        M -- Evet --> O([Paket teslim edildi])
    end

    subgraph ASKI["3 · Askıda yemek"]
        P[(Askı havuzu)] --> R[İhtiyacı olan biri<br/>ücretsiz alır]
    end

    D --> E
    K -- Kendisi için --> L
    K -- Askı için --> P
    R --> L

    classDef sonuc fill:#3B3F22,stroke:#3B3F22,color:#F6EFE2
    classDef karar fill:#D9BE91,stroke:#B4532A,color:#3B3F22
    class O sonuc
    class B,F,I,M karar
```

Askıda yemek, sipariş durumları ve ödeme akışı [iş süreçleri](docs/is-surecleri.md) belgesinde ayrıntılı anlatılır.

## Durum

Uygulama henüz mağazada değil ve gerçek ödeme almıyor.

| Bölüm | Durum |
| --- | --- |
| Paket keşfi, sipariş ve stok ayırma | Hazır |
| QR kod ve kısa kodla teslim (backend) | Hazır |
| Askıda yemek (backend) | Hazır, gerçek ödemeyle denenmedi |
| Tanıtım sayfası | Yayında |
| İşletme başvurusu ve işletme ekranları | Geliştiriliyor |
| Ödeme bağlantısı (iyzico) | Geliştiriliyor |
| Google Play yayını | Hazırlanıyor |

Kalan işler [yayın kontrol listesinde](docs/yayin-kontrol-listesi.md).

## Mimari

```mermaid
flowchart LR
    M[Mobil uygulama<br/>Flutter] --> API[API<br/>Node.js · Express]
    Y[Yönetim paneli] --> API
    API --> DB[(PostgreSQL)]
    API -.-> O[iyzico<br/>ödeme]
    API -.-> F[Firebase<br/>bildirim]
    API -.-> E[E-posta veya SMS<br/>giriş kodu]
```

Kesik çizgiler dış servislerdir. Canlı ortamda henüz doğrulanmadılar.

| Klasör | İçerik |
| --- | --- |
| [`mobile`](mobile/README.md) | Müşteri ve işletme uygulaması |
| [`backend`](docs/development.md) | API, veritabanı ve arka plan işleri |
| [`admin`](admin/README.md) | İşletme onay paneli |
| [`api-contract`](api-contract/openapi.draft.yaml) | Ortak API sözleşmesi |
| [`deploy`](deploy/KURULUM.md) | Demo sunucusu kurulumu, [canlı ortam, yedek ve izleme](deploy/production.md) |
| `landing` | Tanıtım sayfası |
| [`docs`](docs/design/README.md) | Tasarım ve ürün belgeleri |

## Geliştirme

```sh
cp .env.example .env
docker compose up --build --wait
```

Önce `.env` içindeki parola ve gizli anahtarları doldurun. Ayrıntılar [geliştirme rehberinde](docs/development.md), ekip kuralları [katkı rehberinde](CONTRIBUTING.md).

## Ekip

| Kişi | Alan |
| --- | --- |
| [Toprak](https://github.com/alitopraktug) | Müşteri uygulaması, tasarım, yayın |
| [Siret](https://github.com/siretulasli) | Backend ve veritabanı |
| [Yusuf](https://github.com/RuzgarTugtek) | Ödeme, işletme uygulaması, sunucu |

## Kullanım hakkı

Bu ticari bir projedir ve açık kaynak lisansı yoktur. Kod ve görseller izin alınmadan kopyalanamaz, dağıtılamaz veya ticari olarak kullanılamaz.
