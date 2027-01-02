import express from 'express';
import { once } from 'node:events';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createCheckoutRouter } from '../src/modules/payments/checkout-routes.js';

async function checkout(t, changes, failure, options = {}) {
  const userId = randomUUID();
  const now = new Date();
  const end = new Date(now.getTime() + 600000);
  const order = { id: randomUUID(), userId, packageId: randomUUID(), quantity: 1,
    totalPrice: 1250, status: 'PENDING_PAYMENT', paymentMethod: 'CARD',
    type: 'PURCHASE', reservationExpiresAt: end, ...changes };
  if (options.remaining !== undefined) order.reservationExpiresAt = new Date(+now + options.remaining);
  const rows = [{ id: order.packageId, title: 'Test', pickupEnd: end }, order, { now }];
  rows.push(...rows);
  let attempt = options.active;
  const db = {
    $transaction: fn => fn(db),
    $queryRaw: async () => [rows.shift()],
    order: { findFirst: async ({ where }) =>
      where.id === order.id && where.userId === order.userId ? order : null },
    user: { findFirst: async () => ({ id: userId }) },
    paymentAttempt: { findFirst: async () => attempt,
      create: async ({ data }) => (attempt = { id: randomUUID(), ...data }),
      updateMany: async ({ data }) => {
        Object.assign(attempt, data);
        return { count: 1 };
      } }
  };
  const calls = [];
  const provider = { initialize: async input => {
    calls.push(input);
    if (failure) throw failure;
    return { token: randomUUID(), paymentPageUrl: 'https://example.invalid' };
  } };
  const app = express();
  app.use(express.json());
  app.use(createCheckoutRouter(db, (req, res, next) => {
    req.user = { id: userId };
    next();
  }, async () => options.missing ? null : ({ buyer: { id: userId }, billingAddress: { address: 'Test' },
    shippingAddress: { address: 'Test' } }), provider));
  const server = app.listen(0, '127.0.0.1');
  t.after(() => server.close());
  await once(server, 'listening');
  const response = await fetch('http://127.0.0.1:' + server.address().port + '/' + order.id + '/checkout', {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ amountKurus: 1, paymentMethod: 'BANK_TRANSFER' })
  });
  assert.equal(response.headers.get('cache-control'), 'no-store');
  return { status: response.status, body: await response.json(), calls };
}

for (const [name, changes, expected] of [
  ['foreign', { userId: randomUUID() }, 404],
  ['cancelled', { status: 'CANCELLED' }, 409],
  ['paid', { status: 'PAID' }, 409],
  ['expired', { reservationExpiresAt: new Date(0) }, 409],
  ['unsupported method', { paymentMethod: 'OTHER' }, 409]
]) {
  test('checkout rejects ' + name + ' reservation before handoff', async t => {
    const { status, calls } = await checkout(t, changes);
    assert.equal(status, expected);
    assert.equal(calls.length, 0);
  });
}

for (const code of ['ETIMEDOUT', 'ECONNREFUSED']) {
  test('checkout returns safe 503 for ' + code, async t => {
    const error = Object.assign(new Error('private provider details'), { code });
    const { status, body, calls } = await checkout(t, {}, error);
    assert.equal(calls.length, 1);
    assert.equal(status, 503);
    assert.deepEqual(body, { code: 'IYZICO_UNAVAILABLE', message: 'Ödeme hizmetine ulaşılamıyor.' });
  });
}

test('checkout ignores client amount and method', async t => {
  const { calls, status } = await checkout(t, {});
  assert.equal(status, 200);
  assert.equal(calls[0].amountKurus, 1250);
  assert.equal(calls[0].paymentMethod, 'CARD');
});

for (const [code, status, changes, options] of [
  ['BUYER_INFO_REQUIRED', 400, {}, { missing: true }],
  ['NOT_FOUND', 404, { userId: randomUUID() }, { missing: true }],
  ['RESERVATION_EXPIRED', 409, {}, { remaining: 0 }],
  ['RESERVATION_TOO_SHORT', 409, {}, { remaining: 120000 }],
  ['CHECKOUT_IN_PROGRESS', 409, {}, { active: { state: 'INITIALIZING' } }],
  ['CHECKOUT_UNAVAILABLE', 409, { status: 'CANCELLED' }, {}]
]) {
  test('HTTP contract: ' + code, async t => {
    const result = await checkout(t, changes, undefined, options);
    assert.equal(result.status, status);
    assert.equal(result.body.code, code);
    assert.ok(result.body.message);
    assert.equal(result.calls.length, 0);
    if (status === 400) assert.deepEqual(result.body.missing, ['buyer', 'billingAddress', 'shippingAddress']);
  });
}
