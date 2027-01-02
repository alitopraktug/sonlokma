import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { createPaymentCallbackRouter } from '../src/modules/payments/payment-callback-routes.js';

test('payment callback validates input and acknowledges only terminal outcomes', async t => {
  const tokenDigest = createHash('sha256').update('token-1').digest('hex');
  let state = 'OPEN';
  let reply = { status: 'PENDING' };
  let providerCalls = 0;
  const db = { paymentAttempt: {
    async findUnique({ where }) {
      return where.tokenDigest === tokenDigest
        ? { id: 'attempt', orderId: 'order', amountKurus: 1245, order: { packageId: 'package' }, state }
        : null;
    }
  } };
  const provider = { async verify(input) {
    providerCalls++;
    assert.deepEqual(input, { attemptId: 'attempt', orderId: 'order', amountKurus: 1245, token: 'token-1' });
    if (reply instanceof Error) throw reply;
    return reply;
  } };
  const app = express();
  app.use('/api/v1/payments', createPaymentCallbackRouter(db, () => provider));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
  });
  const post = body => fetch('http://127.0.0.1:' + server.address().port + '/api/v1/payments/callback', {
    method: 'POST', headers: { 'Content-Type': 'application/x-www-form-urlencoded' }, body
  });

  assert.equal((await post('status=PAID')).status, 400);
  assert.equal((await post('token=token-1&token=other')).status, 400);
  assert.equal((await post('token=unknown')).status, 400);
  assert.equal(providerCalls, 0);
  assert.equal((await post('token=token-1&status=PAID')).status, 503);
  reply = Object.assign(new Error('bad signature'), { code: 'IYZICO_UNVERIFIED' });
  assert.equal((await post('token=token-1')).status, 400);
  reply = Object.assign(new Error('provider down'), { code: 'IYZICO_UNAVAILABLE' });
  assert.equal((await post('token=token-1')).status, 503);
  state = 'APPLIED';
  for (let count = 0; count < 2; count++) {
    const response = await post('token=token-1');
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
  }
  assert.equal(providerCalls, 3);
});
