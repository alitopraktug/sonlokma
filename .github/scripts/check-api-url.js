// Play Store AAB'ye gömülecek API adresini doğrular. Flutter'a ham metin geçtiği için ham metin
// kontrol edilir: URL ayrıştırıcısı "https:/host" veya "/a/../api/v1" gibi girişleri sessizce
// düzeltir. Kabul edilen tek biçim: https://<ALLOWED_API_HOST>/api/v1 (sonda tek / olabilir).
// İzinli host tanımlı değilse ya da gerçek bir alan adı değilse adres reddedilir.
const DOMAIN = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]*[a-z0-9]$/;
const RESERVED = /\.(?:localhost|local|test|invalid|example)$/;

function check(raw, allowedHost) {
  const allowed = (allowedHost || '').trim().toLowerCase();
  if (!allowed) return 'ALLOWED_API_HOST tanımlı değil';
  if (!DOMAIN.test(allowed) || RESERVED.test(allowed)) {
    return 'ALLOWED_API_HOST gerçek bir alan adı olmalı (IP, port veya localhost değil)';
  }
  const match = /^https:\/\/([^/]+)\/api\/v1\/?$/.exec(raw);
  if (!match) return 'biçim tam olarak https://HOST/api/v1 olmalı';
  if (match[1].toLowerCase() !== allowed) return `host ${allowed} olmalı, port içermemeli`;
  return null;
}

module.exports = { check };

if (require.main === module) {
  const raw = process.env.API_BASE_URL || '';
  const err = check(raw, process.env.ALLOWED_API_HOST || '');
  if (err) {
    console.log(`::error::API adresi reddedildi (${err}): ${raw}`);
    process.exit(1);
  }
  console.log(`API adresi uygun: ${raw}`);
}
