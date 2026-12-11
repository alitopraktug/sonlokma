# Admin işletme kararı denetim kaydı önerisi

Başarılı PENDING → APPROVED veya REJECTED geçişi için aynı PostgreSQL transaction'ında tek denetim kaydı oluşturulsun. Kayda işlem kimliği, yetkili ADMIN kullanıcı kimliği, işletme kimliği, önceki ve sonraki durum ile UTC zaman damgası yazılsın. Token, telefon, adres ve serbest metin kaydedilmesin.

Karar yazılmadan önce doğrulanmış ADMIN kaydı transaction içinde kilitli olarak yeniden kontrol edilsin. Koşullu güncellemede kaybeden işlem 409 dönsün ve ikinci karar kaydı oluşturmasın. Denetim verisini okuma, saklama süresi ve silme yetkileri ekip tarafından belirlensin. API bu kaydı istemciye açmaz. Migration ve servis değişikliği ekip onayından sonra ayrı olarak hazırlanır.

## Uygulama ve erişim koşulları

- Eksik veya geçersiz bearer oturumu 401 döndürür. Geçerli oturumlu ancak ADMIN rolü veya telefon doğrulaması bulunmayan hesap 403 alır. Okuma rotası da aynı yetkiyi gerektirir. Yetki kontrolü başvuru bilgisi, toplam sayısı veya kayıt varlığı döndürülmeden önce yapılır.
- Başarılı karar için tek denetim olayı bulunur. İşletme kimliği ile karar olay türündeki benzersizlik veritabanında sağlanır. Denetim kaydı yazılamazsa durum değişikliği geri alınır ve API 503 döndürür.
- Uygulama çalışma hesabı denetim tablosuna yalnızca ekleyebilmeli. Okuma ayrı yetkiye bağlı olmalı. Saklama ve imha kuralları ile denetim rolleri ayrı migration incelemesinde karara bağlanmalı.
- Eşzamanlı iki ADMIN kararı, karar sırasında yetkinin kaldırılması, hatalı denetim kaydında rollback ve tekrar isteğinde 409 senaryoları PostgreSQL testlerine eklenmeli.

## Dağıtımda veritabanı yetkileri

Migration çalıştıran hesap ve backend'in `DATABASE_URL` hesabı ayrı olmalıdır. Backend hesabı süper kullanıcı, `BYPASSRLS` yetkili veya denetim tablosunun sahibi olmamalıdır. Denetim tablosu için backend rolüne yalnız `INSERT` verilir. Örneğin rol adı `sonlokma_runtime` ise migration sonrasında aşağıdaki GRANT'ı veritabanı yöneticisi uygular.

```sql
GRANT INSERT ON TABLE "AdminBusinessDecision" TO sonlokma_runtime;
```

Migration zorunlu satır düzeyi güvenlikle yalnız ekleme politikasına izin verir. Backend denetim tablosundan veri okumaz. Ayrı okuma ve saklama politikaları karara bağlanana kadar okuma politikası tanımlanmaz. Yerel Compose'un varsayılan PostgreSQL yönetici hesabı bu üretim rolü ayrımını sağlamaz.
