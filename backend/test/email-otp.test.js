import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { createEmailConfig } from '../src/modules/auth/email-delivery.js';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { createOtpRouter } from '../src/modules/auth/otp-routes.js';
import { createRefreshService } from '../src/modules/auth/session-service.js';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createUsersRouter } from '../src/modules/users/users-routes.js';
import { createOrdersRouter } from '../src/modules/orders/order-routes.js';
import { hasVerifiedIdentity, verifiedIdentityFilter } from '../src/modules/auth/identity-policy.js';
import { createBusinessPackagesRouter } from '../src/modules/business/package-routes.js';
import { createAdminRouter } from '../src/modules/admin/admin-review-routes.js';
import { SignJWT } from 'jose';
import { Buffer } from 'node:buffer';

const smtp = { APP_ENV: 'demo', NODE_ENV: 'production', EMAIL_OTP_PROVIDER: 'smtp',
  SMTP_HOST: 'smtp.example.invalid', SMTP_PORT: '587', SMTP_USER: 'demo',
  SMTP_PASSWORD: 'test-only', SMTP_FROM: 'sender@example.invalid' };

test('email OTP requires explicit demo config and verified TLS', async () => {
  for (const env of [{ ...smtp, APP_ENV: '' }, { ...smtp, SMTP_PASSWORD: '' },
    { ...smtp, SMTP_PORT: '25' }, { ...smtp, EMAIL_OTP_PROVIDER: 'console' }]) {
    assert.equal(createEmailConfig(env), null);
  }
  let options, mail, closed = 0;
  const cfg = createEmailConfig(smtp, input => {
    options = input;
    return { sendMail: async input => { mail = input; return { accepted: [input.to] }; },
      close: () => { closed++; } };
  });
  await cfg.sendEmail('customer@example.invalid', '123456');
  assert.equal(options.requireTLS, true);
  assert.equal(options.tls.rejectUnauthorized, true);
  assert.equal(options.debug, false);
  assert.equal(mail.to, 'customer@example.invalid');
  assert.match(mail.text, /123456/);
  assert.equal(closed, 1);
  const rejected = createEmailConfig(smtp, () => ({ sendMail: async () => ({ accepted: [] }), close() {} }));
  await assert.rejects(rejected.sendEmail('customer@example.invalid', '123456'), { kind: 'REJECTED' });
  const failed = createEmailConfig(smtp, () => ({
    sendMail: async () => { throw Error('private account detail'); }, close() {}
  }));
  await assert.rejects(failed.sendEmail('customer@example.invalid', '123456'),
    error => error.kind === 'UNKNOWN' && !error.message.includes('private'));
});

