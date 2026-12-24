import { URL } from 'node:url';
import assert from 'node:assert/strict';
import { randomUUID, randomInt } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';

import { issueQrTicket } from '../src/modules/qr/qr-service.js';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';
import { enqueuePickup } from '../src/modules/notifications/pickup-notification-store.js';
import { registerPushDevice } from '../src/modules/notifications/push-device-store.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('QR enqueues once for the buyer and rolls back on enqueue failure',
  { skip: !integration }, async t => {

    const url = new URL(process.env.DATABASE_URL);
    assert.ok(['localhost', '127.0.0.1'].includes(url.hostname));
    assert.equal(url.pathname, '/sonlokma_test');
    assert.ok(['postgres:', 'postgresql:'].includes(url.protocol));
    const db = new PrismaClient();
    const customerId = randomUUID();
    const ownerId = randomUUID();
    const strangerId = randomUUID();
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const otherBusinessId = randomUUID();
    const packageId = randomUUID();

    const secret = 'qr-integration-test-secret-at-least-32-characters';

    const now = Date.now();

    const options = {
      secret,
      clock: () => now
    };

    const userIds = [
      customerId,
      ownerId,
      strangerId
    ];

    t.after(async () => {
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

    await db.user.createMany({
      data: [
        {
          id: customerId,
          role: 'CUSTOMER',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        },
        {
          id: ownerId,
          role: 'BUSINESS',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        },
        {
          id: strangerId,
          role: 'BUSINESS',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        }
      ]
    });

    await db.neighborhood.create({
      data: {
        id: neighborhoodId,
        name: 'QR Test',
        district: 'Test',
        city: randomUUID(),
        lat: 37,
        lng: 35
      }
    });

    const businessData = {
      neighborhoodId,
      name: 'QR Test Business',
      category: 'MARKET',
      address: 'Test',
      lat: 37,
      lng: 35,
      status: 'APPROVED'
    };

    await db.business.createMany({
      data: [
        {
          ...businessData,
          id: businessId,
          ownerId
        },
        {
          ...businessData,
          id: otherBusinessId,
          ownerId: strangerId
        }
      ]
    });

    await db.package.create({
      data: {
        id: packageId,
        businessId,
        title: 'QR Test Package',
        category: 'MARKET',
        originalPrice: 2000,
        price: 1000,
        quantity: 20,
        available: 10,
        pickupStart: new Date(now - 60000),
        pickupEnd: new Date(now + 3600000),
        status: 'ACTIVE',
        suspendable: true
      }
    });

    const makeOrder = (
      type = 'PURCHASE',
      status = 'PAID'
    ) => db.order.create({
      data: {
        userId: customerId,
        packageId,
        type,
        status,
        quantity: 1,
        totalPrice: type === 'CLAIM' ? 0 : 1000,
        reservationExpiresAt: new Date(now - 1000),
        idempotencyKey: randomUUID()
      }
    });

    const issue = (order, userId = customerId) =>
      issueQrTicket(db, {
        orderId: order.id,
        userId
      }, options);

    const verify = (credential, userId = ownerId) =>
      verifyQrTicket(db, {
        userId,
        ...credential
      }, options);

    const order = await makeOrder();
    const { body: { token, shortCode } } = await issue(order);
    const deviceToken = randomUUID();
    const device = await db.pushDevice.create({
      data: { userId: customerId, token: deviceToken }
    });
    await db.pushDevice.create({ data: { userId: strangerId, token: randomUUID() } });
    const pending = () => db.pickupNotification.findMany({
      where: { orderId: order.id },
      select: { recipientId: true, deviceId: true }
    });
    assert.notEqual((await verify({ token }, strangerId)).status, 200);
    assert.deepEqual(await pending(), []);

    options.enqueuePickup = async (tx, event) => {
      assert.equal(await enqueuePickup(tx, event), 1);
      throw new Error('rollback after insert');
    };
    await assert.rejects(verify({ token }), /rollback after insert/);
    assert.deepEqual(await pending(), []);
    assert.equal((await db.order.findUnique({ where: { id: order.id } })).status, 'PAID');
    assert.equal((await db.qrTicket.findFirst({ where: { orderId: order.id } })).usedAt, null);

    delete options.enqueuePickup;
    const results = await Promise.all([verify({ token }), verify({ shortCode })]);
    assert.deepEqual(results.map(r => r.status).sort(), [200, 409]);
    assert.deepEqual(await pending(), [{ recipientId: customerId, deviceId: device.id }]);

    await db.$transaction(tx => registerPushDevice(tx, strangerId, deviceToken));
    assert.deepEqual(await pending(), []);
    await db.$transaction(tx => registerPushDevice(tx, customerId, deviceToken));
    assert.equal((await verify({ token })).status, 409);
    assert.deepEqual(await pending(), []);
  });
