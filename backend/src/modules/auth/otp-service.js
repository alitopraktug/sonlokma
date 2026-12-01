import { createHash, createHmac, randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { SignJWT } from 'jose';

const minute = 60_000;
const userFields = { id: true, name: true, email: true, phone: true, role: true,
  phoneVerified: true, kvkkAcceptedAt: true };

const error = (status, code, message) => ({ status, body: { code, message } });
const invalid = () => error(400, 'OTP_INVALID', 'Doğrulama kodu geçersiz.');
const limited = (until, now) => ({
  ...error(429, 'OTP_RATE_LIMITED', 'Tekrar denemeden önce bekleyin.'),
  retryAfter: Math.ceil((until - now) / 1000)
});

export function createOtpService({ db, otpSecret, jwtSecret, sendSms, clock = Date.now }) {
  const hash = (value) => createHmac('sha256', otpSecret).update(value).digest('hex');
  const codeHash = (phoneKey, code) => hash('code:' + phoneKey + ':' + code);

  // Also serializes the first request, before there is a challenge row to lock.
  function withPhone(phone, action) {
    const phoneKey = hash('phone:' + phone);
    return db.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${phoneKey}, 0))`;
      const row = await tx.otpChallenge.findUnique({ where: { phoneKey } });
      const now = clock();
      if (row?.lockedUntil > now) return limited(row.lockedUntil, now);
      return action(tx, phoneKey, row, now);
    });
  }

  function send({ phone }) {
    return withPhone(phone, async (tx, phoneKey, row, now) => {
      const nextSend = row && row.sentAt.getTime() + minute;
      if (nextSend > now) return limited(nextSend, now);
      const code = randomInt(1_000_000).toString().padStart(6, '0');
      const data = { digest: codeHash(phoneKey, code), sentAt: new Date(now),
        expiresAt: new Date(now + 3 * minute), lockedUntil: null,
        failures: row && !row.lockedUntil && now - row.sentAt < 15 * minute ? row.failures : 0 };
      await tx.otpChallenge.upsert({ where: { phoneKey }, update: data, create: { phoneKey, ...data } });
      await sendSms(phone, code);
      return { status: 204 };
    });
  }

  function verify({ phone, code, name, kvkkAccepted, role }) {
    return withPhone(phone, async (tx, phoneKey, row, now) => {
      if (!row?.digest) return invalid();
      if (row.expiresAt <= now) return error(400, 'OTP_EXPIRED', 'Kodun süresi doldu.');
      if (!timingSafeEqual(Buffer.from(row.digest, 'hex'), Buffer.from(codeHash(phoneKey, code), 'hex'))) {
        const failures = row.failures + 1;
        const lockedUntil = failures === 5 ? new Date(now + 15 * minute) : null;
        await tx.otpChallenge.update({ where: { phoneKey }, data: { failures, lockedUntil } });
        return lockedUntil ? limited(lockedUntil, now) : invalid();
      }
      let user = await tx.user.findUnique({ where: { phone }, select: { ...userFields, deletedAt: true } });
      const isNewUser = !user;
      if (user?.deletedAt) return invalid();
      if (isNewUser) {
        if (!name || kvkkAccepted !== true) {
          return error(400, 'VALIDATION_ERROR', 'İlk giriş için ad ve KVKK onayı gereklidir.');
        }
        user = await tx.user.create({ data: { phone, name, role: role ?? 'CUSTOMER',
          phoneVerified: true, kvkkAcceptedAt: new Date(now) }, select: userFields });
      } else {
        user = await tx.user.update({ where: { id: user.id }, data: { phoneVerified: true }, select: userFields });
      }
      await tx.otpChallenge.update({ where: { phoneKey }, data: { digest: '', failures: 0, lockedUntil: null } });
      const issuedAt = Math.floor(now / 1000);
      const accessToken = await new SignJWT({ role: user.role }).setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
        .setSubject(user.id).setIssuedAt(issuedAt).setExpirationTime(issuedAt + 15 * 60)
        .setIssuer('sonlokma').setAudience('sonlokma-api').sign(Buffer.from(jwtSecret));
      const refreshToken = randomBytes(32).toString('base64url');
      await tx.refreshSession.create({ data: { userId: user.id,
        digest: createHash('sha256').update(refreshToken).digest('hex'),
        expiresAt: new Date(now + 30 * 24 * 60 * minute) } });
      return { status: 200, body: { accessToken, refreshToken, user, isNewUser } };
    });
  }
  return { send, verify };
}
