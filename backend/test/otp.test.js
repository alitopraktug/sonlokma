import assert from 'node:assert/strict';
import { createHash, createHmac, randomBytes, randomInt } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { jwtVerify } from 'jose';
import { createRefreshRouter } from '../src/modules/auth/refresh-routes.js';
import { createRefreshService } from '../src/modules/auth/session-service.js';
import { createOtpRouter } from '../src/modules/auth/otp-routes.js';
import { createOtpService } from '../src/modules/auth/otp-service.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('OTP and refresh HTTP lifecycle, persistent limits and atomic rotation', { skip: !integration }, async (t) => {
  const db = new PrismaClient();
  const phone = '+90' + randomInt(1_000_000_000, 9_999_999_999);
  const otpSecret = randomBytes(32).toString('hex');
  const jwtSecret = randomBytes(32).toString('hex');
  let now = Date.now();
  const codes = [];
  const service = createOtpService({ db, otpSecret, jwtSecret, clock: () => now,
    sendSms: (_phone, code) => codes.push(code) });
  const app = express();
  app.use('/api/v1/auth/otp', createOtpRouter(service));
  app.use('/api/v1/auth', createRefreshRouter(createRefreshService({ db, jwtSecret, clock: () => now })));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    try {
      await db.user.deleteMany({ where: { phone } });
      await db.otpChallenge.deleteMany({ where: { phoneKey: createHmac('sha256', otpSecret).update('phone:' + phone).digest('hex') } });
    } finally { await db.$disconnect(); }
  });
  function post(path, body) {
    return fetch('http://127.0.0.1:' + server.address().port + '/api/v1/auth/' + path, {
      method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
    });
  }
  const send = () => post('otp/send', { phone });
  const verify = (code, extra = {}) => post('otp/verify', { phone, code, ...extra });
  async function expectError(response, status, code) {
    assert.equal(response.status, status);
    assert.equal((await response.json()).code, code);
  }
  await expectError(await post('otp/send', { phone: '0555' }), 400, 'VALIDATION_ERROR');
  const sent = await Promise.all([send(), send()]);
  assert.deepEqual(sent.map(r => r.status).sort(), [204, 429]);
  assert.equal(codes.length, 1);
  assert.match(codes[0], /^[0-9]{6}$/);
  now += 180_000;
  await expectError(await verify(codes[0]), 400, 'OTP_EXPIRED');
  assert.equal((await send()).status, 204);
  function wrong() { return codes.at(-1) === '000000' ? '000001' : '000000'; }
  for (let i = 0; i < 3; i++) await expectError(await verify(wrong()), 400, 'OTP_INVALID');
  now += 60_000;
  assert.equal((await send()).status, 204);
  await expectError(await verify(wrong()), 400, 'OTP_INVALID');
  const locked = await verify(wrong());
  assert.equal(locked.headers.get('retry-after'), '900');
  await expectError(locked, 429, 'OTP_RATE_LIMITED');
  await expectError(await verify(codes.at(-1)), 429, 'OTP_RATE_LIMITED');
  now += 899_999;
  await expectError(await send(), 429, 'OTP_RATE_LIMITED');
  now++;
  assert.equal((await send()).status, 204);
  const code = codes.at(-1);
  await expectError(await verify(code, { role: 'ADMIN' }), 400, 'VALIDATION_ERROR');
  await expectError(await verify(code), 400, 'VALIDATION_ERROR');
  const profile = { name: 'Deneme', role: 'CUSTOMER', kvkkAccepted: true };
  const attempts = await Promise.all([verify(code, profile), verify(code, profile)]);
  assert.deepEqual(attempts.map(r => r.status).sort(), [200, 400]);
  const body = await attempts.find(r => r.status === 200).json();
  assert.equal(body.isNewUser, true);
  assert.equal(body.user.phoneVerified, true);
  assert.equal(body.user.name, profile.name);
  const { payload } = await jwtVerify(body.accessToken, Buffer.from(jwtSecret), {
    algorithms: ['HS256'], issuer: 'sonlokma', audience: 'sonlokma-api', currentDate: new Date(now)
  });
  assert.equal(payload.sub, body.user.id);
  const session = await db.refreshSession.findUniqueOrThrow({ where: {
    digest: createHash('sha256').update(body.refreshToken).digest('hex') } });
  assert.equal(session.userId, body.user.id);
  await expectError(await send(), 429, 'OTP_RATE_LIMITED');
  now += 60_000;
  assert.equal((await send()).status, 204);
  const again = await verify(codes.at(-1), { role: 'BUSINESS' });
  assert.equal(again.status, 200);
  const existing = await again.json();
  assert.equal(existing.isNewUser, false);
  assert.equal(existing.user.role, 'CUSTOMER');

  const refresh = refreshToken => post('refresh', { refreshToken });
  await expectError(await refresh('bad'), 401, 'UNAUTHORIZED');
  const rotation = await Promise.all([refresh(body.refreshToken), refresh(body.refreshToken)]);
  assert.deepEqual(rotation.map(r => r.status).sort(), [200, 401]);
  const winner = rotation.find(r => r.status === 200);
  assert.equal(winner.headers.get('cache-control'), 'no-store');
  const next = await winner.json();
  assert.notEqual(next.refreshToken, body.refreshToken);
  assert.notEqual(next.accessToken, body.accessToken);
  const refreshed = await jwtVerify(next.accessToken, Buffer.from(jwtSecret), {
    algorithms: ['HS256'], issuer: 'sonlokma', audience: 'sonlokma-api', currentDate: new Date(now)
  });
  assert.equal(refreshed.payload.sub, body.user.id);
  await expectError(await refresh(body.refreshToken), 401, 'UNAUTHORIZED');
  const rotatedRow = await db.refreshSession.findUniqueOrThrow({ where: {
    digest: createHash('sha256').update(next.refreshToken).digest('hex') } });
  assert.equal(rotatedRow.expiresAt.getTime(), session.expiresAt.getTime());
  assert.equal((await refresh(next.refreshToken)).status, 200);

  await db.user.update({ where: { id: body.user.id }, data: { deletedAt: new Date(now) } });
  await expectError(await refresh(existing.refreshToken), 401, 'UNAUTHORIZED');
  await db.user.update({ where: { id: body.user.id }, data: { deletedAt: null } });
  now += 30 * 24 * 60 * 60_000;
  await expectError(await refresh(existing.refreshToken), 401, 'UNAUTHORIZED');
});
