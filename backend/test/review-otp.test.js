import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { URL } from 'node:url';
import { once } from 'node:events';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { createConfiguredOtpService, createOtpRouter } from '../src/modules/auth/otp-routes.js';
import { createReviewOtpConfig } from '../src/modules/auth/review-otp-config.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
const fixtureCode = () => randomInt(1_000_000).toString().padStart(6, '0');
const differentCode = code => code === '000000' ? '000001' : '000000';

test('review OTP config is explicitly enabled only for a production demo account', () => {
  const valid = { NODE_ENV: 'production', REVIEW_PHONE: '+12025550123',
    REVIEW_OTP: fixtureCode(), REVIEW_USER_ID: randomUUID() };
  assert.deepEqual(createReviewOtpConfig(valid),
    { phone: valid.REVIEW_PHONE, code: valid.REVIEW_OTP, userId: valid.REVIEW_USER_ID });
  for (const NODE_ENV of ['development', 'test', undefined]) {
    assert.equal(createReviewOtpConfig({ ...valid, NODE_ENV }), null);
  }
  for (const key of ['REVIEW_PHONE', 'REVIEW_OTP', 'REVIEW_USER_ID']) {
    assert.equal(createReviewOtpConfig({ ...valid, [key]: undefined }), null);
    assert.equal(createReviewOtpConfig({ ...valid, [key]: '' }), null);
    assert.equal(createReviewOtpConfig({ ...valid, [key]: 'invalid' }), null);
  }
});

test('review login requires the demo identity; normal OTP, rate limits and revoked challenges stay protected',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);
    assert.ok(['localhost', '127.0.0.1'].includes(url.hostname) && url.pathname === '/sonlokma_test');
    const db = new PrismaClient();
    const reviewId = randomUUID();
    const normalId = randomUUID();
    const suffix = randomInt(100_000_000, 999_999_998);
    const phone = '+905' + suffix;
    const otherPhone = '+905' + (suffix + 1);
    const code = fixtureCode();
    const wrong = differentCode(code);
    const otpSecret = randomBytes(32).toString('hex');
    const jwtSecret = randomBytes(32).toString('hex');
    const phoneKey = number => createHmac('sha256', otpSecret).update('phone:' + number).digest('hex');
    const ids = [reviewId, normalId];
    t.after(async () => {
      try {
        await db.otpChallenge.deleteMany({ where: { phoneKey: { in: [phoneKey(phone), phoneKey(otherPhone)] } } });
        await db.refreshSession.deleteMany({ where: { userId: { in: ids } } });
        await db.user.deleteMany({ where: { id: { in: ids } } });
      } finally {
        await db.$disconnect();
      }
    });
    let now = Date.now();
    const review = createReviewOtpConfig({
      NODE_ENV: 'production', REVIEW_PHONE: phone, REVIEW_OTP: code, REVIEW_USER_ID: reviewId
    });
    const service = (settings = review, sendSms) => createOtpService({
      db, otpSecret, jwtSecret, review: settings, sendSms, clock: () => now
    });
    const noProvider = service();
    const send = () => noProvider.send({ phone });
    const verify = (value = code) => noProvider.verify({ phone, code: value });

    // No user is created, even when an arbitrary review account ID is configured.
    assert.equal((await send()).status, 503);
    assert.equal(await db.user.count({ where: { id: reviewId } }), 0);
    await db.user.createMany({ data: [
      { id: reviewId, phone, name: 'Review demo', role: 'CUSTOMER', phoneVerified: true },
      { id: normalId, phone: otherPhone, name: 'Normal synthetic user', role: 'CUSTOMER', phoneVerified: true }
    ] });
    assert.equal((await service({ ...review, userId: normalId }).send({ phone })).status, 503);
    assert.equal((await noProvider.send({ phone: otherPhone })).status, 503);
    assert.equal((await noProvider.verify({ phone: otherPhone, code })).status, 503);
    assert.equal((await verify()).body.code, 'OTP_INVALID');

    assert.deepEqual(await send(), { status: 204 });
    assert.equal((await send()).retryAfter, 60);
    const challenge = await db.otpChallenge.findUniqueOrThrow({ where: { phoneKey: phoneKey(phone) } });
    assert.match(challenge.digest, /^review:[a-f0-9]{64}$/);
    assert.equal((await verify(wrong)).body.code, 'OTP_INVALID');
    const result = await noProvider.verify({ phone, code, role: 'BUSINESS', name: 'ignored', kvkkAccepted: true });
    assert.equal(result.status, 200);
    assert.equal(result.body.user.id, reviewId);
    assert.equal(result.body.user.role, 'CUSTOMER');
    assert.equal(result.body.isNewUser, false);
    assert.ok(result.body.accessToken && result.body.refreshToken);
    assert.equal((await verify()).body.code, 'OTP_INVALID');

    now += 60_000;
    assert.equal((await send()).status, 204);
    const normal = service(null, () => {});
    assert.equal((await normal.verify({ phone, code })).body.code, 'OTP_INVALID');
    assert.equal((await service({ ...review, code: wrong }).verify({ phone, code })).body.code, 'OTP_INVALID');
    await db.user.update({ where: { id: reviewId }, data: { role: 'BUSINESS' } });
    assert.equal((await verify()).body.code, 'OTP_INVALID');
    now += 180_000;
    assert.equal((await send()).status, 503);
    await db.user.update({ where: { id: reviewId }, data: { role: 'CUSTOMER' } });
    assert.equal((await verify()).body.code, 'OTP_EXPIRED');

    assert.equal((await send()).status, 204);
    // Advance after the prior failure counter has aged out; five guesses cause a 15-minute lock.
    now += 16 * 60_000;
    assert.equal((await send()).status, 204);
    for (let attempt = 1; attempt <= 5; attempt++) {
      const rejected = await verify(wrong);
      assert.equal(rejected.status, attempt === 5 ? 429 : 400);
    }
    assert.equal((await verify()).status, 429);
    assert.equal((await send()).status, 429);
    now += 15 * 60_000;
    assert.equal((await send()).status, 204);
    assert.equal((await verify()).status, 200);

    // Real provider path uses an independent random challenge; review sends never invoke it.
    let sent;
    const both = service(review, (to, otp) => { sent = { to, otp }; });
    now += 60_000;
    assert.equal((await both.send({ phone })).status, 204);
    assert.equal(sent, undefined);
    assert.equal((await both.send({ phone: otherPhone })).status, 204);
    assert.equal(sent.to, otherPhone);
    if (sent.otp !== code) assert.equal((await both.verify({ phone: otherPhone, code })).status, 400);
    const normalResult = await both.verify({ phone: otherPhone, code: sent.otp });
    assert.equal(normalResult.status, 200);
    assert.equal(normalResult.body.user.id, normalId);
    assert.equal(normalResult.body.user.role, 'CUSTOMER');
  });

