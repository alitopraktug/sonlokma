import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomInt } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { SmsDeliveryError } from '../src/modules/auth/sms-delivery.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('OTP delivery outside transaction: concurrent send, failure retry, timeout and stale result',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    const phone = '+905' + randomInt(100_000_000, 999_999_999);
    const otpSecret = randomBytes(32).toString('hex');
    const jwtSecret = randomBytes(32).toString('hex');
    const phoneKey = createHmac('sha256', otpSecret).update('phone:' + phone).digest('hex');
    let now = Date.now();
    let adapter;
    const service = createOtpService({ db, otpSecret, jwtSecret, clock: () => now,
      sendSms: (...args) => adapter(...args), smsTimeoutMs: 250 });
    const send = () => service.send({ phone });
    const row = () => db.otpChallenge.findUnique({ where: { phoneKey } });
    t.after(async () => {
      try {
        await db.otpChallenge.deleteMany({ where: { phoneKey } });
      } finally {
        await db.$disconnect();
      }
    });

    adapter = () => { throw new SmsDeliveryError('REJECTED'); };
    assert.deepEqual(await send(), { status: 503,
      body: { code: 'SERVICE_UNAVAILABLE', message: 'SMS gönderilemedi. Lütfen tekrar deneyin.' } });
    assert.equal(await row(), null, 'definitely rejected SMS must not consume the resend window');

    let started;
    let finish;
    let code;
    const entered = new Promise(resolve => { started = resolve; });
    const held = new Promise(resolve => { finish = resolve; });
    adapter = (_phone, otp) => { code = otp; started(); return held; };
    // A longer timeout makes the lock assertion deterministic on CI.
    const slow = createOtpService({ db, otpSecret, jwtSecret, clock: () => now,
      sendSms: (...args) => adapter(...args), smsTimeoutMs: 5000 });
    const outstanding = slow.send({ phone });
    try {
      await entered;
      assert.match((await row()).digest, /^pending:/);
      const second = await send();
      assert.equal(second.status, 429);
      assert.equal(second.retryAfter, 60);
      const premature = await service.verify({ phone, code });
      assert.equal(premature.body.code, 'OTP_INVALID');
      assert.equal((await row()).failures, 0);
      finish();
      assert.equal((await outstanding).status, 204);
      assert.match((await row()).digest, /^[a-f0-9]{64}$/);
    } finally {
      finish();
      await outstanding;
    }

    // A failed resend restores the previous valid challenge and failure counter.
    const wrong = code === '000000' ? '000001' : '000000';
    assert.equal((await service.verify({ phone, code: wrong })).status, 400);
    now += 60_000;
    const previous = await row();
    adapter = () => { throw new SmsDeliveryError('REJECTED'); };
    assert.equal((await send()).status, 503);
    assert.deepEqual(await row(), previous);
    adapter = () => {};
    assert.equal((await send()).status, 204);
    assert.equal((await row()).failures, 1);

    // An ambiguous timeout invalidates the code and preserves the anti-spam window.
    now += 60_000;
    let signal;
    adapter = (_phone, _code, opts) => { signal = opts.signal; return new Promise(() => {}); };
    assert.equal((await send()).status, 503);
    assert.equal(signal.aborted, true);
    assert.equal((await row()).digest, '');
    assert.equal((await send()).status, 429);

    // The reservation can expire before settlement (for example, a delayed DB lock).
    now += 60_000;
    let expiredStarted;
    let expiredDone;
    const expiredEntered = new Promise(resolve => { expiredStarted = resolve; });
    const expiredHeld = new Promise(resolve => { expiredDone = resolve; });
    let expiredCode;
    adapter = (_phone, otp) => { expiredCode = otp; expiredStarted(); return expiredHeld; };
    const expired = slow.send({ phone });
    try {
      await expiredEntered;
      const reserved = await row();
      now = reserved.expiresAt.getTime();
      expiredDone();
      assert.equal((await expired).status, 503);
      assert.equal((await row()).digest, '');
      assert.equal((await row()).expiresAt.getTime(), now);
      assert.equal((await service.verify({ phone, code: expiredCode })).body.code, 'OTP_INVALID');
      adapter = () => {};
      assert.equal((await send()).status, 204);
    } finally {
      expiredDone();
      await expired;
    }

    // Simulate a newer reservation after the old attempt's lease expires.
    now += 60_000;
    let oldStarted;
    let oldDone;
    const oldEntered = new Promise(resolve => { oldStarted = resolve; });
    const oldHeld = new Promise(resolve => { oldDone = resolve; });
    const oldService = createOtpService({ db, otpSecret, jwtSecret, clock: () => now,
      sendSms: () => { oldStarted(); return oldHeld; }, smsTimeoutMs: 5000 });
    const old = oldService.send({ phone });
    try {
      await oldEntered;
      now += 60_000;
      adapter = () => {};
      assert.equal((await send()).status, 204);
      const newest = await row();
      oldDone();
      assert.equal((await old).status, 503);
      assert.deepEqual(await row(), newest);
    } finally {
      oldDone();
      await old;
    }
  });
