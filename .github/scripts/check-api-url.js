// Play Store AAB'ye gömülecek API adresini doğrular. Gerçek bir URL ayrıştırıcısı kullanır:
// yalnız https, alan adı (IP/localhost değil), kullanıcı bilgisi/sorgu/fragment/port yok,
// yol /api/v1 ve host, onaylı şirket hostuna (ALLOWED_API_HOST) birebir eşit. İzinli host
// tanımlı değilse adres reddedilir.
const net = require('net');

function check(raw, allowedHost) {
  if (!allowedHost) return 'ALLOWED_API_HOST tanımlı değil';
  if (/[\s?#@]/.test(raw)) return 'boşluk, sorgu, fragment veya kullanıcı bilgisi içermemeli';
  let u;
  try { u = new URL(raw); } catch { return 'geçerli bir URL değil'; }
  if (u.protocol !== 'https:') return 'https ile başlamalı';
  const host = u.hostname.replace(/^\[|\]$/g, '');
  if (!host) return 'host yok';
  if (host.endsWith('.')) return 'host nokta ile bitmemeli';
  if (net.isIP(host)) return 'IP adresi kabul edilmez, alan adı kullanın';
  if (host === 'localhost' || host.endsWith('.localhost') || host.endsWith('.invalid') || !host.includes('.')) {
    return 'gerçek bir alan adı değil';
  }
  if (u.username || u.password) return 'kullanıcı bilgisi içermemeli';
  if (u.port) return 'özel port kullanılmamalı';
  if (u.pathname.replace(/\/$/, '') !== '/api/v1') return 'yol /api/v1 olmalı';
  if (host !== allowedHost.trim().toLowerCase()) return `host ${allowedHost} olmalı`;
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
