import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { createHmac } from 'node:crypto';
import { test } from 'node:test';
import { URL } from 'node:url';
import { createIyzicoCheckout } from '../src/modules/payments/iyzico-checkout.js';

const env = { IYZICO_API_KEY: 'test-key', IYZICO_SECRET_KEY: 'test-secret',
  IYZICO_CALLBACK_URL: 'https://merchant.example/api/v1/payments/callback' };
const sign = value => createHmac('sha256', env.IYZICO_SECRET_KEY).update(value).digest('hex');
const expected = { orderId: 'order-1', attemptId: 'attempt-1', amountKurus: 1050, token: 'token-1' };
const paymentPageUrl = 'https://sandbox-cpp.iyzipay.com/payment/token-1';
const reply = body => ({ ok: true, json: async () => body });
const record = {
  status: 'success', paymentStatus: 'SUCCESS', paymentId: '123', currency: 'TRY',
  itemTransactions: [{ itemId: 'first', paymentTransactionId: 'tx-1', paidPrice: '10.00' },
    { itemId: 'second', paymentTransactionId: 'tx-2', paidPrice: '0.50' }],
  basketId: 'order-1', conversationId: 'attempt-1', paidPrice: '10.50', price: 10.5, token: 'token-1'
};
function signed(fields = {}) {
  const data = { ...record, ...fields };
  const money = value => String(value).replace(/(\.\d*?)0+$/, '$1').replace(/\.$/, '');
  return { ...data, signature: sign([data.paymentStatus, data.paymentId, data.currency,
    data.basketId, data.conversationId, money(data.paidPrice), money(data.price), data.token].join(':')) };
}

test('initializes sandbox with signed request and exact order total', async () => {
  const checkout = createIyzicoCheckout(env, async (url, opts) => {
    const target = new URL(url);
    assert.equal(target.origin, 'https://sandbox-api.iyzipay.com');
    assert.equal(target.pathname, '/payment/iyzipos/checkoutform/initialize/auth/ecom');
    const random = opts.headers['x-iyzi-rnd'];
    const signature = sign(random + target.pathname + opts.body);
    const auth = Buffer.from(opts.headers.Authorization.split(' ')[1], 'base64').toString();
    assert.equal(auth, `apiKey:test-key&randomKey:${random}&signature:${signature}`);
    const body = JSON.parse(opts.body);
    assert.deepEqual([body.price, body.paidPrice, body.basketItems[0].price], ['10.50', '10.50', '10.50']);
    assert.deepEqual([body.basketId, body.conversationId, body.callbackUrl], ['order-1', 'attempt-1', env.IYZICO_CALLBACK_URL]);
    return reply({ status: 'success', conversationId: 'attempt-1', token: 'token-1',
      paymentPageUrl, signature: sign('attempt-1:token-1') });
  });
  assert.deepEqual(await checkout.initialize({ ...expected, buyer: {}, billingAddress: {}, shippingAddress: {}, title: 'Paket' }),
    { token: 'token-1', paymentPageUrl });
});

test('verifies server-side result using the callback token', async () => {
  const checkout = createIyzicoCheckout(env, async (url, opts) => {
    assert.match(url, /\/checkoutform\/auth\/ecom\/detail$/);
    assert.deepEqual(JSON.parse(opts.body), { locale: 'tr', conversationId: 'attempt-1', token: 'token-1' });
    return reply({ ...signed(), cardType: 'CREDIT_CARD' });
  });
  assert.deepEqual(await checkout.verify(expected), {
    status: 'SUCCEEDED', paymentId: '123', itemTransactions: [
      { itemId: 'first', paymentTransactionId: 'tx-1', amountKurus: 1000 },
      { itemId: 'second', paymentTransactionId: 'tx-2', amountKurus: 50 }
    ]
  });
});

test('rejects invalid signatures and signed mismatches in amount, currency, order, token or attempt', async () => {
  for (const response of [{ ...record, signature: '0'.repeat(64) }, signed({ paidPrice: '10.51' }),
    signed({ price: '10.501' }), signed({ currency: 'EUR' }), signed({ basketId: 'other' }),
    signed({ token: 'other' }), signed({ conversationId: 'other' })]) {
    const checkout = createIyzicoCheckout(env, async () => reply(response));
    await assert.rejects(checkout.verify(expected), { code: 'IYZICO_UNVERIFIED' });
  }
});

test('returns failed and unresolved results without marking success', async () => {
  for (const [paymentStatus, status] of [['FAILURE', 'FAILED'], ['INIT_THREEDS', 'PENDING']]) {
    const checkout = createIyzicoCheckout(env, async () => reply(signed({ paymentStatus })));
    assert.deepEqual(await checkout.verify(expected), { status });
  }
  const checkout = createIyzicoCheckout(env, async () => reply({ status: 'failure' }));
  await assert.rejects(checkout.verify(expected), { code: 'IYZICO_UNVERIFIED' });
});

test('rejects invalid inputs and missing settings without contacting provider', async () => {
  assert.throws(() => createIyzicoCheckout({}), { code: 'IYZICO_CONFIG' });
  const checkout = createIyzicoCheckout(env, async () => assert.fail('unexpected provider call'));
  for (const amountKurus of [0, -1, 1.5, 2_147_483_648]) {
    await assert.rejects(checkout.initialize({ ...expected, amountKurus }), { code: 'IYZICO_INPUT' });
  }
  await assert.rejects(checkout.verify({ ...expected, token: ['token-1', 'token-1'] }), { code: 'IYZICO_INPUT' });
});

test('sanitizes provider network errors', async () => {
  const checkout = createIyzicoCheckout(env, async () => { throw new Error('sensitive body'); });
  await assert.rejects(checkout.verify(expected), error =>
    error.code === 'IYZICO_UNAVAILABLE' && !error.message.includes('sensitive body') && !error.cause);
});

test('rejects captured results with missing, duplicate or inconsistent refund references', async () => {
  const first = record.itemTransactions[0];
  for (const itemTransactions of [[], null, [first], [first, { ...first, paidPrice: '0.50' }],
    [{ ...first, paidPrice: '10.501' }]]) {
    const checkout = createIyzicoCheckout(env, async () => reply(signed({ itemTransactions })));
    await assert.rejects(checkout.verify(expected), { code: 'IYZICO_UNVERIFIED' });
  }
});

test('rejects checkout initialization responses with an invalid token binding or unsafe URL', async () => {
  const valid = { status: 'success', conversationId: expected.attemptId, token: expected.token,
    paymentPageUrl, signature: sign(expected.attemptId + ':' + expected.token) };
  for (const invalid of [
    { ...valid, token: 'other-token' },
    { ...valid, paymentPageUrl: 'http://example.test/checkout' },
    { ...valid, signature: '0'.repeat(64) }
  ]) {
    const checkout = createIyzicoCheckout(env, async () => reply(invalid));
    await assert.rejects(checkout.initialize({ ...expected, buyer: {}, billingAddress: {},
      shippingAddress: {}, title: 'Paket' }), { code: 'IYZICO_UNVERIFIED' });
  }
});
