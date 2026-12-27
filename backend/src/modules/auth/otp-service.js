import { createHmac, randomInt, randomUUID, timingSafeEqual } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { issueTokens } from './session-service.js';
import { lockActiveUser } from '../users/user-lock.js';
import { deliverSms } from './sms-delivery.js';

const minute = 60_000;
const userFields = { id: true, name: true, email: true, phone: true, role: true,
  phoneVerified: true, contactPhone: true, loginEmail: true, kvkkAcceptedAt: true };

const error = (status, code, message) => ({ status, body: { code, message } });
const unavailable = (email = false) => error(503, 'SERVICE_UNAVAILABLE',
  email ? 'E-posta gönderilemedi. Lütfen tekrar deneyin.' : 'SMS gönderilemedi. Lütfen tekrar deneyin.');
const notConfigured = (email = false) => error(503, 'SERVICE_UNAVAILABLE',
  email ? 'E-posta hizmeti hazır değil.' : 'SMS hizmeti hazır değil.');
const pending = digest => digest.startsWith('pending:');
const reviewDigest = digest => digest.startsWith('review:');
const sameDigest = (left, right) => left.length === right.length &&
  timingSafeEqual(Buffer.from(left), Buffer.from(right));

function challengeData(digest, row, now) {
  return { digest, sentAt: new Date(now), expiresAt: new Date(now + 3 * minute),
    lockedUntil: null,
    failures: row && !row.lockedUntil && now - row.sentAt < 15 * minute ? row.failures : 0 };
}
const invalid = () => error(400, 'OTP_INVALID', 'Doğrulama kodu geçersiz.');
const limited = (until, now) => ({
  ...error(429, 'OTP_RATE_LIMITED', 'Tekrar denemeden önce bekleyin.'),
  retryAfter: Math.ceil((until - now) / 1000)
});

