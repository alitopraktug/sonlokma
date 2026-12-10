# Admin işletme kararı denetim kaydı önerisi

Başarılı PENDING → APPROVED veya REJECTED geçişi için aynı PostgreSQL transaction'ında tek denetim kaydı oluşturulsun. Kayda işlem kimliği, yetkili ADMIN kullanıcı kimliği, işletme kimliği, önceki ve sonraki durum ile UTC zaman damgası yazılsın. Token, telefon, adres ve serbest metin kaydedilmesin.

Karar yazılmadan önce doğrulanmış ADMIN kaydı transaction içinde kilitli olarak yeniden kontrol edilsin. Koşullu güncellemede kaybeden işlem 409 dönsün ve ikinci karar kaydı oluşturmasın. Denetim verisini okuma, saklama süresi ve silme yetkileri ekip tarafından belirlensin. API bu kaydı istemciye açmaz. Migration ve servis değişikliği ekip onayından sonra ayrı olarak hazırlanır.
