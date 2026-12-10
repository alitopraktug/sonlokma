// Snapshot of api-contract/openapi.draft.yaml for backend-only images.
export const draftYaml = `# ─────────────────────────────────────────────────────────────────────────────
# SonLokma API kontratı — TASLAK (issue #11)
# Kaynak: Proje brifi Bölüm 6 (25 Kasım 2026). Kampüs/öğrenci/e-posta girişi kaldırıldı.
# "x-contract-change: true" işaretli alanlar brifte olmayan önerilerdir; ekiple konuşulmalı.
# Para alanları tam sayı kuruş; tarihler ISO 8601 UTC.
# Prism mock: npx @stoplight/prism-cli mock api-contract/openapi.draft.yaml (port 4010)
# ─────────────────────────────────────────────────────────────────────────────
openapi: 3.0.3
info:
  title: SonLokma API
  version: 0.2.0-draft
servers:
  - url: http://localhost:3000/api/v1
  - url: http://localhost:4010
security:
  - bearer: []

paths:
  # ── Auth (Siret) ───────────────────────────────────────────────────────────
  /auth/otp/send:
    post:
      tags: [auth]
      security: []
      summary: SMS ile 6 haneli kod gönderir (3 dk geçerli, aynı numaraya 60 sn'de bir)
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [phone]
              properties:
                phone: { $ref: '#/components/schemas/Phone' }
      responses:
        '204': { description: Kod gönderildi }
        '400': { $ref: '#/components/responses/Error' }
        '429': { $ref: '#/components/responses/Error' }

  /auth/otp/verify:
    post:
      tags: [auth]
      security: []
      summary: Kodu doğrular; 5 hatalı denemede 15 dk kilit. İlk girişte ad + KVKK onayı alınır.
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [phone, code]
              properties:
                phone: { $ref: '#/components/schemas/Phone' }
                code: { type: string, pattern: '^[0-9]{6}$', example: '482913' }
                name: { type: string, example: Ayşe }
                role: { $ref: '#/components/schemas/Role' }
                kvkkAccepted: { type: boolean, example: true }
      responses:
        '200':
          description: Giriş başarılı
          content:
            application/json:
              schema:
                type: object
                required: [accessToken, refreshToken, user, isNewUser]
                properties:
                  accessToken: { type: string }
                  refreshToken: { type: string }
                  user: { $ref: '#/components/schemas/User' }
                  isNewUser: { type: boolean, example: false }
        '400': { $ref: '#/components/responses/Error' }
        '429': { $ref: '#/components/responses/Error' }

  /auth/refresh:
    post:
      tags: [auth]
      security: []
      summary: Refresh token rotation; eski refresh token geçersiz olur
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [refreshToken]
              properties:
                refreshToken: { type: string }
      responses:
        '200':
          description: Yeni token çifti
          content:
            application/json:
              schema: { $ref: '#/components/schemas/TokenPair' }
        '401': { $ref: '#/components/responses/Error' }

  # ── Kullanıcı (Siret) ──────────────────────────────────────────────────────
  /users/me:
    get:
      tags: [users]
      summary: Profil + sosyal etki
      responses:
        '200':
          description: Profil
          content:
            application/json:
              schema:
                allOf:
                  - $ref: '#/components/schemas/User'
                  - type: object
                    required: [impact]
                    properties:
                      impact: { $ref: '#/components/schemas/Impact' }
        '401': { $ref: '#/components/responses/Error' }
    patch:
      tags: [users]
      summary: Ad ve e-posta güncelleme
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                name: { type: string }
                email: { type: string, format: email, nullable: true }
      responses:
        '200':
          description: Güncel profil
          content:
            application/json:
              schema: { $ref: '#/components/schemas/User' }
        '400': { $ref: '#/components/responses/Error' }
    delete:
      tags: [users]
      summary: KVKK hesap silme (soft delete + anonimleştirme)
      responses:
        '204': { description: Hesap silindi }
        '401': { $ref: '#/components/responses/Error' }

  /users/me/device-token:
    post:
      tags: [users]
      summary: FCM cihaz token'ı kaydı
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [token]
              properties:
                token: { type: string }
      responses:
        '204': { description: Kaydedildi }
        '401': { $ref: '#/components/responses/Error' }
    delete:
      tags: [users]
      summary: Bu hesaba bağlı FCM cihaz kaydını kaldır
      description: Oturum kapatılırken erişim tokenı silinmeden önce çağrılır. İstek aynı cihaz tokenı ile güvenle tekrarlanabilir.
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [token]
              properties:
                token: { type: string, minLength: 1, maxLength: 4096, pattern: '^\\S+$' }
      responses:
        '204': { description: Bu hesaba ait cihaz kaydı kaldırıldı veya zaten yok }
        '400': { $ref: '#/components/responses/Error' }
        '401': { $ref: '#/components/responses/Error' }

  # ── Mahalle (Siret) ────────────────────────────────────────────────────────
  /neighborhoods:
    get:
      tags: [neighborhoods]
      summary: Konum izni yoksa mahalle seçimi için arama
      parameters:
        - { name: q, in: query, schema: { type: string }, example: Cafer }
        - { name: city, in: query, schema: { type: string }, example: İstanbul }
      responses:
        '200':
          description: Mahalleler
          content:
            application/json:
              schema:
                type: array
                items: { $ref: '#/components/schemas/Neighborhood' }
        '401': { $ref: '#/components/responses/Error' }

  # ── Paket (Siret) ──────────────────────────────────────────────────────────
  /packages/nearby:
    get:
      tags: [packages]
      summary: Yakındaki paketler. lat+lng veya neighborhoodId zorunlu.
      parameters:
        - { name: lat, in: query, schema: { type: number }, example: 40.9876 }
        - { name: lng, in: query, schema: { type: number }, example: 29.0261 }
        - { name: neighborhoodId, in: query, schema: { type: string, format: uuid } }
        - { name: radius, in: query, description: metre, schema: { type: integer, default: 2000 } }
        - { name: category, in: query, schema: { $ref: '#/components/schemas/Category' } }
        - { name: maxPrice, in: query, description: kuruş, schema: { type: integer } }
        - { name: suspendedOnly, in: query, schema: { type: boolean, default: false } }
        - $ref: '#/components/parameters/Cursor'
      responses:
        '200':
          description: Paket listesi
          content:
            application/json:
              schema:
                type: object
                required: [items, nextCursor]
                properties:
                  items:
                    type: array
                    items: { $ref: '#/components/schemas/NearbyPackage' }
                  nextCursor: { type: string, nullable: true }
        '400': { $ref: '#/components/responses/Error' }

  /packages/{id}:
    get:
      tags: [packages]
      summary: Paket detayı + işletme + askıda paket sayısı
      parameters:
        - { name: id, in: path, required: true, schema: { type: string, format: uuid } }
      responses:
        '200':
          description: Detay
          content:
            application/json:
              schema: { $ref: '#/components/schemas/PackageDetail' }
        '404': { $ref: '#/components/responses/Error' }

  # ── Sipariş (Siret) ────────────────────────────────────────────────────────
  /orders:
    post:
      tags: [orders]
      summary: Paketi 10 dk ayırır (PENDING_PAYMENT)
      parameters:
        - $ref: '#/components/parameters/IdempotencyKey'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [packageId, quantity]
              properties:
                packageId: { type: string, format: uuid }
                quantity: { type: integer, minimum: 1, example: 1 }
      responses:
        '201':
          description: Sipariş oluştu
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Order' }
        '409': { $ref: '#/components/responses/Error' }

  /orders/me:
    get:
      tags: [orders]
      summary: Siparişlerim (PURCHASE, DONATION, CLAIM)
      parameters:
        - { name: type, in: query, schema: { $ref: '#/components/schemas/OrderType' } }
        - $ref: '#/components/parameters/Cursor'
      responses:
        '200':
          description: Liste
          content:
            application/json:
              schema:
                type: object
                required: [items, nextCursor]
                properties:
                  items:
                    type: array
                    items: { $ref: '#/components/schemas/Order' }
                  nextCursor: { type: string, nullable: true }
        '401': { $ref: '#/components/responses/Error' }

  /orders/{id}:
    get:
      tags: [orders]
      summary: Sipariş detayı (ödeme sonucu polling ile buradan doğrulanır)
      parameters:
        - { name: id, in: path, required: true, schema: { type: string, format: uuid } }
      responses:
        '200':
          description: Detay
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Order' }
              example:
                id: 5b1f0c3e-2d7a-4a8e-9c11-0f2e6d4b7a10
                userId: 0e8c1a52-6a8b-4f6d-8a07-55a2c4e1d903
                packageId: 9a3e5c71-1b2d-4c4e-8f60-3d7b2a9e1c45
                type: PURCHASE
                quantity: 1
                totalPrice: 8990
                status: PAID
                reservationExpiresAt: '2026-12-03T17:10:00Z'
                createdAt: '2026-12-03T17:00:00Z'
                pickedUpAt: null
        '404': { $ref: '#/components/responses/Error' }

  # ── Ödeme (Yusuf) ──────────────────────────────────────────────────────────
  /orders/{id}/checkout:
    post:
      tags: [payments]
      summary: iyzico ödeme formu adresi döner (WebView)
      parameters:
        - { name: id, in: path, required: true, schema: { type: string, format: uuid } }
      responses:
        '200':
          description: Ödeme sayfası
          content:
            application/json:
              schema:
                type: object
                required: [paymentPageUrl]
                properties:
                  paymentPageUrl: { type: string, format: uri }
        '409': { $ref: '#/components/responses/Error' }

  /payments/callback:
    post:
      tags: [payments]
      security: []
      summary: iyzico dönüşü; imza doğrulanır, sipariş PAID olur. Mobil bu sonuca değil polling'e güvenir.
      requestBody:
        required: true
        content:
          application/x-www-form-urlencoded:
            schema:
              type: object
              properties:
                token: { type: string }
      responses:
        '200': { description: İşlendi }
        '400': { $ref: '#/components/responses/Error' }

  # ── Askıda yemek ve bağış (Siret kayıt + Yusuf ödeme) ──────────────────────
  /donations:
    post:
      tags: [donations]
      summary: Tek ödemede 1–10 askı bağışı. type=DONATION sipariş; ödeme onayında N SuspendedMeal kaydı oluşur.
      parameters:
        - $ref: '#/components/parameters/IdempotencyKey'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [packageId, quantity]
              properties:
                packageId: { type: string, format: uuid }
                quantity: { type: integer, minimum: 1, maximum: 10, example: 3 }
      responses:
        '201':
          description: DONATION siparişi (PENDING_PAYMENT); ödeme /orders/{id}/checkout ile
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Order' }
        '400': { $ref: '#/components/responses/Error' }
        '409': { $ref: '#/components/responses/Error' }

  /donations/me:
    get:
      tags: [donations]
      summary: Bağışlarım. Bağışçı alanın kimliğini görmez.
      parameters:
        - $ref: '#/components/parameters/Cursor'
      responses:
        '200':
          description: Özet + liste
          content:
            application/json:
              schema:
                type: object
                required: [total, claimed, pending, items, nextCursor]
                properties:
                  total: { type: integer, example: 10 }
                  claimed: { type: integer, example: 7 }
                  pending: { type: integer, example: 3 }
                  items:
                    type: array
                    items: { $ref: '#/components/schemas/SuspendedMeal' }
                  nextCursor: { type: string, nullable: true }
        '401': { $ref: '#/components/responses/Error' }

  /suspended/claim:
    post:
      tags: [donations]
      summary: Askıdan ücretsiz paket alır (günde 1, TR saati). type=CLAIM, doğrudan PAID.
      parameters:
        - $ref: '#/components/parameters/IdempotencyKey'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [businessId]
              properties:
                businessId: { type: string, format: uuid }
      responses:
        '201':
          description: CLAIM siparişi (PAID)
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Order' }
        '403': { description: Telefon doğrulanmamış, $ref: '#/components/responses/Error' }
        '409': { description: CLAIM_LIMIT_REACHED veya NO_SUSPENDED_AVAILABLE, $ref: '#/components/responses/Error' }

  # ── QR teslim (Yusuf) ──────────────────────────────────────────────────────
  /orders/{id}/qr:
    get:
      x-contract-change: true
      tags: [qr]
      summary: Kısa ömürlü QR token + elle girilebilir kısa kod. Süresi dolmadan yenilenir.
      description: |
        QR_INVALID (409): Siparis teslimata uygun degil.
        QR_EXPIRED (409): Teslimat aralığı sona erdi.
        QR_ALREADY_USED (409): Siparis zaten teslim edilmis.
      parameters:
        - { name: id, in: path, required: true, schema: { type: string, format: uuid } }
      responses:
        '200':
          description: QR
          content:
            application/json:
              schema:
                type: object
                required: [token, shortCode, expiresAt]
                properties:
                  token: { type: string }
                  shortCode: { type: string, example: K7M2Q9 }
                  expiresAt: { type: string, format: date-time }
        '401': { $ref: '#/components/responses/QrUnauthorized' }
        '404': { $ref: '#/components/responses/QrOrderNotFound' }
        '409': { $ref: '#/components/responses/QrIssueConflict' }
        '503': { $ref: '#/components/responses/QrServiceUnavailable' }

  /business/orders/verify-qr:
    post:
      x-contract-change: true
      tags: [qr]
      summary: İşletme QR veya kısa kodu okutur; sipariş PICKED_UP olur.
      description: |
        QR_INVALID (400): Gecersiz kod, hatali istek, baska
        isletmeye ait kod veya teslimat araligi henuz baslamamis.
        QR_INVALID (409): Siparis teslimata uygun degil.
        QR_EXPIRED (409): Kodun suresi dolmus veya kod yenilenmis.
        QR_ALREADY_USED (409): Kod kullanilmis veya siparis teslim edilmis.
        RATE_LIMITED (429): Isletme hesabinin deneme siniri asilmis.
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              additionalProperties: false
              properties:
                token: { type: string, maxLength: 128 }
                shortCode: { type: string, maxLength: 16 }
              oneOf:
                - required: [token]
                - required: [shortCode]
      responses:
        '200':
          description: Teslim edildi
          content:
            application/json:
              schema: { $ref: '#/components/schemas/Order' }
        '400': { $ref: '#/components/responses/QrBadRequest' }
        '401': { $ref: '#/components/responses/QrUnauthorized' }
        '403': { $ref: '#/components/responses/QrForbidden' }
        '409': { $ref: '#/components/responses/QrVerifyConflict' }
        '413': { $ref: '#/components/responses/QrPayloadTooLarge' }
        '429': { $ref: '#/components/responses/QrRateLimited' }
        '503': { $ref: '#/components/responses/QrServiceUnavailable' }

  # ── İşletme paketleri (Siret endpoint + Yusuf ekran) ───────────────────────
  /business/packages:
    get:
      tags: [business]
      summary: İşletmenin paketleri
      parameters:
        - $ref: '#/components/parameters/Cursor'
      responses:
        '200':
          description: Liste
          content:
            application/json:
              schema:
                type: object
                required: [items, nextCursor]
                properties:
                  items:
                    type: array
                    items: { $ref: '#/components/schemas/PackageDetail' }
                  nextCursor: { type: string, nullable: true }
        '403': { $ref: '#/components/responses/Error' }
    post:
      tags: [business]
      summary: Paket oluştur (askıya açık olabilir; askı ilanı sabahtan açılabilir)
      requestBody:
        required: true
        content:
          application/json:
            schema: { $ref: '#/components/schemas/PackageInput' }
      responses:
        '201':
          description: Oluştu
          content:
            application/json:
              schema: { $ref: '#/components/schemas/PackageDetail' }
        '400': { $ref: '#/components/responses/Error' }
        '403': { $ref: '#/components/responses/Error' }

  /business/packages/{id}:
    parameters:
      - { name: id, in: path, required: true, schema: { type: string, format: uuid } }
    patch:
      tags: [business]
      summary: Paket güncelle
      requestBody:
        required: true
        content:
          application/json:
            schema: { $ref: '#/components/schemas/PackageInput' }
      responses:
        '200':
          description: Güncel paket
          content:
            application/json:
              schema: { $ref: '#/components/schemas/PackageDetail' }
        '404': { $ref: '#/components/responses/Error' }
    delete:
      tags: [business]
      summary: Paketi kaldır
      responses:
        '204': { description: Silindi }
        '404': { $ref: '#/components/responses/Error' }

  # ── Kontrat değişikliği önerisi (ekip onayı gerekir) ──────────────────────
  /business/apply:
    post:
      tags: [business]
      x-contract-change: true # brifte yok; işletme girişi akışı (başvuru → admin onayı) bunu gerektiriyor
      summary: İşletme başvurusu; admin onayına kadar businessStatus PENDING
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required: [name, category, address, lat, lng]
              properties:
                name: { type: string, example: Moda Fırını }
                category: { $ref: '#/components/schemas/Category' }
                address: { type: string }
                lat: { type: number }
                lng: { type: number }
      responses:
        '202': { description: Başvuru alındı (PENDING) }
        '400': { $ref: '#/components/responses/Error' }

components:
  securitySchemes:
    bearer: { type: http, scheme: bearer, bearerFormat: JWT }

  parameters:
    IdempotencyKey:
      name: Idempotency-Key
      in: header
      required: true
      schema: { type: string, format: uuid }
    Cursor:
      name: cursor
      in: query
      schema: { type: string }

  responses:
    Error:
      description: Hata
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }

    QrUnauthorized:
      description: "UNAUTHORIZED: Geçerli oturum ve doğrulanmış telefon gerekli."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrOrderNotFound:
      description: "NOT_FOUND: Sipariş bulunamadı veya oturum sahibine ait değil."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrIssueConflict:
      description: "QR_INVALID: Sipariş teslimata uygun değil. QR_EXPIRED: Teslimat aralığı sona erdi. QR_ALREADY_USED: Sipariş zaten teslim edilmiş."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrServiceUnavailable:
      description: "SERVICE_UNAVAILABLE: Oturum veya QR hizmeti geçici olarak kullanılamıyor."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrBadRequest:
      description: "QR_INVALID: Geçersiz veya başka işletmeye ait kod, geçersiz giriş ya da henüz başlamayan teslimat aralığı. VALIDATION_ERROR: Bozuk JSON."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrForbidden:
      description: "FORBIDDEN: Onaylı işletme sahibi hesabı gerekli."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrVerifyConflict:
      description: "QR_INVALID: Sipariş teslimata uygun değil. QR_EXPIRED: Kod süresi dolmuş, iptal edilmiş veya teslimat aralığı sona ermiş. QR_ALREADY_USED: Kod kullanılmış veya sipariş teslim edilmiş."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrRateLimited:
      description: "RATE_LIMITED: İşletme hesabı 60 saniyelik aralıkta 10 doğrulama denemesine ulaştı."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }
    QrPayloadTooLarge:
      description: "VALIDATION_ERROR: İstek gövdesi 2 KB sınırını aşıyor."
      content:
        application/json:
          schema: { $ref: '#/components/schemas/Error' }

  schemas:
    Error:
      type: object
      required: [code, message]
      properties:
        code: { $ref: '#/components/schemas/ErrorCode' }
        message: { type: string, example: Telefonuna gelen kod hatalı. }

    ErrorCode:
      type: string
      enum:
        - VALIDATION_ERROR
        - UNAUTHORIZED
        - FORBIDDEN
        - NOT_FOUND
        - OUT_OF_STOCK
        - RESERVATION_EXPIRED
        - PAYMENT_FAILED
        - OTP_INVALID
        - OTP_EXPIRED
        - OTP_RATE_LIMITED
        - CLAIM_LIMIT_REACHED
        - NO_SUSPENDED_AVAILABLE
        - QR_INVALID
        - QR_EXPIRED
        - QR_ALREADY_USED
        - SERVICE_UNAVAILABLE
        - RATE_LIMITED

    Phone: { type: string, description: E.164, pattern: '^\\+[1-9][0-9]{7,14}$', example: '+905321234567' }
    Role: { type: string, enum: [CUSTOMER, BUSINESS, ADMIN], default: CUSTOMER }

    TokenPair:
      type: object
      required: [accessToken, refreshToken]
      properties:
        accessToken: { type: string }
        refreshToken: { type: string }

    User:
      type: object
      required: [id, phone, phoneVerified, name, role]
      properties:
        id: { type: string, format: uuid }
        phone: { $ref: '#/components/schemas/Phone' }
        phoneVerified: { type: boolean, example: true }
        name: { type: string, example: Ayşe }
        email: { type: string, format: email, nullable: true }
        role: { $ref: '#/components/schemas/Role' }
        kvkkAcceptedAt: { type: string, format: date-time, nullable: true }

    Impact:
      type: object
      required: [packagesSaved, kgSaved, moneySaved, co2eKg]
      properties:
        packagesSaved: { type: integer, example: 12 }
        kgSaved: { type: number, example: 9.6 }
        moneySaved: { type: integer, description: kuruş, example: 184000 }
        co2eKg: { type: number, example: 24.1 }

    Neighborhood:
      type: object
      required: [id, name, district, city, center]
      properties:
        id: { type: string, format: uuid }
        name: { type: string, example: Caferağa }
        district: { type: string, example: Kadıköy }
        city: { type: string, example: İstanbul }
        center:
          type: object
          required: [lat, lng]
          properties:
            lat: { type: number, example: 40.9876 }
            lng: { type: number, example: 29.0261 }

    Category: { type: string, enum: [BAKERY, CAFE, RESTAURANT, MARKET] }
    PackageStatus: { type: string, enum: [ACTIVE, SOLD_OUT, EXPIRED] }
    OrderType: { type: string, enum: [PURCHASE, DONATION, CLAIM] }
    OrderStatus: { type: string, enum: [PENDING_PAYMENT, PAID, PICKED_UP, CANCELLED, EXPIRED] }
    Allergen:
      type: string
      enum: [GLUTEN, CRUSTACEANS, EGGS, FISH, PEANUTS, SOY, MILK, NUTS, CELERY, MUSTARD, SESAME, SULPHITES, LUPIN, MOLLUSCS]

    BusinessSummary:
      type: object
      x-contract-change: true # gömülü işletme özeti alanları brifte tanımlı değil
      required: [id, name, category, lat, lng]
      properties:
        id: { type: string, format: uuid }
        name: { type: string, example: Moda Fırını }
        category: { $ref: '#/components/schemas/Category' }
        lat: { type: number, example: 40.9862 }
        lng: { type: number, example: 29.0253 }

    NearbyPackage:
      type: object
      required: [id, businessId, title, category, originalPrice, price, available, pickupStart, pickupEnd, photoIsRepresentative, suspendedAvailable, distanceMeters, business]
      properties:
        id: { type: string, format: uuid }
        businessId: { type: string, format: uuid }
        title: { type: string, example: Sürpriz fırın paketi }
        category: { $ref: '#/components/schemas/Category' }
        originalPrice: { type: integer, description: kuruş, example: 25000 }
        price: { type: integer, description: kuruş, example: 8990 }
        available: { type: integer, example: 3 }
        pickupStart: { type: string, format: date-time, example: '2026-12-03T15:00:00Z' }
        pickupEnd: { type: string, format: date-time, example: '2026-12-03T17:00:00Z' }
        photoUrl: { type: string, format: uri, nullable: true }
        photoIsRepresentative: { type: boolean, example: true }
        suspendedAvailable: { type: integer, description: işletmenin askı havuzundaki AVAILABLE kayıt sayısı, example: 4 }
        distanceMeters: { type: integer, nullable: true, description: mahalleyle aramada null olabilir, example: 650 }
        business: { $ref: '#/components/schemas/BusinessSummary' }

    PackageDetail:
      allOf:
        - $ref: '#/components/schemas/NearbyPackage'
        - type: object
          required: [contentHints, allergens, quantity, suspendable, status, address]
          properties:
            contentHints: { type: array, items: { type: string }, example: [Günün ekmeği, poğaça, kruvasan] }
            allergens: { type: array, items: { $ref: '#/components/schemas/Allergen' }, example: [GLUTEN, MILK] }
            quantity: { type: integer, example: 10 }
            suspendable: { type: boolean, example: true }
            status: { $ref: '#/components/schemas/PackageStatus' }
            address: { type: string, x-contract-change: true, example: 'Moda Cad. No. 12, Kadıköy' }

    Order:
      type: object
      required: [id, userId, packageId, type, quantity, totalPrice, status, reservationExpiresAt, createdAt]
      properties:
        id: { type: string, format: uuid }
        userId: { type: string, format: uuid }
        packageId: { type: string, format: uuid }
        type: { $ref: '#/components/schemas/OrderType' }
        quantity: { type: integer, example: 1 }
        totalPrice: { type: integer, description: kuruş (CLAIM için 0), example: 8990 }
        status: { $ref: '#/components/schemas/OrderStatus' }
        reservationExpiresAt: { type: string, format: date-time }
        createdAt: { type: string, format: date-time }
        pickedUpAt: { type: string, format: date-time, nullable: true }

    SuspendedMeal:
      type: object
      required: [id, businessId, donationOrderId, status, createdAt]
      description: Havuz işletme bazlıdır, belirli pakete bağlı değildir; alınmayan askı ertesi güne kendiliğinden devreder. claimOrderId bağışçıya döndürülmez.
      properties:
        id: { type: string, format: uuid }
        businessId: { type: string, format: uuid }
        donationOrderId: { type: string, format: uuid }
        status: { type: string, enum: [AVAILABLE, CLAIMED] }
        createdAt: { type: string, format: date-time }
        claimedAt: { type: string, format: date-time, nullable: true }

    PackageInput:
      type: object
      required: [title, category, originalPrice, price, quantity, pickupStart, pickupEnd]
      properties:
        title: { type: string }
        category: { $ref: '#/components/schemas/Category' }
        contentHints: { type: array, items: { type: string } }
        allergens: { type: array, items: { $ref: '#/components/schemas/Allergen' } }
        originalPrice: { type: integer, description: kuruş }
        price: { type: integer, description: kuruş }
        quantity: { type: integer, minimum: 1 }
        pickupStart: { type: string, format: date-time }
        pickupEnd: { type: string, format: date-time }
        suspendable: { type: boolean, default: false }
        photoUrl: { type: string, format: uri, nullable: true }
`;
