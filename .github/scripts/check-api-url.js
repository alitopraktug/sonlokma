// Play Store AAB'ye gömülecek API adresini doğrular. Gerçek bir URL ayrıştırıcısı kullanır:
// yalnız https, alan adı (IP/localhost değil), kullanıcı bilgisi/sorgu/fragment yok, yol /api/v1.
// ALLOWED_API_HOST değişkeni tanımlıysa host ona birebir eşit olmalı.
const net = require('net');

function check(raw, allowedHost) {
  let u;
  try { u = new URL(raw); } catch { return 'geçerli bir URL değil'; }
  if (u.protocol !== 'https:') return 'https ile başlamalı';
  const host = u.hostname.replace(/^\[|\]$/g, '');
  if (!host) return 'host yok';
  if (net.isIP(host)) return 'IP adresi kabul edilmez, alan adı kullanın';
  if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.invalid') || !host.includes('.')) {
    return 'gerçek bir alan adı değil';
  }
  if (u.username || u.password) return 'kullanıcı bilgisi içermemeli';
  if (u.search || u.hash) return 'sorgu veya fragment içermemeli';
  if (u.port) return 'özel port kullanılmamalı';
  if (u.pathname.replace(/\/$/, '') !== '/api/v1') return 'yol /api/v1 olmalı';
  if (allowedHost && host !== allowedHost.toLowerCase()) return `host ${allowedHost} olmalı`;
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
