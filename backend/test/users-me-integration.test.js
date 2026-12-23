import assert from 'node:assert/strict';
import { createHmac, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import express from 'express';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createRefreshService, issueTokens } from '../src/modules/auth/session-service.js';
import { createUsersRouter } from '../src/modules/users/users-routes.js';
import { createPushDevicesRouter } from '../src/modules/notifications/push-devices-routes.js';
import { createOtpService } from '../src/modules/auth/otp-service.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('users/me: silme kilitli, yenileme silinen hesaba token vermez, tasarruf sipariş anı fiyatından',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    const secret = randomBytes(32).toString('hex');
    const userId = randomUUID();
    const ownerId = randomUUID();
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const packageId = randomUUID();
    const app = express();
    const authenticate = createAccessTokenMiddleware(db, () => secret);
    app.use('/me', createPushDevicesRouter(db, authenticate));
    app.use('/me', createUsersRouter(db, authenticate));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const base = `http://127.0.0.1:${server.address().port}/me`;
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(r => server.close(r));
      try {
        await db.order.deleteMany({ where: { userId } });
        await db.package.deleteMany({ where: { id: packageId } });
        await db.business.deleteMany({ where: { id: businessId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: { in: [userId, ownerId] } } });
      } finally {
        await db.$disconnect();
      }
    });

    const n = randomInt(100_000_000, 999_999_998);
    await db.user.createMany({ data: [
      { id: userId, phone: '+905' + n, phoneVerified: true, name: 'Ayşe' },
      { id: ownerId, phone: '+905' + (n + 1), phoneVerified: true, role: 'BUSINESS' }
    ] });
    await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Moda', district: 'Kadıköy', city: randomUUID(), lat: 41, lng: 29 } });
    await db.business.create({ data: { id: businessId, ownerId, neighborhoodId, name: 'Fırın', category: 'BAKERY',
      status: 'APPROVED', address: 'A', lat: 41, lng: 29 } });
    const now = Date.now();
    await db.package.create({ data: { id: packageId, businessId, title: 'Paket', category: 'BAKERY',
      originalPrice: 99999, price: 5000, quantity: 5, available: 5, status: 'ACTIVE',
      pickupStart: new Date(now), pickupEnd: new Date(now + 3_600_000) } });
    const order = { userId, packageId, type: 'PURCHASE', status: 'PICKED_UP', idempotencyKey: randomUUID(),
      reservationExpiresAt: new Date(now) };
    await db.order.createMany({ data: [
      { ...order, quantity: 2, totalPrice: 10000, originalUnitPrice: 15000 },
      { ...order, idempotencyKey: randomUUID(), quantity: 1, totalPrice: 5000 } // eski sipariş, fiyatı yok
    ] });

    const tokens = await db.$transaction(tx => issueTokens(tx, { id: userId, role: 'CUSTOMER' }, secret, now));
    const auth = { Authorization: `Bearer ${tokens.accessToken}` };

    // İki eşzamanlı PATCH: kilitlenmeden ikisi de biter, son yazan kazanır.
    const patch = name => fetch(base, { method: 'PATCH', body: JSON.stringify({ name }),
      headers: { ...auth, 'Content-Type': 'application/json' } });
    const results = await Promise.all(Array.from({ length: 6 }, (_, i) => patch('Ad ' + i)));
    assert.deepEqual(results.map(r => r.status), Array(6).fill(200));
    assert.match((await db.user.findUnique({ where: { id: userId } })).name, /^Ad \d$/);

    const contactPhone = '+905321234567';
    await db.user.update({ where: { id: ownerId }, data: { contactPhone } });
    const contact = await fetch(base, { method: 'PATCH', body: JSON.stringify({ contactPhone }),
      headers: { ...auth, 'Content-Type': 'application/json' } });
    assert.equal(contact.status, 200);
    assert.equal((await contact.json()).contactPhone, contactPhone);
    assert.equal(await db.user.count({ where: { id: { in: [userId, ownerId] }, contactPhone } }), 2);
    const me = await (await fetch(base, { headers: auth })).json();
    assert.equal(me.phoneVerified, true);
    assert.equal(me.phone, '+905' + n);
    assert.equal(me.contactPhone, contactPhone);
    // Paketin güncel normal fiyatı (999,99) değil, sipariş anındaki 150,00 kullanılır.
    assert.deepEqual(me.impact, { packagesSaved: 3, moneySaved: 20000 });

    // Silme ve yenileme aynı anda: yenileme silmeden sonra sıralanırsa token alamaz.
    const refresh = createRefreshService({ db, jwtSecret: secret });
    const [del, refreshed] = await Promise.all([
      fetch(base, { method: 'DELETE', headers: auth }),
      refresh({ refreshToken: tokens.refreshToken })
    ]);
    assert.equal(del.status, 204);
    const user = await db.user.findUnique({ where: { id: userId } });
    assert.ok(user.deletedAt);
    assert.equal(user.phone, null);
    assert.equal(user.contactPhone, null);
    assert.equal(await db.refreshSession.count({ where: { userId } }), 0,
      'yenileme silmeyle yarışsa bile silinen hesaba oturum kalmamalı');
    // Yenileme önce bittiyse yeni oturumu da silme tarafından silinmiştir (yukarıdaki sayım).
    void refreshed;
    assert.equal((await fetch(base, { headers: auth })).status, 401);
    assert.equal((await fetch(base, { method: 'DELETE', headers: auth })).status, 401);

    await t.test('OTP doğrulaması ve cihaz kaydı hesap silmeyle yarışınca silinen hesapta iz kalmaz', async () => {
      for (let round = 0; round < 5; round++) {
        const id = randomUUID();
        const phone = '+905' + randomInt(100_000_000, 999_999_999);
        await db.user.create({ data: { id, phone, phoneVerified: true, name: 'Yarış' } });
        const codes = [];
        const otpSecret = randomBytes(32).toString('hex');
        const otp = createOtpService({ db, otpSecret, jwtSecret: secret,
          sendSms: (_p, code) => codes.push(code) });
        await otp.send({ phone });
        const session = await db.$transaction(tx => issueTokens(tx, { id, role: 'CUSTOMER' }, secret, Date.now()));
        const headers = { Authorization: 'Bearer ' + session.accessToken, 'Content-Type': 'application/json' };
        const [verified, device, del] = await Promise.all([
          otp.verify({ phone, code: codes[0] }),
          fetch(base + '/device-token', { method: 'POST', headers, body: JSON.stringify({ token: 'fcm-' + id }) }),
          fetch(base, { method: 'DELETE', headers })
        ]);
        assert.equal(del.status, 204);
        assert.ok([200, 400].includes(verified.status), 'OTP hata fırlatmamalı: ' + verified.status);
        assert.ok([204, 401].includes(device.status));
        const user = await db.user.findUnique({ where: { id } });
        assert.ok(user.deletedAt);
        assert.equal(user.phone, null);
        assert.equal(user.phoneVerified, false, 'silinen hesap OTP ile yeniden doğrulanmış görünmemeli');
        assert.equal(await db.refreshSession.count({ where: { userId: id } }), 0);
        assert.equal(await db.pushDevice.count({ where: { userId: id } }), 0);
        const phoneKey = createHmac('sha256', otpSecret).update('phone:' + phone).digest('hex');
        await db.otpChallenge.deleteMany({ where: { phoneKey } });
        await db.user.deleteMany({ where: { id } });
      }
    });
  });