test('production review HTTP requests can use OTP without an SMS provider', { skip: !integration }, async t => {
  const url = new URL(process.env.DATABASE_URL);
  assert.ok(['localhost', '127.0.0.1'].includes(url.hostname) && url.pathname === '/sonlokma_test');
  const db = new PrismaClient();
  const id = randomUUID();
  const phone = '+905' + randomInt(100_000_000, 999_999_999);
  const code = fixtureCode();
  const otpSecret = randomBytes(32).toString('hex');
  const jwtSecret = randomBytes(32).toString('hex');
  const key = createHmac('sha256', otpSecret).update('phone:' + phone).digest('hex');
  t.after(async () => {
    try {
      await db.otpChallenge.deleteMany({ where: { phoneKey: key } });
      await db.refreshSession.deleteMany({ where: { userId: id } });
      await db.user.deleteMany({ where: { id } });
    } finally {
      await db.$disconnect();
    }
  });
  await db.user.create({ data: { id, phone, name: 'Review demo', role: 'CUSTOMER', phoneVerified: true } });
  const env = { NODE_ENV: 'production', OTP_SECRET: otpSecret, JWT_SECRET: jwtSecret,
    REVIEW_PHONE: phone, REVIEW_OTP: code, REVIEW_USER_ID: id };
  const configured = createConfiguredOtpService({ db, env });
  assert.ok(configured);
  assert.equal(createConfiguredOtpService({ db, env: { ...env, REVIEW_USER_ID: undefined } }), null);
  const app = express();
  app.use('/otp', createOtpRouter(configured));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
  });
  const req = (path, body) => fetch('http://127.0.0.1:' + server.address().port + '/otp/' + path, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
  });
  const ordinary = await req('send', { phone: '+12025550123' });
  assert.equal(ordinary.status, 503);
  assert.equal((await ordinary.json()).code, 'SERVICE_UNAVAILABLE');
  const sent = await req('send', { phone });
  assert.equal(sent.status, 204);
  assert.equal(await sent.text(), '');
  const retry = await req('send', { phone });
  assert.equal(retry.status, 429);
  assert.ok(Number(retry.headers.get('Retry-After')) > 0);
  const verified = await req('verify', { phone, code });
  assert.equal(verified.status, 200);
  assert.equal((await verified.json()).user.id, id);
  const replay = await req('verify', { phone, code });
  assert.equal(replay.status, 400);
  assert.equal((await replay.json()).code, 'OTP_INVALID');
});
