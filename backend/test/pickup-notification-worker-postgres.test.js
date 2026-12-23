import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { URL } from 'node:url';
import { PrismaClient } from '@prisma/client';
import { deliverNextPickupNotification, processPickupNotifications } from '../src/modules/notifications/pickup-notification-worker.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('pickup leases, retry, crash recovery and device isolation in PostgreSQL', { skip: !integration }, async t => {
  const url = new URL(process.env.DATABASE_URL);
  assert.ok(['postgres:', 'postgresql:'].includes(url.protocol));
  assert.ok(['localhost', '127.0.0.1'].includes(url.hostname));
  assert.equal(url.pathname, '/sonlokma_test');

  const db = new PrismaClient();
  const customerId = randomUUID(), ownerId = randomUUID(), otherId = randomUUID();
  const neighborhoodId = randomUUID(), businessId = randomUUID(), packageId = randomUUID(), orderId = randomUUID();
  const now = Date.now();
  const userIds = [customerId, ownerId, otherId];
  const scope = { orderId, env: { APP_ENV: 'production' } };
  t.after(async () => {
    try {
      await db.pickupNotification.deleteMany({ where: { orderId } });
      await db.pushDevice.deleteMany({ where: { userId: { in: userIds } } });
      await db.order.deleteMany({ where: { id: orderId } });
      await db.package.deleteMany({ where: { id: packageId } });
      await db.business.deleteMany({ where: { id: businessId } });
      await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
      await db.user.deleteMany({ where: { id: { in: userIds } } });
    } finally { await db.$disconnect(); }
  });
  await db.user.createMany({ data: userIds.map(id => ({
    id, role: id === ownerId ? 'BUSINESS' : 'CUSTOMER',
    phone: '+905' + randomInt(100_000_000, 1_000_000_000), phoneVerified: true
  })) });
  await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Worker Test', district: 'Test',
    city: randomUUID(), lat: 37, lng: 35 } });
  await db.business.create({ data: { id: businessId, ownerId, neighborhoodId, name: 'Worker test',
    category: 'MARKET', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
  await db.package.create({ data: { id: packageId, businessId, title: 'Worker test', category: 'MARKET',
    price: 1000, originalPrice: 2000, quantity: 1, available: 0, status: 'SOLD_OUT',
    pickupStart: new Date(now - 1000), pickupEnd: new Date(now + 60_000) } });
  await db.order.create({ data: { id: orderId, packageId, userId: customerId, type: 'PURCHASE',
    quantity: 1, totalPrice: 1000, status: 'PICKED_UP', pickedUpAt: new Date(now),
    reservationExpiresAt: new Date(now - 1000), idempotencyKey: randomUUID() } });
  const device = await db.pushDevice.create({ data: { userId: customerId, token: randomUUID() } });
  const makeJob = (fields = {}) => db.pickupNotification.create({ data: {
    orderId, deviceId: device.id, recipientId: customerId, availableAt: new Date(0), ...fields
  } });
  const count = () => db.pickupNotification.count({ where: { orderId } });
  const sent = [];
  const send = msg => sent.push(msg.data.eventId);

  // Two independent consumers compete for one event and only one sends.
  const first = await makeJob();
  assert.deepEqual((await Promise.all([
    deliverNextPickupNotification(db, send, scope),
    deliverNextPickupNotification(db, send, scope)
  ])).sort(), [false, true]);
  assert.deepEqual(sent, [first.id]);
  assert.equal(await count(), 0);

  // FCM may accept a request before the process crashes. Reclaim the expired lease
  // and reuse the same opaque event ID rather than generating a new one.
  const crashed = await makeJob({ attempts: 1, leaseId: randomUUID(), availableAt: new Date(now + 60_000) });
  assert.equal(await deliverNextPickupNotification(db, send, scope), false);
  await db.pickupNotification.update({ where: { id: crashed.id }, data: { availableAt: new Date(0) } });
  await deliverNextPickupNotification(db, async msg => {
    sent.push(msg.data.eventId);
    throw new Error('temporary failure');
  }, scope);
  const retry = await db.pickupNotification.findUniqueOrThrow({ where: { id: crashed.id } });
  assert.equal(retry.attempts, 2);
  assert.equal(retry.leaseId, null);
  assert.ok(retry.availableAt > new Date());
  assert.equal(await deliverNextPickupNotification(db, send, scope), false);
  await db.pickupNotification.update({ where: { id: crashed.id }, data: { availableAt: new Date(0) } });
  await deliverNextPickupNotification(db, send, scope);
  assert.deepEqual(sent, [first.id, crashed.id, crashed.id]);

  await makeJob({ attempts: 5, leaseId: randomUUID(), availableAt: new Date(0) });
  await processPickupNotifications(db, send, scope);
  assert.equal(await count(), 0);
  assert.deepEqual(sent, [first.id, crashed.id, crashed.id]);

  // An account switch before dispatch makes the pending job ineligible even if
  // a stale row escaped the registration cleanup. No FCM call may be made.
  await makeJob();
  await db.pushDevice.update({ where: { id: device.id }, data: { userId: otherId } });
  await deliverNextPickupNotification(db, () => assert.fail('wrong account'), scope);
  assert.equal(await count(), 0);
  assert.equal((await db.pushDevice.findUniqueOrThrow({ where: { id: device.id } })).userId, otherId);

  await db.pushDevice.update({ where: { id: device.id }, data: { userId: customerId } });
  await makeJob();
  await db.user.update({ where: { id: customerId }, data: { phoneVerified: false } });
  await deliverNextPickupNotification(db, () => assert.fail('unverified recipient'), scope);
  assert.equal(await count(), 0);
  await db.user.update({ where: { id: customerId }, data: { phoneVerified: true, deletedAt: new Date() } });
  await makeJob();
  await deliverNextPickupNotification(db, () => assert.fail('deleted recipient'), scope);
  assert.equal(await count(), 0);
  await db.user.update({ where: { id: customerId }, data: { deletedAt: null } });

  // Invalid token must not delete a token reassigned mid-send to another user.
  await makeJob();
  const invalid = () => Object.assign(new Error('invalid token'), { code: 'messaging/registration-token-not-registered' });
  await deliverNextPickupNotification(db, async () => {
    await db.pushDevice.update({ where: { id: device.id }, data: { userId: otherId } });
    throw invalid();
  }, scope);
  assert.equal(await count(), 0);
  assert.equal((await db.pushDevice.findUniqueOrThrow({ where: { id: device.id } })).userId, otherId);
  await db.pushDevice.update({ where: { id: device.id }, data: { userId: customerId } });
  await makeJob();
  await deliverNextPickupNotification(db, async () => { throw invalid(); }, scope);
  assert.equal(await count(), 0);
  assert.equal(await db.pushDevice.findUnique({ where: { id: device.id } }), null);
});
