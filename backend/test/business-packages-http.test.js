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
import { createBusinessPackagesRouter } from '../src/modules/business/package-routes.js';
import { reserveOrder } from '../src/modules/orders/order-service.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('business publication and stock changes through HTTP and PostgreSQL',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);
    assert.ok(['localhost', '127.0.0.1'].includes(url.hostname) && url.pathname === '/sonlokma_test');

    const db = new PrismaClient();
    const secret = randomBytes(32);
    const authenticate = createAccessTokenMiddleware(db, () => secret.toString('hex'));
    const owner = randomUUID();
    const foreign = randomUUID();
    const customer = randomUUID();
    const pending = randomUUID();
    const userIds = [owner, foreign, customer, pending];
    const neighborhoodId = randomUUID();
    const now = Date.now();
    const app = express();
    app.use('/business', createBusinessPackagesRouter(db, authenticate, () => now));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
      try {
        await db.order.deleteMany({ where: { userId: customer } });
        await db.package.deleteMany({ where: { business: { neighborhoodId } } });
        await db.business.deleteMany({ where: { neighborhoodId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: { in: userIds } } });
      } finally {
        await db.$disconnect();
      }
    });

    const phone = randomInt(100_000_000, 999_999_996);
    await db.user.createMany({ data: userIds.map((id, index) => ({
      id, role: id === customer ? 'CUSTOMER' : 'BUSINESS', phone: '+905' + (phone + index), phoneVerified: true
    })) });
    await db.neighborhood.create({ data: {
      id: neighborhoodId, name: neighborhoodId, district: 'Test', city: 'Test', lat: 41, lng: 29
    } });
    await db.business.createMany({ data: [owner, foreign, pending].map(ownerId => ({
      ownerId, neighborhoodId, name: 'Test Bakery', category: 'BAKERY',
      address: 'Test address', lat: 41, lng: 29, status: ownerId === pending ? 'PENDING' : 'APPROVED'
    })) });
    const token = id => new SignJWT({}).setProtectedHeader({ alg: 'HS256' })
      .setSubject(id).setIssuer('sonlokma').setAudience('sonlokma-api').setExpirationTime('5m')
      .sign(Buffer.from(secret.toString('hex')));
    const request = async (method, path, user, body) => fetch(
      'http://127.0.0.1:' + server.address().port + '/business/packages' + path, {
        method, headers: {
          'Content-Type': 'application/json', ...(user && { Authorization: 'Bearer ' + await token(user) })
        }, body: JSON.stringify(body)
      });

    const input = {
      title: 'Bread', category: 'BAKERY', originalPrice: 1200, price: 600, quantity: 3,
      pickupStart: new Date(now + 60_000).toISOString(),
      pickupEnd: new Date(now + 7200_000).toISOString()
    };
    assert.equal((await request('POST', '', null, input)).status, 401);
    assert.equal((await request('POST', '', customer, input)).status, 403);
    assert.equal((await request('POST', '', pending, input)).status, 403);
    for (const price of [0, -1]) {
      const rejected = await request('POST', '', owner, { ...input, price });
      assert.equal(rejected.status, 400);
      assert.equal((await rejected.json()).code, 'VALIDATION_ERROR');
    }
    assert.equal(await db.package.count({ where: { business: { ownerId: owner } } }), 0);
    const created = await request('POST', '', owner, { ...input, price: 1 });
    assert.equal(created.status, 201);
    const pack = await created.json();
    assert.equal(pack.available, 3);
    assert.equal(pack.status, 'ACTIVE');
    assert.equal(pack.business.name, 'Test Bakery');
    assert.equal(pack.distanceMeters, null);
    const path = '/' + pack.id;
    assert.equal((await request('PATCH', path, foreign, input)).status, 404);
    assert.equal((await request('DELETE', path, foreign)).status, 404);
    assert.deepEqual(await (await request('GET', '', foreign)).json(), { items: [], nextCursor: null });

    assert.equal(pack.price, 1);
    for (const price of [0, -1]) {
      const rejected = await request('PATCH', path, owner, { ...input, price });
      assert.equal(rejected.status, 400);
      assert.equal((await rejected.json()).code, 'VALIDATION_ERROR');
    }
    const where = { id: pack.id };
    assert.equal((await db.package.findUniqueOrThrow({ where })).price, 1);
    const regular = await request('PATCH', path, owner, input);
    assert.equal(regular.status, 200);
    assert.equal((await regular.json()).price, input.price);
    const minimum = await request('PATCH', path, owner, { ...input, price: 1 });
    assert.equal(minimum.status, 200);
    assert.equal((await minimum.json()).price, 1);

    const reserved = await reserveOrder(db, {
      userId: customer, packageId: pack.id, quantity: 2, idempotencyKey: randomUUID()
    }, () => now);
    assert.equal(reserved.status, 201);
    assert.equal((await request('PATCH', path, owner, { ...input, quantity: 1 })).status, 400);
    const updated = await request('PATCH', path, owner, { ...input, quantity: 5 });
    assert.equal(updated.status, 200);
    assert.equal((await updated.json()).available, 3);
    assert.equal((await request('DELETE', path, owner)).status, 204);
    assert.equal((await db.package.findUnique({ where: { id: pack.id } })).status, 'EXPIRED');
    assert.equal(await db.order.count({ where: { packageId: pack.id } }), 1);
  });
