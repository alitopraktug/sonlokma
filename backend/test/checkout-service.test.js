import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { startCheckout } from '../src/modules/payments/checkout-service.js';
import { processPaymentToken } from '../src/modules/payments/payment-store.js';

const input = { userId: randomUUID(), orderId: randomUUID(), amountKurus: 1 };
const profile = { buyer: {}, billingAddress: {}, shippingAddress: {}, amountKurus: 2 };
function fixture() {
  const now = new Date();
  const end = new Date(+now + 300000);
  const pack = { id: randomUUID(), title: 'Test', pickupEnd: end };
  const order = { id: input.orderId, userId: input.userId, packageId: pack.id, package: pack,
    type: 'PURCHASE', status: 'PENDING_PAYMENT', totalPrice: 1875, quantity: 1, reservationExpiresAt: end };
  let attempt;
  const db = {
    $transaction: fn => fn(db),
    $queryRaw: async sql => [sql[0].includes('"Package"') ? pack : sql[0].includes('"Order"') ? order : { now }],
    order: { findFirst: async () => order, findUniqueOrThrow: async () => order },
    user: { findFirst: async () => ({ id: input.userId }) },
    paymentAttempt: {
      findFirst: async () => attempt,
      create: async ({ data }) => (attempt = { ...data, id: randomUUID(), state: 'INITIALIZING' }),
      updateMany: async ({ where, data }) => {
        assert.equal(where.state, attempt.state);
        Object.assign(attempt, data);
        return { count: 1 };
      },
      findUnique: async ({ where }) => where.tokenDigest === attempt.tokenDigest ? attempt : null,
      findUniqueOrThrow: async () => attempt
    }
  };
  return { db, order };
}

test('checkout binds the server total to a retrievable token without returning it separately', async () => {
  const { db } = fixture();
  const token = randomUUID();
  const paymentPageUrl = 'https://sandbox-cpp.iyzipay.com/test';
  let initialized;
  const provider = {
    initialize: async data => {
      initialized = data;
      return { token, paymentPageUrl };
    },
    verify: async data => {
      assert.deepEqual(data, { token, orderId: input.orderId, amountKurus: 1875, attemptId: initialized.attemptId });
      return { status: 'FAILED' };
    }
  };
  assert.deepEqual(await startCheckout(db, input, profile, provider), { paymentPageUrl });
  assert.equal(initialized.amountKurus, 1875);
  assert.equal(initialized.title, 'Test');
  assert.equal(await processPaymentToken(db, provider, token), 'FAILED');
});

test('ownership, expiry and incomplete profiles stop initialization', async () => {
  const { db, order } = fixture();
  const provider = { initialize: () => assert.fail() };
  await assert.rejects(startCheckout(db, input, {}, provider), { code: 'IYZICO_INPUT' });
  await assert.rejects(startCheckout(db, { ...input, userId: randomUUID() }, profile, provider),
    { code: 'NOT_FOUND' });
  order.reservationExpiresAt = new Date(0);
  await assert.rejects(startCheckout(db, input, profile, provider), { code: 'CHECKOUT_UNAVAILABLE' });
});

test('ambiguous initialization failures stay locked and discard sensitive details', async () => {
  const { db } = fixture();
  const provider = { initialize: async () => { throw new Error('private payload'); } };
  await assert.rejects(startCheckout(db, input, profile, provider), { message: 'IYZICO_UNAVAILABLE' });
  await assert.rejects(startCheckout(db, input, profile, provider), { code: 'CHECKOUT_IN_PROGRESS' });
});
