import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { startCheckout } from '../src/modules/payments/checkout-service.js';
import { processPaymentToken, reservePaymentAttempt } from '../src/modules/payments/payment-store.js';

const input = { userId: randomUUID(), orderId: randomUUID(), amountKurus: 1 };
const profile = {
  buyer: { id: input.userId }, billingAddress: { address: 'Test' },
  shippingAddress: { address: 'Test' }, amountKurus: 2
};
function fixture(remaining = 300000) {
  const now = new Date();
  const end = new Date(+now + remaining);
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

test('local failures leave no attempt and a corrected retry starts once', async () => {
  const { db, order } = fixture();
  let calls = 0;
  const provider = { initialize: async () => {
    calls++;
    return { token: randomUUID(), paymentPageUrl: 'https://sandbox-cpp.iyzipay.com/test' };
  } };
  const broken = {};
  broken.self = broken;
  await assert.rejects(startCheckout(db, input, { ...profile, buyer: broken }, provider),
    { code: 'IYZICO_INPUT' });
  order.package.title = ' ';
  await assert.rejects(startCheckout(db, input, profile, provider), { code: 'CHECKOUT_UNAVAILABLE' });
  assert.equal(await db.paymentAttempt.findFirst(), undefined);
  assert.equal(calls, 0);
  order.package.title = 'Test';
  await startCheckout(db, input, profile, provider);
  await assert.rejects(startCheckout(db, input, profile, provider), { code: 'CHECKOUT_IN_PROGRESS' });
  assert.equal(calls, 1);
});

test('a concurrent request cannot start while the provider is pending or after timeout', async () => {
  const { db } = fixture();
  const started = Promise.withResolvers();
  const pending = Promise.withResolvers();
  let calls = 0;
  const provider = { initialize: () => {
    calls++;
    started.resolve();
    return pending.promise;
  } };
  const submit = () => startCheckout(db, input, profile, provider);
  const first = submit();
  await started.promise;
  await assert.rejects(submit(), { code: 'CHECKOUT_IN_PROGRESS' });
  pending.reject(new Error('timeout'));
  await assert.rejects(first, { code: 'IYZICO_UNAVAILABLE' });
  await assert.rejects(submit(), { code: 'CHECKOUT_IN_PROGRESS' });
  assert.equal((await db.paymentAttempt.findFirst()).state, 'INITIALIZING');
  assert.equal(calls, 1);
});

test('failed token persistence must not authorize a second provider request', async () => {
  const { db } = fixture();
  db.paymentAttempt.updateMany = async () => { throw new Error('private database detail'); };
  let calls = 0;
  const provider = { initialize: async () => {
    calls++;
    return { token: randomUUID(), paymentPageUrl: 'https://sandbox-cpp.iyzipay.com/test' };
  } };
  await assert.rejects(startCheckout(db, input, profile, provider), { message: 'IYZICO_UNAVAILABLE' });
  await assert.rejects(startCheckout(db, input, profile, provider), { code: 'CHECKOUT_IN_PROGRESS' });
  assert.equal(calls, 1);
});

test('invalid buyer or address snapshots cannot consume a reservation or contact the provider', async () => {
  const { db } = fixture();
  let calls = 0;
  const provider = { initialize: () => { calls++; } };
  for (const key of ['buyer', 'billingAddress', 'shippingAddress']) {
    for (const value of [undefined, null, {}, [], 'text', { address: '   ' }, { toJSON: () => [] }]) {
      await assert.rejects(startCheckout(db, input, { ...profile, [key]: value }, provider),
        { code: 'IYZICO_INPUT' });
    }
  }
  assert.equal(calls, 0);
  assert.equal(await db.paymentAttempt.findFirst(), undefined);
});

test('bank checkout requires demo, opt-in and the reserved method', async t => {
  const saved = process.env;
  t.after(() => { process.env = saved; });
  process.env = { ...saved, APP_ENV: 'production', DEMO_BANK_TRANSFER_ENABLED: 'true' };
  const { db, order } = fixture();
  order.paymentMethod = 'BANK_TRANSFER';
  const token = randomUUID();
  const provider = { initialize: async () => ({ token, paymentPageUrl: 'https://sandbox-cpp.iyzipay.com/?token=' + token }) };
  const start = paymentMethod => startCheckout(db, { ...input, paymentMethod }, profile, provider);
  const error = { code: 'CHECKOUT_UNAVAILABLE' };
  await assert.rejects(start('BANK_TRANSFER'), error);
  process.env.APP_ENV = 'demo';
  await assert.rejects(start(), error);
  process.env.DEMO_BANK_TRANSFER_ENABLED = 'false';
  await assert.rejects(start('BANK_TRANSFER'), error);
  process.env.DEMO_BANK_TRANSFER_ENABLED = 'true';
  await start('BANK_TRANSFER');
});

test('profile email alone cannot authorize a demo checkout', async t => {
  const saved = process.env;
  t.after(() => { process.env = saved; });
  process.env = { ...saved, APP_ENV: 'demo' };
  const { db } = fixture();
  const account = { id: input.userId, deletedAt: null, email: 'profile@example.invalid',
    loginEmail: null, phone: null, phoneVerified: false };
  let checked = false;
  db.user.findFirst = async ({ where }) => {
    assert.equal(where.id, account.id);
    assert.equal(where.deletedAt, null);
    assert.deepEqual(where.OR, [
      { phoneVerified: true, phone: { not: null } },
      { loginEmail: { not: '' } }
    ]);
    checked = true;
    return null;
  };
  await assert.rejects(startCheckout(db, input, profile, {
    initialize: () => assert.fail('unverified profile reached provider')
  }), { code: 'CHECKOUT_UNAVAILABLE' });
  assert.ok(checked);
});

test('only enabled demo transfers can start in the final two minutes', async t => {
  const saved = process.env;
  t.after(() => { process.env = saved; });
  process.env = { ...saved, APP_ENV: 'demo', DEMO_BANK_TRANSFER_ENABLED: 'true' };
  for (const seconds of [121, 120, 119, 1, 0, -1]) {
    for (const method of ['BANK_TRANSFER', 'CARD']) {
      const { db, order } = fixture(seconds * 1000);
      order.paymentMethod = method;
      const promise = reservePaymentAttempt(db, { ...input, paymentMethod: method });
      if (seconds > (method === 'CARD' ? 120 : 0)) await promise;
      else await assert.rejects(promise, { code: 'CHECKOUT_UNAVAILABLE' });
    }
  }
});