export function createOtpService({ db, otpSecret, jwtSecret, sendSms, smsTimeoutMs, sendEmail, emailTimeoutMs, review, clock = Date.now }) {
  const hash = (value) => createHmac('sha256', otpSecret).update(value).digest('hex');
  const codeHash = (phoneKey, code) => hash('code:' + phoneKey + ':' + code);
  // Separate the demo challenge from real SMS and bind it to the configured account
  // and current credential. Removing or rotating the settings invalidates pending codes.
  const reviewHash = (phoneKey, code) => 'review:' +
    hash('review:' + phoneKey + ':' + review.userId + ':' + review.code + ':' + code);

  async function getReviewUser(tx) {
    if (!await lockActiveUser(tx, review.userId, 'update')) return null;
    const user = await tx.user.findUnique({ where: { id: review.userId }, select: userFields });
    if (!user || user.role !== 'CUSTOMER') return null;
    if (review.email) {
      // Email-only accounts already have access in the explicit demo environment.
      // Outside demo, retain the existing verified-phone access policy.
      return user.loginEmail === review.email && (user.phoneVerified || review.allowEmailOnly) ? user : null;
    }
    return user.phone === review.phone && user.phoneVerified ? user : null;
  }

  // Also serializes the first request, before there is a challenge row to lock.
  function withIdentity(value, email, action) {
    // Preserve existing phone challenge keys; email and phone namespaces never collide.
    const phoneKey = hash((email ? 'email:' : 'phone:') + value);
    return db.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${phoneKey}, 0))`;
      const row = await tx.otpChallenge.findUnique({ where: { phoneKey } });
      const now = clock();
      if (row?.lockedUntil > now) return limited(row.lockedUntil, now);
      return action(tx, phoneKey, row, now);
    });
  }

  async function send({ phone, email }) {
    if (Boolean(phone) === Boolean(email)) return error(400, 'VALIDATION_ERROR', 'Tek giriş kimliği gerekli.');
    const value = email ? email.trim().toLowerCase() : phone;
    const reviewLogin = email ? review?.email === value : review?.phone === phone;
    const deliver = email ? sendEmail : sendSms;
    if (!reviewLogin && typeof deliver !== 'function') return notConfigured(Boolean(email));
    // Reserve under the per-phone lock, then release it before network I/O.
    // A unique pending marker cannot be verified as an OTP or mistaken for a newer send.
    const reservation = await withIdentity(value, Boolean(email), async (tx, phoneKey, row, now) => {
      const nextSend = row && row.sentAt.getTime() + minute;
      if (nextSend > now) return limited(nextSend, now);
      if (reviewLogin) {
        if (!await getReviewUser(tx)) return unavailable(Boolean(email));
        // No network call, no code in the response, no automatic account creation.
        const data = challengeData(reviewHash(phoneKey, review.code), row, now);
        await tx.otpChallenge.upsert({ where: { phoneKey }, update: data, create: { phoneKey, ...data } });
        return { status: 204 };
      }
      const code = randomInt(1_000_000).toString().padStart(6, '0');
      const marker = 'pending:' + randomUUID();
      const data = challengeData(marker, row, now);
      await tx.otpChallenge.upsert({ where: { phoneKey }, update: data, create: { phoneKey, ...data } });
      return { code, marker, previous: row };
    });
    if (reservation.status) return reservation;

    let delivery = 'ACCEPTED';
    try {
      await deliverSms(deliver, value, reservation.code, email ? emailTimeoutMs : smsTimeoutMs);
    } catch (err) {
      delivery = err.kind;
    }

    // Reacquire the lock only to settle this attempt. A delayed result must not
    // reactivate an expired/replaced challenge or erase a newer reservation.
    return withIdentity(value, Boolean(email), async (tx, phoneKey, row, now) => {
      if (row?.digest !== reservation.marker) return unavailable(Boolean(email));
      if (delivery === 'ACCEPTED') {
        // A delayed response must not revive a reservation whose OTP lifetime ended.
        if (row.expiresAt <= now) {
          await tx.otpChallenge.update({ where: { phoneKey }, data: { digest: '' } });
          return unavailable(Boolean(email));
        }
        await tx.otpChallenge.update({ where: { phoneKey }, data: {
          digest: codeHash(phoneKey, reservation.code), sentAt: new Date(now),
          expiresAt: new Date(now + 3 * minute)
        } });
        return { status: 204 };
      }
      if (delivery === 'REJECTED') {
        // Definite rejection: restore the old challenge (including its failure count),
        // or remove the reservation if none existed. No artificial 60s cooldown.
        const previous = reservation.previous;
        if (previous) {
          const { digest, sentAt, expiresAt, failures, lockedUntil } = previous;
          await tx.otpChallenge.update({ where: { phoneKey }, data: {
            digest, sentAt, expiresAt, failures, lockedUntil
          } });
        } else {
          await tx.otpChallenge.delete({ where: { phoneKey } });
        }
      } else {
        // Timeout/unknown delivery: the provider may have accepted the SMS.
        // Invalidate the code but retain the cooldown to prevent SMS flooding.
        await tx.otpChallenge.update({ where: { phoneKey }, data: { digest: '' } });
      }
      return unavailable(Boolean(email));
    });
  }

  function verify({ phone, email, code, name, kvkkAccepted, role }) {
    if (Boolean(phone) === Boolean(email)) return error(400, 'VALIDATION_ERROR', 'Tek giriş kimliği gerekli.');
    const value = email ? email.trim().toLowerCase() : phone;
    const reviewLogin = email ? review?.email === value : review?.phone === phone;
    if (!reviewLogin && typeof (email ? sendEmail : sendSms) !== 'function') return notConfigured(Boolean(email));
    return withIdentity(value, Boolean(email), async (tx, phoneKey, row, now) => {
      if (!row?.digest || pending(row.digest) || reviewDigest(row.digest) !== reviewLogin) return invalid();
      if (row.expiresAt <= now) return error(400, 'OTP_EXPIRED', 'Kodun süresi doldu.');
      const expected = reviewLogin ? reviewHash(phoneKey, code) : codeHash(phoneKey, code);
      if (!sameDigest(row.digest, expected)) {
        const failures = row.failures + 1;
        const lockedUntil = failures === 5 ? new Date(now + 15 * minute) : null;
        await tx.otpChallenge.update({ where: { phoneKey }, data: { failures, lockedUntil } });
        return lockedUntil ? limited(lockedUntil, now) : invalid();
      }
      if (reviewLogin) {
        const reviewer = await getReviewUser(tx);
        if (!reviewer) return invalid();
        await tx.otpChallenge.update({ where: { phoneKey }, data: { digest: '', failures: 0, lockedUntil: null } });
        const tokens = await issueTokens(tx, reviewer, jwtSecret, now);
        return { status: 200, body: { ...tokens, user: reviewer, isNewUser: false } };
      }
      let user = await tx.user.findUnique({ where: email ? { loginEmail: value } : { phone }, select: { ...userFields, deletedAt: true } });
      const isNewUser = !user;
      if (user?.deletedAt) return invalid();
      if (isNewUser) {
        if (!name || kvkkAccepted !== true) {
          return error(400, 'VALIDATION_ERROR', 'İlk giriş için ad ve KVKK onayı gereklidir.');
        }
        const identity = email ? { loginEmail: value, email: value } : { phone, phoneVerified: true };
        user = await tx.user.create({ data: { ...identity, name, role: role ?? 'CUSTOMER',
          kvkkAcceptedAt: new Date(now) }, select: userFields });
      } else {
        // Hesap silme ile yarışmasın: satır kilitlenir ve aktiflik transaction içinde yeniden
        // kontrol edilir. Silme önce bittiyse giriş reddedilir (telefon artık bu hesaba ait değil).
        if (!await lockActiveUser(tx, user.id, 'update')) return invalid();
        user = await tx.user.findUnique({ where: { id: user.id }, select: userFields });
        if (!user || (email ? user.loginEmail !== value : user.phone !== phone)) return invalid();
        if (!email && !user.phoneVerified) {
          user = await tx.user.update({ where: { id: user.id }, data: { phoneVerified: true }, select: userFields });
        }
      }
      await tx.otpChallenge.update({ where: { phoneKey }, data: { digest: '', failures: 0, lockedUntil: null } });
      const tokens = await issueTokens(tx, user, jwtSecret, now);
      return { status: 200, body: { ...tokens, user, isNewUser } };
    });
  }
  return { send, verify };
}
