# İş süreçleri

Şemalar `main` dalındaki kurallara göre çizildi. Kural değişirse bu dosya aynı PR'da güncellenir.

## 1. Paketin yolculuğu

İşletme başvurusundan teslimata kadar ana akış [README'de](../README.md#nasıl-çalışır).

| Kural | Değer |
| --- | --- |
| Kartla ödemede stok ayırma süresi | 10 dakika |
| Havalede stok ayırma süresi (yalnız demo) | 60 dakika |
| Ayırma süresinin üst sınırı | Teslim saatinin bitişi |
| QR kodun geçerliliği | 2 dakika, teslim saatinin bitişini geçmez |
| Teslimi onaylayan | Paketi satan onaylı işletme |

## 2. Askıda yemek

```mermaid
flowchart TD
    A[Müşteri askıya paket bırakmak ister] --> B{Paket askıya uygun mu?}
    B -- Hayır --> C[Bağış başlatılmaz]
    B -- Evet --> D[Stok ayrılır ve ödeme beklenir]
    D --> E{Ödeme onaylandı mı?}
    E -- Hayır --> F[Süre dolunca stok geri açılır]
    E -- Evet --> G[(İşletmenin askı havuzu)]
    G --> H[Başka bir kullanıcı askıdan almak ister]
    H --> I{Bugün askıdan aldı mı?}
    I -- Evet --> J[Yarın tekrar deneyebilir]
    I -- Hayır --> K{İşletmede askı hakkı ve<br/>uygun paket var mı?}
    K -- Hayır --> L[Askıda paket yok mesajı]
    K -- Evet --> M[Ücretsiz sipariş oluşur]
    M --> N[QR kodla teslim alınır]
    M -.-> O[Bağışçı için bildirim kaydı oluşur]
```

- Askı hakkı pakete değil işletmeye aittir. O gün alınmazsa havuzda kalır.
- Bir kullanıcı günde en fazla bir askı paketi alabilir. Gün Türkiye saatine göre hesaplanır.
- Bağışta stok bir kez düşer, askıdan alırken yeniden düşmez.

## 3. Sipariş durumları

```mermaid
stateDiagram-v2
    state "Ödeme bekliyor" as Bekliyor
    state "Ödendi" as Odendi
    state "Teslim alındı" as Teslim
    state "Süresi doldu" as Doldu
    [*] --> Bekliyor: Satın alma veya bağış
    [*] --> Odendi: Askıdan alma
    Bekliyor --> Odendi: Ödeme onaylandı
    Bekliyor --> Doldu: Süre doldu, stok geri açıldı
    Odendi --> Teslim: QR veya kısa kod onaylandı
    Teslim --> [*]
    Doldu --> [*]
```

Bağış siparişi "Ödendi" durumunda kalır, çünkü paketi bağışçı değil askıdan alan kişi teslim alır.

## 4. Ödeme ve stok

```mermaid
sequenceDiagram
    actor M as Müşteri
    participant U as Uygulama
    participant S as SonLokma sunucusu
    participant O as Ödeme kuruluşu
    M->>U: Paketi ayır
    U->>S: Sipariş isteği
    S->>S: Stoğu kilitle ve ayır
    S-->>U: Sipariş ve son ödeme saati
    M->>O: Ödeme yap
    O-->>S: Ödeme sonucu
    S->>O: Sonucu doğrula
    alt Süre dolmadı ve tutar doğru
        S->>S: Siparişi ödendi yap
        S-->>U: Teslim kodu alınabilir
    else Süre doldu veya tutar farklı
        S->>S: İade kaydı aç (hedef)
    end
```

Aynı istek iki kez gelirse ikinci sipariş açılmaz. Şemadaki ödeme sonucu ve iade kaydı adımları hedeflenen davranıştır: ödeme başlatma ve iyzico geri dönüşü henüz `main` dalına bağlı değil, takibi [#19](https://github.com/alitopraktug/sonlokma/issues/19).

## Henüz karar verilmeyenler

- Ödenmiş ama teslim alınmamış paketin iade kuralı
- İşletmeden alınacak komisyon ve işletmeye ödeme takvimi
- Paket sorunlu çıkarsa şikâyet ve iade süreci
