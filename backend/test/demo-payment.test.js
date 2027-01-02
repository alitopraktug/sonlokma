import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { reserveOrder } from '../src/modules/orders/order-service.js';
import { demoPaymentEnabled } from '../src/modules/payments/demo-payment.js';
import { demoPaymentPage } from '../src/modules/payments/demo-payment-page.js';
import { createDemoPaymentRouter } from '../src/modules/payments/demo-payment-routes.js';
import { assertPaymentTestDatabase } from './helpers/payment-test-db.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
const host = 'demo.example.test';

async function listen(t, db, currentUser) {
  const app = express();
  app.use('/api/v1', createDemoPaymentRouter(db, (req, res, next) => {
    if (!currentUser()) return res.status(401).end();
    req.user = { id: currentUser() };
    return next();
  }, host));
  const server = app.listen(0, '127.0.0.1');
  t.after(() => { server.closeAllConnections(); server.close(); });
  await once(server, 'listening');
  return 'http://127.0.0.1:' + server.address().port;
}

test('demo payment needs the demo environment, its own switch and a host', () => {
  const env = { APP_ENV: 'demo', DEMO_PAYMENT_ENABLED: 'true', DEMO_HOST: host };
  assert.equal(demoPaymentEnabled(env), true);
  for (const change of [{ APP_ENV: 'production' }, { APP_ENV: '' }, { DEMO_PAYMENT_ENABLED: 'false' },
    { DEMO_PAYMENT_ENABLED: undefined }, { DEMO_HOST: '' }, { DEMO_HOST: 'evil.test/path' }]) {
    assert.equal(demoPaymentEnabled({ ...env, ...change }), false);
  }
});

test('every page says that no money is charged', () => {
  for (const status of ['WAITING', 'PAID', 'DECLINED', 'EXPIRED']) {
    assert.match(demoPaymentPage({ status, amountKurus: 8990 }), /Para çekilmez/);
  }
  assert.match(demoPaymentPage(null), /Para çekilmez/);
  assert.match(demoPaymentPage({ status: 'WAITING', amountKurus: 8990 }), /89,90/);
});

test('malformed ids, unknown choices and missing sessions never reach a payment', async t => {
  let user = null;
  const db = { paymentAttempt: { findUnique: async () => null } };
  const base = await listen(t, db, () => user);
  assert.equal((await fetch(base + '/api/v1/orders/' + randomUUID() + '/checkout', { method: 'POST' })).status, 401);
  user = randomUUID();
  assert.equal((await fetch(base + '/api/v1/orders/bad/checkout', { method: 'POST' })).status, 404);
  for (const token of ['bad', 'a'.repeat(64)]) {
    const page = await fetch(base + '/api/v1/payments/demo/' + token);
    assert.equal(page.status, 404);
    assert.equal(page.headers.get('cache-control'), 'no-store');
    assert.match(page.headers.get('content-security-policy'), /default-src 'none'/);
  }
});

