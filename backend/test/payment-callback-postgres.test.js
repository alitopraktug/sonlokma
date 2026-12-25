import { assertPaymentTestDatabase } from './helpers/payment-test-db.js';
import { claimMeal } from '../src/modules/suspended-meals/suspended-meals-service.js';
import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import express from 'express';
import { createPaymentCallbackRouter } from '../src/modules/payments/payment-callback-routes.js';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { reserveOrder } from '../src/modules/orders/order-service.js';
import {
  bindCheckoutToken, reservePaymentAttempt
} from '../src/modules/payments/payment-store.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('HTTP donation callback creates one available meal per unit exactly once',
  { skip: !integration }, async t => {
    assertPaymentTestDatabase();
    const db = new PrismaClient();
    const userId = randomUUID();
    const recipient = randomUUID();
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const packageId = randomUUID();
    const phone = '+905' + randomInt(100_000_000, 999_999_999);
    const now = Date.now();
    t.after(async () => {
      try {
        await db.paymentReversal.deleteMany({ where: { attempt: { order: { userId } } } });
        await db.paymentItem.deleteMany({ where: { attempt: { order: { userId } } } });
        await db.paymentAttempt.deleteMany({ where: { order: { userId } } });
        await db.suspendedMeal.deleteMany({ where: { businessId } });
        await db.order.deleteMany({ where: { userId: { in: [userId, recipient] } } });
        await db.package.deleteMany({ where: { businessId } });
        await db.business.deleteMany({ where: { id: businessId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: { in: [userId, recipient] } } });
      } finally {
        await db.$disconnect();
      }
    });

    await db.user.create({ data: { id: userId, phone, phoneVerified: true } });
    await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test',
      city: randomUUID(), lat: 37, lng: 35 } });
    await db.business.create({ data: { id: businessId, ownerId: userId, neighborhoodId, name: 'Test',
      category: 'MARKET', status: 'APPROVED', address: 'Test', lat: 37, lng: 35 } });
    await db.package.create({ data: { id: packageId, businessId, title: 'Test', category: 'MARKET',
      originalPrice: 2000, price: 1000, quantity: 7, available: 7, suspendable: true, status: 'ACTIVE',
      pickupStart: new Date(now), pickupEnd: new Date(now + 3_600_000) } });

    const quantity = 3;
    const reservation = await reserveOrder(db, {
      userId, packageId, quantity, type: 'DONATION', idempotencyKey: randomUUID()
    }, () => now);
    assert.equal(reservation.status, 201);
    const orderId = reservation.body.id;
    const attempt = await reservePaymentAttempt(db, { orderId, userId });
    const token = randomUUID();
    await bindCheckoutToken(db, attempt.id, token);
    let calls = 0;
    const provider = {
      async verify(input) {
        calls++;
        assert.deepEqual(input, { orderId, attemptId: attempt.id, amountKurus: 3000, token });
        return { status: 'SUCCEEDED', paymentId: randomUUID(),
          itemTransactions: [{ itemId: orderId, paymentTransactionId: randomUUID(), amountKurus: 3000 }] };
      }
    };
    const app = express();
    app.use('/api/v1/payments', createPaymentCallbackRouter(db, () => provider));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
    });
    const url = 'http://127.0.0.1:' + server.address().port + '/api/v1/payments/callback';
    const meals = () => db.suspendedMeal.findMany({
      where: { donationOrderId: orderId }, orderBy: { id: 'asc' }
    });
    assert.deepEqual(await meals(), []);
    let first;
    for (let delivery = 1; delivery <= 2; delivery++) {
      const response = await fetch(url, {
        method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
        body: 'token=' + token
      });
      assert.equal(response.status, 200);
      assert.equal(calls, 1);
      const rows = await meals();
      assert.equal(rows.length, quantity);
      assert.ok(rows.every(row => row.businessId === businessId && row.status === 'AVAILABLE'));
      if (delivery === 1) first = rows;
      else assert.deepEqual(rows, first);
      assert.equal((await db.order.findUniqueOrThrow({ where: { id: orderId } })).status, 'PAID');
      assert.equal((await db.paymentAttempt.findUniqueOrThrow({ where: { id: attempt.id } })).state, 'APPLIED');
      assert.equal(await db.paymentItem.count({ where: { attemptId: attempt.id } }), 1);
    }
    const device = await db.pushDevice.create({ data: { userId, token: randomUUID() } });
    const otherPhone = '+905' + randomInt(100_000_000, 999_999_999);
    await db.user.create({ data: { id: recipient, phone: otherPhone, phoneVerified: true } });
    const input = { userId: recipient, businessId, idempotencyKey: randomUUID() };
    const claim = await claimMeal(db, input, () => now);
    assert.equal(claim.status, 201);
    assert.equal((await claimMeal(db, input, () => now)).body.id, claim.body.id);
    const remaining = await meals();
    assert.equal(remaining.filter(row => row.status === 'AVAILABLE').length, quantity - 1);
    assert.equal(remaining.filter(row => row.claimOrderId === claim.body.id).length, 1);
    assert.deepEqual(await db.claimNotification.findMany({
      where: { claimOrderId: claim.body.id },
      select: { recipientId: true, deviceId: true, attempts: true }
    }), [{ recipientId: userId, deviceId: device.id, attempts: 0 }]);
  });
