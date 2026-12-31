import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { URL } from 'node:url';
import { PrismaClient } from '@prisma/client';
import { createReviewOtpConfig } from '../src/modules/auth/review-otp-config.js';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { createRefreshService } from '../src/modules/auth/session-service.js';

const settings = () => ({
  NODE_ENV: 'production', APP_ENV: 'demo', REVIEW_EMAIL: 'Reviewer@Example.invalid',
  REVIEW_OTP: randomInt(1_000_000).toString().padStart(6, '0'), REVIEW_USER_ID: randomUUID()
});

test('review configuration accepts exactly one explicit identity and normalizes email', () => {
  const env = settings();
  assert.deepEqual(createReviewOtpConfig(env), { email: 'reviewer@example.invalid',
    code: env.REVIEW_OTP, userId: env.REVIEW_USER_ID, allowEmailOnly: true });
  assert.equal(createReviewOtpConfig({ ...env, APP_ENV: 'production' }).allowEmailOnly, false);
  assert.equal(createReviewOtpConfig({ ...env, REVIEW_PHONE: '+12025550123' }), null);
  for (const patch of [{ REVIEW_EMAIL: '' }, { REVIEW_EMAIL: 'invalid' }, { REVIEW_OTP: '' },
    { REVIEW_USER_ID: '' }, { NODE_ENV: 'development' }]) {
    assert.equal(createReviewOtpConfig({ ...env, ...patch }), null);
  }
});

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
test('review email is bound to a single active customer, with normal OTP protections',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);
    assert.ok(['localhost', '127.0.0.1'].includes(url.hostname) && url.pathname === '/sonlokma_test');
    const db = new PrismaClient();
    const env = settings();
    const id = env.REVIEW_USER_ID;
    const email = id + '@example.invalid';
    env.REVIEW_EMAIL = email;
    const other = randomUUID() + '@example.invalid';
    const code = env.REVIEW_OTP;
    const wrong = code === '000000' ? '000001' : '000000';
    const otpSecret = randomBytes(32).toString('hex');
    const jwtSecret = randomBytes(32).toString('hex');
    const keys = [email, other].map(value => createHmac('sha256', otpSecret).update('email:' + value).digest('hex'));
    t.after(async () => {
      try {
        await db.otpChallenge.deleteMany({ where: { phoneKey: { in: keys } } });
        await db.refreshSession.deleteMany({ where: { userId: id } });
        await db.user.deleteMany({ where: { id } });
      } finally { await db.$disconnect(); }
    });
    let now = Date.now();
    const review = createReviewOtpConfig(env);
    const service = (config = review, sendEmail) => createOtpService({
      db, otpSecret, jwtSecret, review: config, sendEmail, clock: () => now
    });
    const send = () => service().send({ email });
    const verify = (value = code) => service().verify({ email, code: value });
    assert.equal((await send()).status, 503);
    await db.user.create({ data: { id, email, loginEmail: other, role: 'CUSTOMER', name: 'Review fixture' } });
    assert.equal((await send()).status, 503); // Editable contact email is not a login identity.
    await db.user.update({ where: { id }, data: { loginEmail: email } });
    assert.equal((await service({ ...review, allowEmailOnly: false }).send({ email })).status, 503);
    assert.equal((await service().send({ email: other })).status, 503);
    assert.equal((await service({ ...review, userId: randomUUID() }).send({ email })).status, 503);
    let deliveries = 0;
    assert.deepEqual(await service(review, () => { deliveries++; }).send({ email: email.toUpperCase() }), { status: 204 });
    assert.equal(deliveries, 0);
    assert.equal((await send()).status, 429);
    assert.equal((await verify(wrong)).body.code, 'OTP_INVALID');
    assert.equal((await service({ ...review, code: wrong }).verify({ email, code })).body.code, 'OTP_INVALID');
    assert.equal((await service(null, () => {}).verify({ email, code })).body.code, 'OTP_INVALID');
    const result = await service().verify({ email, code, role: 'BUSINESS' });
    assert.equal(result.status, 200);
    assert.equal(result.body.user.id, id);
    assert.equal(result.body.user.role, 'CUSTOMER');
    assert.equal(result.body.isNewUser, false);
    assert.equal((await verify()).body.code, 'OTP_INVALID');
    const refresh = createRefreshService({ db, jwtSecret, env, clock: () => now });
    assert.ok(await refresh({ refreshToken: result.body.refreshToken }));
    now += 16 * 60_000;
    assert.equal((await send()).status, 204);
    for (let i = 1; i <= 5; i++) assert.equal((await verify(wrong)).status, i === 5 ? 429 : 400);
    assert.equal((await verify()).status, 429);
    now += 15 * 60_000;
    assert.equal((await send()).status, 204);
    await db.user.update({ where: { id }, data: { role: 'BUSINESS' } });
    assert.equal((await verify()).body.code, 'OTP_INVALID');
    await db.user.update({ where: { id }, data: { role: 'CUSTOMER' } });
    now += 180_000;
    assert.equal((await verify()).body.code, 'OTP_EXPIRED');
    assert.equal((await send()).status, 204);
    await db.user.update({ where: { id }, data: { deletedAt: new Date(now) } });
    assert.equal((await verify()).body.code, 'OTP_INVALID');
  });
