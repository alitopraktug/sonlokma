import express from 'express';
import { once } from 'node:events';
import { createSummaryRouter } from '../src/modules/payments/summary-routes.js';
import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { URL } from 'node:url';
import { PrismaClient } from '@prisma/client';
import { dailySummary } from '../src/modules/payments/daily-summary.js';

test('invalid dates and subjects cannot reach the query', async () => {
  const db = { $queryRaw: () => assert.fail() };
  await assert.rejects(dailySummary(db, randomUUID(), '2026-02-29'), { name: 'ZodError' });
  await assert.rejects(dailySummary(db, 'bad', '2026-02-28'), { name: 'ZodError' });
});

test('closed-day validation distinguishes time errors from missing ownership', async () => {
  const owner = randomUUID();
  const db = rows => ({ $queryRaw: async () => rows });
  assert.equal(await dailySummary(db([]), owner, '2025-06-01'), null);
  await assert.rejects(dailySummary(db([{ notClosed: true }]), owner, '2025-06-01'),
    { status: 400, code: 'VALIDATION_ERROR' });
});

const enabled = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
async function checkProductionSummary(tx, ownerId, other, date) {
  const env = { NODE_ENV: 'production', APP_ENV: 'production', EMAIL_LOGIN_ENABLED: 'false' };
  let subject = { id: ownerId, role: 'BUSINESS' };
  const app = express();
  app.use('/business', createSummaryRouter(tx, (req, res, next) => {
    req.user = subject;
    next();
  }, env));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    const get = () => fetch('http://127.0.0.1:' + server.address().port + '/business/daily-summary?date=' + date);
    assert.equal((await get()).status, 403);
    const read = path => fetch('http://127.0.0.1:' + server.address().port + '/business/' + path);
    for (const path of ['orders', 'suspended']) assert.equal((await read(path)).status, 403);
    env.EMAIL_LOGIN_ENABLED = 'true';
    const response = await get();
    assert.equal(response.status, 200);
    assert.equal((await response.json()).sold, 7);
    assert.equal((await read('orders?limit=101')).status, 400);
    assert.equal((await read('orders?cursor=invalid')).status, 400);
    assert.equal((await read('suspended?ownerId=' + other)).status, 400);
    const pool = await (await read('suspended')).json();
    assert.deepEqual(pool, { total: 3, available: 1, claimed: 2 });
    assert.deepEqual(await (await read('orders')).json(), { items: [], nextCursor: null });
    const [clock] = await tx.$queryRaw`SELECT CURRENT_TIMESTAMP AS now`;
    await tx.package.updateMany({ where: { business: { ownerId } }, data: {
      pickupStart: new Date(clock.now.getTime() - 60000), pickupEnd: new Date(clock.now.getTime() + 60000)
    } });
    const first = await (await read('orders?limit=1')).json();
    assert.equal(first.items.length, 1);
    assert.equal(first.nextCursor, first.items[0].id);
    const next = await (await read('orders?cursor=' + first.nextCursor)).json();
    assert.equal(next.nextCursor, null);
    assert.ok(next.items.every(item => item.id > first.nextCursor));
    const items = [...first.items, ...next.items];
    assert.ok(items.some(item => item.type === 'CLAIM'));
    assert.ok(items.some(item => item.type === 'PURCHASE'));
    for (const item of items) {
      assert.equal(item.status, 'PAID');
      assert.notEqual(item.type, 'DONATION');
      assert.deepEqual(Object.keys(item).sort(), ['id', 'packageId', 'pickupEnd', 'quantity', 'status', 'type']);
    }
    subject = { id: other, role: 'BUSINESS' };
    assert.deepEqual(await (await read('orders')).json(), { items: [], nextCursor: null });
    assert.deepEqual(await (await read('suspended')).json(), { total: 0, available: 0, claimed: 0 });
    const isolated = await get();
    assert.equal(isolated.status, 200);
    assert.equal((await isolated.json()).sold, 0);
    const business = await tx.business.findFirst({ where: { ownerId: other } });
    await tx.business.create({ data: { ownerId: other, neighborhoodId: business.neighborhoodId,
      name: 'Second', category: 'CAFE', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
    for (const path of ['orders', 'suspended']) assert.equal((await read(path)).status, 403);
    subject = { id: randomUUID(), role: 'BUSINESS' };
    for (const path of ['orders', 'suspended']) assert.equal((await read(path)).status, 403);
    subject = { id: ownerId, role: 'CUSTOMER' };
    for (const path of ['orders', 'suspended']) assert.equal((await read(path)).status, 403);
    assert.equal((await get()).status, 403);
  } finally {
    server.close();
  }
}

test('Istanbul midnight, units, claims, owner isolation and historical carry', { skip: !enabled }, async t => {
  const url = new URL(process.env.DATABASE_URL);
  assert.ok(['localhost','127.0.0.1'].includes(url.hostname) &&
    url.pathname === '/sonlokma_test' && !url.search);
  const db = new PrismaClient();
  t.after(() => db.$disconnect());
  const rollback = new Error('test rollback');
  await assert.rejects(db.$transaction(async tx => {
    const ownerId = randomUUID();
    const businessId = randomUUID();
    const packageId = randomUUID();
    const date = '2025-06-01';
    const start = new Date('2025-05-31T21:00:00Z');
    const end = new Date('2025-06-01T21:00:00Z');
    await tx.user.create({ data: { id: ownerId, phoneVerified: true, role: 'BUSINESS',
      phone: '+905' + randomInt(100000000,999999999) } });
    const area = await tx.neighborhood.create({ data: { city: randomUUID(), district: 'Test',
      name: 'Test', lat: 37, lng: 35 } });
    await tx.business.create({ data: { id: businessId, ownerId, neighborhoodId: area.id, name: 'Test',
      category: 'CAFE', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
    await tx.package.create({ data: { id: packageId, businessId, title: 'Test', category: 'CAFE',
      quantity: 30, available: 10, originalPrice: 200, price: 100, suspendable: true,
      pickupStart: start, pickupEnd: end, status: 'ACTIVE' } });
    const order = (type, status, quantity, createdAt, pickedUpAt) => tx.order.create({ data: {
      userId: ownerId, packageId, type, status, quantity, createdAt, pickedUpAt,
      idempotencyKey: randomUUID(), totalPrice: type === 'CLAIM' ? 0 : quantity * 100,
      reservationExpiresAt: end
    } });
    await order('PURCHASE','PICKED_UP',2,start,start);
    await order('PURCHASE','PAID',3,start);
    await order('PURCHASE','PAID',1,end);
    await order('PURCHASE','CANCELLED',1,start);
    await order('PURCHASE','EXPIRED',1,start);
    const donation = await order('DONATION','PAID',3,start);
    const claim = await order('CLAIM','PICKED_UP',1,start,start);
    const later = await order('CLAIM','PAID',1,end);
    const base = { businessId, donationOrderId: donation.id, createdAt: start };
    await tx.suspendedMeal.createMany({ data: [
      { ...base, claimOrderId: claim.id, claimedAt: start, status: 'CLAIMED' },
      { ...base, claimOrderId: later.id, claimedAt: end, status: 'CLAIMED' },
      { ...base, status: 'AVAILABLE' }
    ] });
    assert.deepEqual(await dailySummary(tx, ownerId, date),
      { date, sold: 5, delivered: 3, claimed: 1, carriedForward: 2 });
    assert.equal(await dailySummary(tx, randomUUID(), date), null);
    const [clock] = await tx.$queryRaw`SELECT to_char(CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul',
      'YYYY-MM-DD') AS today`;
    for (const day of [clock.today, '2099-01-01']) {
      await assert.rejects(dailySummary(tx, ownerId, day), { status: 400, code: 'VALIDATION_ERROR' });
    }
    const late = await order('PURCHASE', 'PENDING_PAYMENT', 2, new Date(end.getTime() - 1));
    assert.equal((await dailySummary(tx, ownerId, date)).sold, 5);
    await tx.order.update({ where: { id: late.id }, data: { status: 'PAID' } });
    assert.equal((await dailySummary(tx, ownerId, date)).sold, 7);
    const other = randomUUID();
    await tx.user.create({ data: { id: other, role: 'BUSINESS', phoneVerified: true,
      phone: '+905' + randomInt(100000000,999999999) } });
    await tx.business.create({ data: { ownerId: other, neighborhoodId: area.id, name: 'Other',
      category: 'CAFE', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
    assert.deepEqual(await dailySummary(tx, other, date),
      { date, sold: 0, delivered: 0, claimed: 0, carriedForward: 0 });
    const demo = { APP_ENV: 'demo' };
    await tx.user.update({ where: { id: ownerId }, data: {
      phone: null, phoneVerified: false, loginEmail: 'business-' + ownerId + '@example.test'
    } });
    await checkProductionSummary(tx, ownerId, other, date);
    assert.equal((await dailySummary(tx, ownerId, date, demo))?.sold, 7);
    assert.equal(await dailySummary(tx, ownerId, date, { APP_ENV: 'production' }), null);
    await tx.user.update({ where: { id: ownerId }, data: {
      loginEmail: null, email: 'profile@example.test', phone: '+905' + randomInt(100000000,999999999)
    } });
    assert.equal(await dailySummary(tx, ownerId, date, demo), null);
    await tx.user.update({ where: { id: ownerId }, data: { role: 'CUSTOMER', phoneVerified: true,
      phone: '+905' + randomInt(100000000,999999999) } });
    assert.equal(await dailySummary(tx, ownerId, date), null);
    throw rollback;
  }), error => error === rollback);
});