test('demo payments settle real reservations through HTTP and PostgreSQL', { skip: !integration }, async t => {
  assertPaymentTestDatabase();
  const db = new PrismaClient();
  const [userId, stranger, neighborhoodId, businessId, packageId] = Array.from({ length: 5 }, () => randomUUID());
  const now = Date.now();
  t.after(async () => {
    try {
      await db.paymentItem.deleteMany({ where: { attempt: { order: { userId } } } });
      await db.paymentAttempt.deleteMany({ where: { order: { userId } } });
      await db.suspendedMeal.deleteMany({ where: { businessId } });
      await db.order.deleteMany({ where: { userId } });
      await db.package.deleteMany({ where: { businessId } });
      await db.business.deleteMany({ where: { id: businessId } });
      await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
      await db.user.deleteMany({ where: { id: userId } });
    } finally {
      await db.$disconnect();
    }
  });
  await db.user.create({ data: { id: userId, phone: '+905' + randomInt(100_000_000, 999_999_999), phoneVerified: true } });
  await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test', city: randomUUID(), lat: 37, lng: 35 } });
  await db.business.create({ data: { id: businessId, ownerId: userId, neighborhoodId, name: 'Test',
    category: 'MARKET', status: 'APPROVED', address: 'Test', lat: 37, lng: 35 } });
  await db.package.create({ data: { id: packageId, businessId, title: 'Test', category: 'MARKET', originalPrice: 2000,
    price: 1000, quantity: 20, available: 20, suspendable: true, status: 'ACTIVE',
    pickupStart: new Date(now), pickupEnd: new Date(now + 3_600_000) } });

  let user = userId;
  const base = await listen(t, db, () => user);
  const reserve = async (type, quantity = 1) => (await reserveOrder(db,
    { userId, packageId, quantity, type, idempotencyKey: randomUUID() }, () => Date.now())).body.id;
  const checkout = id => fetch(base + '/api/v1/orders/' + id + '/checkout', { method: 'POST' });
  const open = async id => {
    const response = await checkout(id);
    assert.equal(response.status, 200);
    const { paymentPageUrl } = await response.json();
    assert.ok(paymentPageUrl.startsWith('https://' + host + '/api/v1/payments/demo/'));
    return base + new globalThis.URL(paymentPageUrl).pathname;
  };
  const choose = (page, sonuc) => fetch(page, { method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body: 'sonuc=' + sonuc });
  const status = async id => (await db.order.findUniqueOrThrow({ where: { id } })).status;

  await t.test('approval pays once and a repeated click changes nothing', async () => {
    const id = await reserve('PURCHASE');
    const page = await open(id);
    assert.match(await (await fetch(page)).text(), /10,00/);
    assert.equal(await status(id), 'PENDING_PAYMENT');
    await choose(page, 'baska');
    assert.equal(await status(id), 'PENDING_PAYMENT');
    for (let click = 0; click < 2; click++) {
      assert.match(await (await choose(page, 'onay')).text(), /Deneme ödemesi tamam/);
      assert.equal(await status(id), 'PAID');
    }
    assert.equal(await db.paymentItem.count({ where: { attempt: { orderId: id } } }), 1);
    assert.equal((await checkout(id)).status, 409);
  });

  await t.test('a declined payment can be tried again', async () => {
    const id = await reserve('PURCHASE');
    const first = await open(id);
    assert.match(await (await choose(first, 'ret')).text(), /başarısız/);
    assert.equal(await status(id), 'PENDING_PAYMENT');
    await choose(first, 'onay');
    assert.equal(await status(id), 'PENDING_PAYMENT');
    await choose(await open(id), 'onay');
    assert.equal(await status(id), 'PAID');
  });

  await t.test('reopening replaces the previous address', async () => {
    const id = await reserve('PURCHASE');
    const old = await open(id);
    const latest = await open(id);
    assert.equal((await choose(old, 'onay')).status, 404);
    assert.equal(await status(id), 'PENDING_PAYMENT');
    await choose(latest, 'onay');
    assert.equal(await status(id), 'PAID');
    assert.equal(await db.paymentAttempt.count({ where: { orderId: id } }), 1);
  });

  await t.test('a donation creates its suspended meals exactly once', async () => {
    const id = await reserve('DONATION', 3);
    const page = await open(id);
    await Promise.all([choose(page, 'onay'), choose(page, 'onay')]);
    assert.equal(await db.suspendedMeal.count({ where: { donationOrderId: id } }), 3);
  });

  await t.test('strangers and expired reservations are refused', async () => {
    const id = await reserve('PURCHASE');
    user = stranger;
    assert.equal((await checkout(id)).status, 404);
    user = userId;
    const page = await open(id);
    await db.order.update({ where: { id }, data: { reservationExpiresAt: new Date(Date.now() - 1000) } });
    assert.match(await (await choose(page, 'onay')).text(), /süresi doldu/);
    assert.equal(await status(id), 'PENDING_PAYMENT');
    const late = await checkout(id);
    assert.equal(late.status, 409);
    assert.equal((await late.json()).code, 'RESERVATION_EXPIRED');
    assert.equal(await db.paymentReversal.count({ where: { attempt: { orderId: id } } }), 0);
  });
});
