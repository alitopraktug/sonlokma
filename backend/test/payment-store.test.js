import { assertPaymentTestDatabase } from './helpers/payment-test-db.js';
import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { reserveOrder } from '../src/modules/orders/order-service.js';
import { claimMeal } from '../src/modules/suspended-meals/suspended-meals-service.js';
import {
  bindCheckoutToken, claimPaymentReversal, processPaymentToken, reservePaymentAttempt
} from '../src/modules/payments/payment-store.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('payment reservations, duplicate callbacks, donations and reversals are atomic in PostgreSQL',
  { skip: !integration }, async t => {
    assertPaymentTestDatabase();
    const db = new PrismaClient();
    const userId = randomUUID();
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
        await db.order.deleteMany({ where: { userId } });
        await db.package.deleteMany({ where: { businessId } });
        await db.business.deleteMany({ where: { id: businessId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: userId } });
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
      originalPrice: 2000, price: 1000, quantity: 7, available: 1, suspendable: true, status: 'ACTIVE',
      pickupStart: new Date(now), pickupEnd: new Date(now + 3_600_000) } });

    const makeOrder = (remaining = 600_000) => db.order.create({ data: {
      userId, packageId, quantity: 2, type: 'DONATION', totalPrice: 2000, status: 'PENDING_PAYMENT',
      reservationExpiresAt: new Date(now + remaining), idempotencyKey: randomUUID()
    } });
    const setup = async order => {
      const attempt = await reservePaymentAttempt(db, { orderId: order.id, userId });
      const token = randomUUID();
      await bindCheckoutToken(db, attempt.id, token);
      return { attempt, token };
    };
    const countMeals = order => db.suspendedMeal.count({ where: { donationOrderId: order.id } });
    const result = (paymentId, transactionId) => ({
      status: 'SUCCEEDED', paymentId,
      itemTransactions: [{ itemId: 'basket-item', paymentTransactionId: transactionId, amountKurus: 2000 }]
    });

    const single = await reserveOrder(db, {
      userId, packageId, quantity: 1, type: 'DONATION', idempotencyKey: randomUUID()
    }, () => now);
    assert.equal(single.status, 201);
    assert.equal(single.body.totalPrice, 1000);
    assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);
    const singleCheckout = await setup(single.body);
    const singleProvider = { verify: async () => ({
      status: 'SUCCEEDED', paymentId: 'payment-single',
      itemTransactions: [{
        itemId: 'single-basket', paymentTransactionId: 'transaction-single', amountKurus: 1000
      }]
    }) };
    assert.equal(await processPaymentToken(db, singleProvider, singleCheckout.token), 'APPLIED');
    assert.equal(await processPaymentToken(db, {
      verify: async () => assert.fail('applied callback should not call the provider again')
    }, singleCheckout.token), 'APPLIED');
    assert.equal(await countMeals(single.body), 1);
    assert.equal((await db.order.findUnique({ where: { id: single.body.id } })).status, 'PAID');
    assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);

    const claimed = await claimMeal(db, {
      userId, businessId, idempotencyKey: randomUUID()
    }, () => now);
    assert.equal(claimed.status, 201);
    assert.equal(claimed.body.type, 'CLAIM');
    assert.equal(claimed.body.totalPrice, 0);
    assert.equal(claimed.body.status, 'PAID');
    await assert.rejects(reservePaymentAttempt(db, { orderId: claimed.body.id, userId }),
      { code: 'CHECKOUT_UNAVAILABLE' });
    assert.equal(await db.paymentAttempt.count({ where: { orderId: claimed.body.id } }), 0);
    assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);

    const valid = await makeOrder();
    const late = await makeOrder();
    const rollback = await makeOrder();
    const near = await makeOrder(120_000);
    await assert.rejects(reservePaymentAttempt(db, { orderId: near.id, userId }), { code: 'RESERVATION_TOO_SHORT' });
    await assert.rejects(reservePaymentAttempt(db, { orderId: valid.id, userId: randomUUID() }), { code: 'NOT_FOUND' });
    const race = await Promise.allSettled([setup(valid), setup(valid)]);
    assert.deepEqual(race.map(entry => entry.status).sort(), ['fulfilled', 'rejected']);
    const { attempt, token } = race.find(entry => entry.status === 'fulfilled').value;
    await assert.rejects(db.paymentAttempt.create({ data: { orderId: valid.id, amountKurus: 2000 } }),
      { code: 'P2002' });
    assert.notEqual((await db.paymentAttempt.findUnique({ where: { id: attempt.id } })).tokenDigest, token);

    const callbacks = await Promise.all([
      processPaymentToken(db, { verify: async expected => {
        assert.deepEqual(expected, { orderId: valid.id, attemptId: attempt.id, amountKurus: 2000, token });
        return result('payment-valid', 'transaction-valid');
      } }, token),
      processPaymentToken(db, { verify: async () => result('payment-valid', 'transaction-valid') }, token)
    ]);
    assert.deepEqual(callbacks, ['APPLIED', 'APPLIED']);
    assert.equal(await countMeals(valid), 2);
    assert.equal((await db.order.findUnique({ where: { id: valid.id } })).status, 'PAID');
    assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);

    const lateCheckout = await setup(late);
    await db.order.update({ where: { id: late.id }, data: { reservationExpiresAt: new Date(now - 1) } });
    const lateProvider = { verify: async () => result('payment-late', 'transaction-late') };
    assert.deepEqual(await Promise.all([processPaymentToken(db, lateProvider, lateCheckout.token),
      processPaymentToken(db, lateProvider, lateCheckout.token)]), ['REVERSAL_REQUIRED', 'REVERSAL_REQUIRED']);
    assert.equal((await db.order.findUnique({ where: { id: late.id } })).status, 'PENDING_PAYMENT');
    assert.equal(await countMeals(late), 0);
    assert.equal(await db.paymentReversal.count({ where: { attemptId: lateCheckout.attempt.id } }), 1);
    assert.deepEqual((await Promise.all([claimPaymentReversal(db, lateCheckout.attempt.id),
      claimPaymentReversal(db, lateCheckout.attempt.id)])).sort(), [false, true]);

    const retryOrder = await makeOrder();
    const retry = await reservePaymentAttempt(db, { orderId: retryOrder.id, userId });
    const reserveAgain = () => reservePaymentAttempt(db, { orderId: retryOrder.id, userId });
    await assert.rejects(reserveAgain(), { code: 'CHECKOUT_IN_PROGRESS' });
    const retryToken = randomUUID();
    await bindCheckoutToken(db, retry.id, retryToken);
    for (const code of ['IYZICO_UNAVAILABLE', 'IYZICO_UNVERIFIED']) {
      await assert.rejects(processPaymentToken(db, { verify: async () => {
        throw Object.assign(new Error(code), { code });
      } }, retryToken), { code });
      await assert.rejects(reserveAgain(), { code: 'CHECKOUT_IN_PROGRESS' });
    }
    assert.equal(await processPaymentToken(db, { verify: async () => ({ status: 'PENDING' }) }, retryToken), 'PENDING');
    await assert.rejects(reserveAgain(), { code: 'CHECKOUT_IN_PROGRESS' });
    const declined = { verify: async () => ({ status: 'FAILED' }) };
    const decline = () => processPaymentToken(db, declined, retryToken);
    assert.deepEqual(await Promise.all([decline(), decline()]), ['FAILED', 'FAILED']);
    const retries = await Promise.allSettled([reserveAgain(), reserveAgain()]);
    assert.deepEqual(retries.map(entry => entry.status).sort(), ['fulfilled', 'rejected']);
    assert.equal(await decline(), 'FAILED');
    await assert.rejects(reserveAgain(), { code: 'CHECKOUT_IN_PROGRESS' });
    assert.equal(await countMeals(retryOrder), 0);
    assert.equal(await db.paymentItem.count({ where: { attemptId: retry.id } }), 0);
    assert.equal(await db.paymentReversal.count({ where: { attemptId: retry.id } }), 0);
    assert.equal((await db.paymentAttempt.findUniqueOrThrow({ where: { id: retry.id } })).paymentId, null);

    const failed = await setup(rollback);
    await assert.rejects(processPaymentToken(db, {
      verify: async () => result('payment-rollback', 'transaction-valid')
    }, failed.token), { code: 'P2002' });
    assert.equal((await db.order.findUnique({ where: { id: rollback.id } })).status, 'PENDING_PAYMENT');
    assert.equal((await db.paymentAttempt.findUnique({ where: { id: failed.attempt.id } })).state, 'OPEN');
    assert.equal(await countMeals(rollback), 0);
    assert.equal(await db.paymentItem.count({ where: { attemptId: failed.attempt.id } }), 0);
    assert.equal(await db.paymentReversal.count({ where: { attemptId: failed.attempt.id } }), 0);
    assert.equal((await db.paymentAttempt.findUniqueOrThrow({ where: { id: failed.attempt.id } })).paymentId, null);
  });
