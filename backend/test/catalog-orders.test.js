import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import express from 'express';
import { SignJWT } from 'jose';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createCatalogRouter } from '../src/modules/catalog/catalog-routes.js';
import { createOrdersRouter } from '../src/modules/orders/order-routes.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('catalog and purchase reservations through HTTP and PostgreSQL', { skip: !integration }, async t => {
  const db = new PrismaClient();
  const secret = randomBytes(32).toString('hex');
  const ownerId = randomUUID();
  const customerId = randomUUID();
  const otherId = randomUUID();
  const neighborhoodId = randomUUID();
  const businessId = randomUUID();
  const pendingBusinessId = randomUUID();
  const packageId = randomUUID();
  const secondPackageId = randomUUID();
  const pendingPackageId = randomUUID();
  const city = randomUUID();
  let now = Date.now();
  const authenticate = createAccessTokenMiddleware(db, () => secret);
  const app = express();
  app.use('/api/v1', createCatalogRouter(db, authenticate, () => now));
  app.use('/api/v1/orders', createOrdersRouter(db, authenticate, () => now));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    try {
      await db.order.deleteMany({ where: { userId: { in: [customerId, otherId] } } });
      await db.package.deleteMany({ where: { businessId: { in: [businessId, pendingBusinessId] } } });
      await db.business.deleteMany({ where: { ownerId } });
      await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
      await db.user.deleteMany({ where: { id: { in: [ownerId, customerId, otherId] } } });
    } finally {
      await db.$disconnect();
    }
  });

  const number = randomInt(100_000_000, 999_999_997);
  await db.user.createMany({ data: [
    { id: ownerId, role: 'BUSINESS', phone: '+905' + number, phoneVerified: true },
    { id: customerId, phone: '+905' + (number + 1), phoneVerified: true },
    { id: otherId, phone: '+905' + (number + 2), phoneVerified: true }
  ] });
  await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Cafera�a', district: 'Kad�k�y', city, lat: 41, lng: 29 } });
  await db.business.createMany({ data: [
    { id: businessId, ownerId, neighborhoodId, name: 'Test F�r�n�', category: 'BAKERY',
      status: 'APPROVED', address: 'Test 1', lat: 41, lng: 29 },
    { id: pendingBusinessId, ownerId, neighborhoodId, name: 'Test Market', category: 'MARKET',
      status: 'PENDING', address: 'Test 2', lat: 41, lng: 29 }
  ] });
  const pack = {
    title: 'Ak�am paketi', category: 'BAKERY', originalPrice: 2500, price: 1000, quantity: 1, available: 1,
    pickupStart: new Date(now + 30 * 60_000), pickupEnd: new Date(now + 90 * 60_000), allergens: ['GLUTEN']
  };
  await db.package.createMany({ data: [
    { ...pack, id: packageId, businessId },
    { ...pack, id: secondPackageId, businessId },
    { ...pack, id: pendingPackageId, businessId: pendingBusinessId }
  ] });

  const token = id => new SignJWT({ role: 'CUSTOMER' }).setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
    .setSubject(id).setIssuer('sonlokma').setAudience('sonlokma-api').setExpirationTime('15m')
    .sign(Buffer.from(secret));
  const [customerToken, otherToken] = await Promise.all([token(customerId), token(otherId)]);
  const base = 'http://127.0.0.1:' + server.address().port + '/api/v1';
  const get = (path, access = customerToken) => fetch(base + path, {
    headers: access ? { Authorization: 'Bearer ' + access } : {}
  });
  const reserve = (key, id = packageId, access = customerToken, quantity = 1) => fetch(base + '/orders', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + access, 'Idempotency-Key': key, 'Content-Type': 'application/json' },
    body: JSON.stringify({ packageId: id, quantity })
  });

  assert.equal((await get('/neighborhoods', null)).status, 401);
  assert.equal((await get('/neighborhoods', 'invalid')).status, 401);
  const neighborhoods = await (await get('/neighborhoods?city=' + city + '&q=Cafer')).json();
  assert.deepEqual(neighborhoods, [{ id: neighborhoodId, name: 'Cafera�a', district: 'Kad�k�y', city, center: { lat: 41, lng: 29 } }]);
  assert.equal((await get('/packages/nearby?lat=41')).status, 400);
  assert.equal((await get('/packages/nearby?lat=41&lng=29&cursor=invalid')).status, 400);
  const nearby = '/packages/nearby?neighborhoodId=' + neighborhoodId;
  const first = await (await get(nearby + '&limit=1')).json();
  assert.equal(first.items.length, 1);
  assert.equal(first.items[0].distanceMeters, null);
  assert.ok(first.nextCursor);
  const second = await (await get(nearby + '&limit=1&cursor=' + first.nextCursor)).json();
  assert.deepEqual(new Set([first.items[0].id, second.items[0].id]), new Set([packageId, secondPackageId]));
  assert.equal(second.nextCursor, null);
  const geo = await (await get('/packages/nearby?lat=41&lng=29&radius=1')).json();
  assert.equal(geo.items.find(item => item.id === packageId).distanceMeters, 0);
  const detail = await (await get('/packages/' + packageId)).json();
  assert.deepEqual(detail.allergens, ['GLUTEN']);
  assert.equal((await get('/packages/' + pendingPackageId)).status, 404);
  assert.equal((await reserve(randomUUID(), pendingPackageId)).status, 409);

  const key = randomUUID();
  const [request, retry] = await Promise.all([reserve(key), reserve(key)]);
  assert.equal(request.status, 201);
  assert.equal(retry.status, 201);
  const order = await request.json();
  assert.deepEqual(await retry.json(), order);
  assert.equal(order.totalPrice, 1000);
  assert.equal(order.reservationExpiresAt, new Date(now + 600_000).toISOString());
  assert.equal((await reserve(key, secondPackageId)).status, 409);
  const competingKey = randomUUID();
  const noStock = await reserve(competingKey, packageId, otherToken);
  assert.equal(noStock.status, 409);
  assert.equal((await noStock.json()).code, 'OUT_OF_STOCK');
  assert.equal((await get('/orders/' + order.id, otherToken)).status, 404);
  assert.equal((await (await get('/orders/me', otherToken)).json()).items.length, 0);
  assert.equal((await (await get(nearby)).json()).items.length, 1);

  now += 600_000;
  assert.equal((await (await get('/orders/' + order.id)).json()).status, 'EXPIRED');
  assert.equal((await (await get(nearby)).json()).items.length, 2);
  const next = await reserve(competingKey, packageId, otherToken);
  assert.equal(next.status, 201);
  assert.equal((await db.order.findUnique({ where: { id: order.id } })).status, 'EXPIRED');
  assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);

  const race = await Promise.all([reserve(randomUUID(), secondPackageId), reserve(randomUUID(), secondPackageId, otherToken)]);
  assert.deepEqual(race.map(response => response.status).sort(), [201, 409]);
  assert.equal(await db.order.count({ where: { packageId: secondPackageId } }), 1);
});
