import { URL } from 'node:url';
import assert from 'node:assert/strict';
import { randomUUID, randomInt } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';

import { issueQrTicket } from '../src/modules/qr/qr-service.js';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';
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
    const events = [];
    options.enqueuePickup = async (tx, event) => {
      assert.equal((await tx.order.findUnique({ where: { id: order.id } })).status, 'PICKED_UP');
      throw new Error('queue unavailable ' + event.orderId);
    };
    assert.notEqual((await verify({ token }, strangerId)).status, 200);
    await assert.rejects(verify({ token }), /queue unavailable/);
    assert.equal((await db.order.findUnique({ where: { id: order.id } })).status, 'PAID');
    assert.equal((await db.qrTicket.findFirst({ where: { orderId: order.id } })).usedAt, null);
    options.enqueuePickup = async (tx, event) => {
      assert.ok(tx.order);
      events.push(event);
    };
    const results = await Promise.all([verify({ token }), verify({ shortCode })]);
    assert.deepEqual(results.map(r => r.status).sort(), [200, 409]);
    assert.deepEqual(events, [{
      type: 'ORDER_PICKED_UP', eventId: 'ORDER_PICKED_UP:' + order.id,
      orderId: order.id, recipientId: customerId
    }]);
  });
