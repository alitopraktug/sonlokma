import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { enqueuePickup } from '../src/modules/notifications/pickup-notification-store.js';
import { registerPushDevice } from '../src/modules/notifications/push-device-store.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);
const eventFor = (orderId, recipientId) => ({
  type: 'ORDER_PICKED_UP', eventId: 'ORDER_PICKED_UP:' + orderId, orderId, recipientId
});

test('pickup outbox rejects malformed event before accessing the database', async () => {
  const event = eventFor(randomUUID(), randomUUID());
  await assert.rejects(enqueuePickup({}, { ...event, eventId: 'unrelated' }), { name: 'ZodError' });
  await assert.rejects(enqueuePickup({}, { ...event, recipientId: 'not-a-uuid' }), { name: 'ZodError' });
  await assert.rejects(enqueuePickup({}, { ...event, type: 'DONATION_CLAIMED' }), { name: 'ZodError' });
});

test('pickup outbox is transactional, deduplicated and isolated across device accounts',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    t.after(() => db.$disconnect());
    const [buyerId, otherId, ownerId] = Array.from({ length: 3 }, () => randomUUID());
    const orderId = randomUUID();
    const token = 'pickup-' + randomUUID();
    const secondToken = 'pickup-' + randomUUID();
    const otherToken = 'pickup-' + randomUUID();
    const phone = randomInt(100_000_000, 999_999_995);
    const rollback = new Error('rollback pickup fixture');

    await assert.rejects(db.$transaction(async tx => {
      await tx.user.createMany({ data: [buyerId, otherId, ownerId].map((id, i) =>
        ({ id, phone: '+905' + (phone + i), phoneVerified: true })) });
      const neighborhood = await tx.neighborhood.create({ data: {
        name: 'Test', district: 'Test', city: randomUUID(), lat: 37, lng: 35
      } });
      const business = await tx.business.create({ data: {
        ownerId, neighborhoodId: neighborhood.id, name: 'Test', category: 'MARKET',
        address: 'Test', lat: 37, lng: 35, status: 'APPROVED'
      } });
      const pack = await tx.package.create({ data: {
        businessId: business.id, title: 'Test', category: 'MARKET', originalPrice: 2000,
        price: 1000, quantity: 2, available: 1, pickupStart: new Date(),
        pickupEnd: new Date(Date.now() + 60_000)
      } });
      await tx.order.create({ data: {
        id: orderId, userId: buyerId, packageId: pack.id, type: 'PURCHASE',
        quantity: 1, totalPrice: 1000, originalUnitPrice: 2000, status: 'PAID',
        idempotencyKey: randomUUID(), reservationExpiresAt: new Date(Date.now() + 60_000)
      } });
      assert.equal(await registerPushDevice(tx, buyerId, token), true);
      assert.equal(await registerPushDevice(tx, buyerId, secondToken), true);
      assert.equal(await registerPushDevice(tx, otherId, otherToken), true);
      const event = eventFor(orderId, buyerId);
      const pending = () => tx.pickupNotification.findMany({
        where: { orderId }, include: { device: true }
      });

      assert.equal(await enqueuePickup(tx, event), 0);
      await tx.order.update({ where: { id: orderId }, data: {
        status: 'PICKED_UP', pickedUpAt: new Date()
      } });
      assert.equal(await enqueuePickup(tx, eventFor(orderId, otherId)), 0);
      await tx.user.update({ where: { id: buyerId }, data: { phoneVerified: false } });
      assert.equal(await enqueuePickup(tx, event), 0);
      await tx.user.update({ where: { id: buyerId }, data: { loginEmail: buyerId + '@example.invalid' } });
      assert.equal(await enqueuePickup(tx, event, { env: { APP_ENV: 'production' } }), 0);
      assert.equal(await enqueuePickup(tx, event, { env: { APP_ENV: 'demo' } }), 2);
      await tx.pickupNotification.deleteMany({ where: { orderId } });
      await tx.user.update({ where: { id: buyerId }, data: { phoneVerified: true, loginEmail: null } });
      assert.equal(await enqueuePickup(tx, event), 2);
      assert.equal(await enqueuePickup(tx, event), 0);
      assert.deepEqual(new Set((await pending()).map(job => job.device.token)), new Set([token, secondToken]));
      assert.ok((await pending()).every(job => job.recipientId === buyerId));

      assert.equal(await registerPushDevice(tx, buyerId, token), true);
      assert.equal((await pending()).length, 2);
      assert.equal(await registerPushDevice(tx, otherId, token), true);
      assert.deepEqual((await pending()).map(job => job.device.token), [secondToken]);
      assert.equal(await registerPushDevice(tx, buyerId, token), true);
      assert.deepEqual((await pending()).map(job => job.device.token), [secondToken]);
      await tx.pushDevice.deleteMany({ where: { token: secondToken, userId: buyerId } });
      assert.equal((await pending()).length, 0);

      // A subsequent insert must roll back with the surrounding order transaction.
      assert.equal(await enqueuePickup(tx, event), 1);
      await tx.user.update({ where: { id: buyerId }, data: { deletedAt: new Date() } });
      assert.equal(await enqueuePickup(tx, event), 0);
      assert.equal(await registerPushDevice(tx, buyerId, secondToken), false);
      await tx.pushDevice.deleteMany({ where: { userId: buyerId } });
      assert.equal((await pending()).length, 0);
      await tx.user.update({ where: { id: buyerId }, data: { deletedAt: null } });
      assert.equal(await registerPushDevice(tx, buyerId, token), true);
      assert.equal(await enqueuePickup(tx, event), 1);
      throw rollback;
    }, { timeout: 20_000 }), error => error === rollback);

    assert.equal(await db.order.count({ where: { id: orderId } }), 0);
    assert.equal(await db.pickupNotification.count({ where: { orderId } }), 0);
  });