test('email identity is authorized only in explicit demo mode', () => {
  const emailOnly = { phoneVerified: false, loginEmail: 'a@example.invalid' };
  assert.equal(hasVerifiedIdentity(emailOnly, {}), false);
  assert.equal(hasVerifiedIdentity(emailOnly, { APP_ENV: 'production' }), false);
  assert.equal(hasVerifiedIdentity(emailOnly, { APP_ENV: 'demo' }), true);
  assert.equal(hasVerifiedIdentity({ phoneVerified: true }, {}), true);
  assert.deepEqual(verifiedIdentityFilter({}), { phoneVerified: true });
  assert.deepEqual(verifiedIdentityFilter({ APP_ENV: 'demo' }),
    { OR: [{ phoneVerified: true }, { loginEmail: { not: null } }] });
});

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('email OTP is normalized, isolated from profile email and can reserve an order',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    const email = 'demo-' + randomUUID() + '@example.invalid';
    const phone = '+905' + randomInt(100_000_000, 999_999_999);
    const otpSecret = randomBytes(32).toString('hex'), jwtSecret = randomBytes(32).toString('hex');
    const [profileId, neighborhoodId, businessId, packageId] = Array.from({ length: 4 }, () => randomUUID());
    let now = Date.now();
    const messages = [];
    const service = createOtpService({ db, otpSecret, jwtSecret, clock: () => now,
      sendEmail: (recipient, code) => messages.push({ recipient, code }) });
    const app = express();
    const demo = { APP_ENV: 'demo' };
    const live = { APP_ENV: 'production' };
    const authenticate = createAccessTokenMiddleware(db, () => jwtSecret, { env: demo });
    app.use('/otp', createOtpRouter(service));
    app.use('/me', createUsersRouter(db, authenticate));
    app.use('/live-me', createUsersRouter(db, createAccessTokenMiddleware(db, () => jwtSecret, { env: live })));
    app.use('/orders', createOrdersRouter(db, authenticate, () => now));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    let userId;
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
      try {
        await db.order.deleteMany({ where: { packageId } });
        await db.package.deleteMany({ where: { id: packageId } });
        await db.business.deleteMany({ where: { id: businessId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { OR: [{ id: profileId }, { loginEmail: email }, ...(userId ? [{ id: userId }] : [])] } });
        await db.otpChallenge.deleteMany({ where: { phoneKey: createHmac('sha256', otpSecret).update('email:' + email).digest('hex') } });
      } finally { await db.$disconnect(); }
    });
    await db.user.create({ data: { id: profileId, phone, phoneVerified: true, role: 'BUSINESS', email } });
    const request = (path, data, method = 'POST', token) => fetch('http://127.0.0.1:' + server.address().port + path, {
      method, headers: { 'Content-Type': 'application/json', ...(token && { Authorization: 'Bearer ' + token }),
        'Idempotency-Key': randomUUID() }, ...(data && { body: JSON.stringify(data) })
    });
    assert.equal((await request('/otp/send', { email, phone })).status, 400);
    assert.equal((await request('/otp/send', { email: 'not-an-email' })).status, 400);
    assert.equal((await request('/otp/send', { email: ' ' + email.toUpperCase() + ' ' })).status, 204);
    assert.equal(messages[0].recipient, email);
    assert.equal((await request('/otp/send', { email })).status, 429);
    now += 180_000;
    assert.equal((await request('/otp/verify', { email, code: messages[0].code })).status, 400);
    assert.equal((await request('/otp/send', { email })).status, 204);
    let code = messages.at(-1).code;
    const wrong = code === '000000' ? '000001' : '000000';
    for (let i = 0; i < 4; i++) assert.equal((await request('/otp/verify', { email, code: wrong })).status, 400);
    assert.equal((await request('/otp/verify', { email, code: wrong })).status, 429);
    now += 15 * 60_000;
    assert.equal((await request('/otp/send', { email })).status, 204);
    code = messages.at(-1).code;
    const profile = { email, code, name: 'Demo', kvkkAccepted: true };
    const replies = await Promise.all([request('/otp/verify', profile), request('/otp/verify', profile)]);
    assert.deepEqual(replies.map(r => r.status).sort(), [200, 400]);
    const result = await replies.find(r => r.status === 200).json();
    userId = result.user.id;
    assert.notEqual(userId, profileId);
    assert.equal(result.user.phone, null);
    assert.equal(result.user.phoneVerified, false);
    assert.equal(result.user.loginEmail, email);
    assert.equal(result.user.contactPhone, null);
    assert.equal(await db.user.count({ where: { loginEmail: email } }), 1);
    assert.equal((await request('/me', null, 'GET', result.accessToken)).status, 200);
    assert.equal((await request('/me', { loginEmail: 'other@example.invalid' }, 'PATCH', result.accessToken)).status, 400);
    assert.equal((await request('/live-me', null, 'GET', result.accessToken)).status, 401);
    const liveRefresh = createRefreshService({ db, jwtSecret, clock: () => now, env: live });
    assert.equal(await liveRefresh({ refreshToken: result.refreshToken }), null);
    const refreshed = await createRefreshService({ db, jwtSecret, clock: () => now, env: demo })({ refreshToken: result.refreshToken });
    assert.ok(refreshed);
    await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test', city: randomUUID(), lat: 37, lng: 35 } });
    await db.business.create({ data: { id: businessId, ownerId: profileId, neighborhoodId, name: 'Test', category: 'MARKET',
      address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
    await db.package.create({ data: { id: packageId, businessId, title: 'Test', category: 'MARKET', originalPrice: 2000,
      price: 1000, quantity: 2, available: 2, pickupStart: new Date(now), pickupEnd: new Date(now + 1_800_000) } });
    assert.equal((await request('/orders', { packageId, quantity: 1 }, 'POST', refreshed.accessToken)).status, 201);
    now += 60_000;
    assert.equal((await request('/otp/send', { email })).status, 204);
    const again = await request('/otp/verify', { email: email.toUpperCase(), code: messages.at(-1).code, role: 'BUSINESS' });
    assert.equal(again.status, 200);
    const existing = await again.json();
    assert.equal(existing.user.id, userId);
    assert.equal(existing.user.role, 'CUSTOMER');
    assert.equal(existing.isNewUser, false);
    assert.equal((await request('/me', null, 'DELETE', existing.accessToken)).status, 204);
    assert.equal((await db.user.findUniqueOrThrow({ where: { id: userId } })).loginEmail, null);
    assert.equal((await request('/me', null, 'GET', existing.accessToken)).status, 401);
  });

test('business and admin reject email-only identities outside demo (PostgreSQL)', { skip: !integration }, async t => {
  const db = new PrismaClient();
  const [ownerId, adminId, verifiedId, neighborhoodId, businessId] = Array.from({ length: 5 }, () => randomUUID());
  const secret = randomBytes(32).toString('hex');
  const now = Date.now();
  const demo = { APP_ENV: 'demo' }, live = { APP_ENV: 'production' };
  const app = express();
  const auth = env => createAccessTokenMiddleware(db, () => secret, { env });
  // Use demo authentication for the live business router to exercise its own database guard.
  app.use('/live-business', createBusinessPackagesRouter(db, auth(demo), () => now, { env: live }));
  app.use('/demo-business', createBusinessPackagesRouter(db, auth(demo), () => now, { env: demo }));
  app.use('/live-admin', createAdminRouter(db, () => secret, { env: live }));
  app.use('/demo-admin', createAdminRouter(db, () => secret, { env: demo }));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    try {
      await db.package.deleteMany({ where: { businessId } });
      await db.business.deleteMany({ where: { id: businessId } });
      await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
      await db.user.deleteMany({ where: { id: { in: [ownerId, adminId, verifiedId] } } });
    } finally { await db.$disconnect(); }
  });
  await db.user.createMany({ data: [
    { id: ownerId, role: 'BUSINESS', loginEmail: ownerId + '@example.invalid' },
    { id: adminId, role: 'ADMIN', loginEmail: adminId + '@example.invalid' },
    { id: verifiedId, role: 'ADMIN', phone: '+905' + randomInt(100_000_000, 999_999_999), phoneVerified: true }
  ] });
  await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test',
    city: randomUUID(), lat: 37, lng: 35 } });
  await db.business.create({ data: { id: businessId, ownerId, neighborhoodId, name: 'Test Bakery',
    category: 'BAKERY', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
  const request = async (path, id, body) => {
    const token = await new SignJWT({}).setProtectedHeader({ alg: 'HS256' }).setSubject(id)
      .setIssuer('sonlokma').setAudience('sonlokma-api').setExpirationTime('5m').sign(Buffer.from(secret));
    return fetch('http://127.0.0.1:' + server.address().port + path, {
      method: body ? 'POST' : 'GET', headers: { Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      ...(body && { body: JSON.stringify(body) })
    });
  };
  const pack = { title: 'Test pack', category: 'BAKERY', originalPrice: 2000, price: 1000,
    quantity: 2, pickupStart: new Date(now).toISOString(), pickupEnd: new Date(now + 3600_000).toISOString() };
  assert.equal((await request('/live-business/packages', ownerId)).status, 403);
  assert.equal((await request('/live-business/packages', ownerId, pack)).status, 403);
  assert.equal((await request('/demo-business/packages', ownerId, pack)).status, 201);
  assert.equal((await request('/demo-business/packages', ownerId)).status, 200);
  assert.equal((await request('/live-admin/pending', adminId)).status, 403);
  assert.equal((await request('/demo-admin/pending', adminId)).status, 200);
  assert.equal((await request('/live-admin/pending', verifiedId)).status, 200);
});
