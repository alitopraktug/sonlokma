import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { URL } from 'node:url';
import express from 'express';
import { SignJWT } from 'jose';
import { PrismaClient } from '@prisma/client';

import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createQrRouter } from '../src/modules/qr/qr-routes.js';

const integration =
  process.env.NODE_ENV === 'test' &&
  Boolean(process.env.DATABASE_URL);

test('QR endpoints through HTTP and PostgreSQL',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);
    assert.ok(
      ['localhost', '127.0.0.1'].includes(url.hostname) &&
      url.pathname === '/sonlokma_test'
    );

    const db = new PrismaClient();
    const secret = randomBytes(32).toString('hex');
    const qrSecret = randomBytes(32).toString('hex');

    const customerId = randomUUID();
    const ownerId = randomUUID();
    const strangerId = randomUUID();
    const adminId = randomUUID();
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const otherBusinessId = randomUUID();
    const packageId = randomUUID();

    const userIds = [
      customerId, ownerId, strangerId, adminId
    ];

    let now = Date.now();

    const app = express();

    app.use('/api/v1', createQrRouter(
      db,
      createAccessTokenMiddleware(db, () => secret),
      () => qrSecret,
      () => now
    ));

    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');

    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));

      try {
        await db.qrVerificationLimit.deleteMany({
          where: { userId: { in: userIds } }
        });

        await db.qrTicket.deleteMany({
          where: { order: { packageId } }
        });

        await db.order.deleteMany({
          where: { packageId }
        });

        await db.package.deleteMany({
          where: { id: packageId }
        });

        await db.business.deleteMany({
          where: {
            id: { in: [businessId, otherBusinessId] }
          }
        });

        await db.neighborhood.deleteMany({
          where: { id: neighborhoodId }
        });

        await db.user.deleteMany({
          where: { id: { in: userIds } }
        });
      } finally {
        await db.$disconnect();
      }
    });

    const phone = randomInt(100000000, 999999995);

    await db.user.createMany({
      data: [
        [customerId, 'CUSTOMER'],
        [ownerId, 'BUSINESS'],
        [strangerId, 'BUSINESS'],
        [adminId, 'ADMIN']
      ].map(([id, role], i) => ({
        id,
        role,
        phone: '+905' + (phone + i),
        phoneVerified: true
      }))
    });

    await db.neighborhood.create({
      data: {
        id: neighborhoodId,
        name: 'HTTP QR Test',
        district: 'Test',
        city: randomUUID(),
        lat: 37,
        lng: 35
      }
    });

    const business = {
      neighborhoodId,
      name: 'HTTP Test Business',
      category: 'MARKET',
      address: 'Test',
      lat: 37,
      lng: 35,
      status: 'APPROVED'
    };

    await db.business.createMany({
      data: [
        { ...business, id: businessId, ownerId },
        {
          ...business,
          id: otherBusinessId,
          ownerId: strangerId
        }
      ]
    });

    await db.package.create({
      data: {
        id: packageId,
        businessId,
        title: 'HTTP QR Test Package',
        category: 'MARKET',
        originalPrice: 2000,
        price: 1000,
        quantity: 20,
        available: 10,
        pickupStart: new Date(now - 60000),
        pickupEnd: new Date(now + 3600000),
        status: 'ACTIVE'
      }
    });

    const makeOrder = (status = 'PAID') =>
      db.order.create({
        data: {
          userId: customerId,
          packageId,
          type: 'PURCHASE',
          quantity: 1,
          totalPrice: 1000,
          status,
          reservationExpiresAt: new Date(now - 1000),
          idempotencyKey: randomUUID()
        }
      });

    const sign = (id, expiration = '15m') =>
      new SignJWT({})
        .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
        .setSubject(id)
        .setIssuer('sonlokma')
        .setAudience('sonlokma-api')
        .setExpirationTime(expiration)
        .sign(Buffer.from(secret));

    const [
      customerToken,
      ownerToken,
      strangerToken,
      adminToken
    ] = await Promise.all(userIds.map(id => sign(id)));

    const base =
      'http://127.0.0.1:' +
      server.address().port +
      '/api/v1';

    const get = (id, access = customerToken) =>
      fetch(base + '/orders/' + id + '/qr', {
        headers: access
          ? { Authorization: 'Bearer ' + access }
          : {}
      });

    const verify = (body, access = ownerToken) =>
      fetch(base + '/business/orders/verify-qr', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          ...(access
            ? { Authorization: 'Bearer ' + access }
            : {})
        },
        body: JSON.stringify(body)
      });

    async function error(response, status, code) {
      assert.equal(response.status, status);
      const body = await response.json();
      assert.equal(body.code, code);
      assert.equal(typeof body.message, 'string');
    }

    const order = await makeOrder();

    await t.test('GET rejects missing and invalid sessions', async () => {
      await error(await get(order.id, null), 401, 'UNAUTHORIZED');
      await error(await get(order.id, 'invalid'), 401, 'UNAUTHORIZED');
    });

    await t.test('GET protects order ownership', async () => {
      await error(await get(order.id, strangerToken), 404, 'NOT_FOUND');
      await error(await get('invalid'), 404, 'NOT_FOUND');
    });

    await t.test('GET rejects unpaid orders', async () => {
      const unpaid = await makeOrder('PENDING_PAYMENT');
      await error(await get(unpaid.id), 409, 'QR_INVALID');
    });

    let ticket;

    await t.test('GET returns valid QR ticket', async () => {
      const response = await get(order.id);
      assert.equal(response.status, 200);
      assert.equal(response.headers.get('cache-control'), 'no-store');

      ticket = await response.json();

      assert.match(ticket.token, /^[A-Za-z0-9_-]{43}$/);
      assert.match(ticket.shortCode, /^[A-HJ-NP-Z2-9]{6}$/);
      assert.equal(Date.parse(ticket.expiresAt), now + 120000);
    });

    await t.test('POST rejects unauthenticated requests', async () => {
      await error(
        await verify({ token: ticket.token }, null),
        401, 'UNAUTHORIZED'
      );
    });

    await t.test('POST rejects an expired signed business session', async () => {
      const expired = await sign(ownerId, Math.floor(Date.now() / 1000) - 60);
      await error(await verify({ token: ticket.token }, expired), 401, 'UNAUTHORIZED');
    });

    await t.test('POST rejects CUSTOMER and ADMIN roles', async () => {
      for (const access of [customerToken, adminToken]) {
        await error(
          await verify({ token: ticket.token }, access),
          403, 'FORBIDDEN'
        );
      }
    });

    await t.test('POST rejects another business', async () => {
      await error(
        await verify({ token: ticket.token }, strangerToken),
        400, 'QR_INVALID'
      );
    });

    await t.test('POST requires exactly one credential', async () => {
      await error(await verify({}), 400, 'QR_INVALID');

      await error(await verify({
        token: ticket.token,
        shortCode: ticket.shortCode
      }), 400, 'QR_INVALID');
    });

    await t.test('an existing JWT loses pickup access when verification is revoked', async () => {
      const where = { id: ownerId };
      await db.user.update({ where, data: { phoneVerified: false } });
      try {
        await error(await verify({ token: ticket.token }, ownerToken), 401, 'UNAUTHORIZED');
      } finally {
        await db.user.update({ where, data: { phoneVerified: true } });
      }
    });

    await t.test('POST completes pickup with short code', async () => {
      const response = await verify({
        shortCode: ticket.shortCode
      });

      assert.equal(response.status, 200);

      const result = await response.json();

      assert.equal(result.id, order.id);
      assert.equal(result.status, 'PICKED_UP');

      const stored = await db.order.findUnique({
        where: { id: order.id }
      });

      assert.equal(stored.status, 'PICKED_UP');
      assert.ok(stored.pickedUpAt);
    });

    await t.test('POST rejects reused ticket', async () => {
      await error(
        await verify({ token: ticket.token }),
        409, 'QR_ALREADY_USED'
      );
    });

    await t.test('GET rejects delivered order', async () => {
      await error(
        await get(order.id),
        409, 'QR_ALREADY_USED'
      );
    });

    await t.test('POST rejects expired ticket', async () => {
      const second = await makeOrder();
      const response = await get(second.id);
      assert.equal(response.status, 200);
      const expired = await response.json();

      now += 121000;

      await error(
        await verify({ token: expired.token }),
        409, 'QR_EXPIRED'
      );
    });

    await t.test('POST supports valid camera token', async () => {
      const third = await makeOrder();
      const response = await get(third.id);
      assert.equal(response.status, 200);
      const fresh = await response.json();

      const delivered = await verify({ token: fresh.token });
      assert.equal(delivered.status, 200);
      assert.equal((await delivered.json()).status, 'PICKED_UP');
      await error(await verify({ shortCode: fresh.shortCode }), 409, 'QR_ALREADY_USED');
      await error(await verify({ token: fresh.token }), 409, 'QR_ALREADY_USED');
    });

    await t.test('POST enforces HTTP 429 rate limit', async () => {
      now += 61000;

      for (let i = 0; i < 10; i++) {
        await error(
          await verify({ shortCode: 'INVALID' }),
          400, 'QR_INVALID'
        );
      }

      await error(
        await verify({ shortCode: 'INVALID' }),
        429, 'RATE_LIMITED'
      );

      now += 61000;

      await error(
        await verify({ shortCode: 'INVALID' }),
        400, 'QR_INVALID'
      );
    });
  });
