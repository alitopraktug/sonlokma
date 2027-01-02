import { deliverNextPickupNotification } from '../src/modules/notifications/pickup-notification-worker.js';
import express from 'express';
import { once } from 'node:events';
import { createCheckoutRouter } from '../src/modules/payments/checkout-routes.js';
import { assertPaymentTestDatabase } from './helpers/payment-test-db.js';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID, randomBytes, createHmac } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { reserveOrder } from '../src/modules/orders/order-service.js';
import { startCheckout } from '../src/modules/payments/checkout-service.js';
import { issueQrTicket } from '../src/modules/qr/qr-service.js';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

async function cleanup(db, emails, keys, areaId) {
  await db.$transaction(async tx => {
    const users = await tx.user.findMany({
      where: { loginEmail: { in: emails } }, select: { id: true }
    });
    const ids = { in: users.map(user => user.id) };
    const orders = await tx.order.findMany({ where: { userId: ids }, select: { id: true } });
    const orderId = { in: orders.map(order => order.id) };
    const attempts = await tx.paymentAttempt.findMany({ where: { orderId }, select: { id: true } });
    const attemptId = { in: attempts.map(attempt => attempt.id) };
    await tx.pickupNotification.deleteMany({ where: { orderId } });
    await tx.qrTicket.deleteMany({ where: { orderId } });
    await tx.qrVerificationLimit.deleteMany({ where: { userId: ids } });
    await tx.paymentReversal.deleteMany({ where: { attemptId } });
    await tx.paymentItem.deleteMany({ where: { attemptId } });
    await tx.paymentAttempt.deleteMany({ where: { orderId } });
    await tx.order.deleteMany({ where: { id: orderId } });
    await tx.package.deleteMany({ where: { business: { ownerId: ids } } });
    await tx.business.deleteMany({ where: { ownerId: ids } });
    if (areaId) await tx.neighborhood.deleteMany({ where: { id: areaId } });
    await tx.pushDevice.deleteMany({ where: { userId: ids } });
    await tx.refreshSession.deleteMany({ where: { userId: ids } });
    await tx.user.deleteMany({ where: { id: ids } });
    await tx.otpChallenge.deleteMany({ where: { phoneKey: { in: keys } } });
  });
}

test('demo OTP to bank payment and pickup with one local device', { skip: !integration }, async t => {
  assertPaymentTestDatabase();
  const { createPaymentCallbackRouter } = await import('../src/modules/payments/payment-callback-routes.js');
  const emails = [];
  const keys = [];
  let areaId;
  const db = new PrismaClient();
  const saved = new Map(['APP_ENV', 'DEMO_BANK_TRANSFER_ENABLED'].map(key => [key, process.env[key]]));
  t.after(async () => {
    for (const [key, value] of saved) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
    try {
      await cleanup(db, emails, keys, areaId);
    } finally {
      await db.$disconnect();
    }
  });
  process.env.APP_ENV = 'demo';
  process.env.DEMO_BANK_TRANSFER_ENABLED = 'true';
  const secret = randomBytes(32).toString('hex');
  let code, customerToken, ownerToken;
  const jwtSecret = randomBytes(32).toString('hex');
  const service = createOtpService({ db, otpSecret: secret, jwtSecret,
    sendEmail: async (_, value) => { code = value; } });
  async function login(role) {
    const email = randomUUID() + '@example.invalid';
    emails.push(email);
    keys.push(createHmac('sha256', secret).update('email:' + email).digest('hex'));
    assert.equal((await service.send({ email })).status, 204);
    const result = await service.verify({ email, code, name: 'Demo', role, kvkkAccepted: true });
    assert.equal(result.status, 200);
    assert.equal(result.body.user.loginEmail, email);
    if (role === 'CUSTOMER') customerToken = result.body.accessToken;
    if (role === 'BUSINESS') ownerToken = result.body.accessToken;
    return result.body.user.id;
  }
  const userId = await login('CUSTOMER');
  const ownerId = await login('BUSINESS');
  await db.pushDevice.create({ data: { userId, token: randomUUID() } });
  const now = Date.now();
  const area = await db.neighborhood.create({ data: { name: 'Test', district: 'Test', city: randomUUID(), lat: 37, lng: 35 } });
  areaId = area.id;
  const business = await db.business.create({ data: { neighborhoodId: area.id, ownerId, name: 'Test',
    category: 'MARKET', address: 'Test', lat: 37, lng: 35, status: 'APPROVED' } });
  await db.package.create({ data: { businessId: business.id, title: 'Test', category: 'MARKET',
    originalPrice: 2000, price: 1000, quantity: 2, available: 2, pickupStart: new Date(now - 60000),
    pickupEnd: new Date(now + 7200000), status: 'ACTIVE', suspendable: true } });
  const pack = await db.package.findFirstOrThrow({ where: { businessId: business.id, status: 'ACTIVE' } });
  for (const key of ['token', 'shortCode']) {
    const paymentMethod = 'BANK_TRANSFER';
    const { body: order } = await reserveOrder(db, { userId, packageId: pack.id, quantity: 1,
      idempotencyKey: randomUUID(), paymentMethod }, Date.now, { allowBankTransfer: true });
    assert.equal(order.status, 'PENDING_PAYMENT');
    const orderId = order.id;
    const issue = () => issueQrTicket(db, { orderId, userId }, { secret });
    assert.notEqual((await issue()).status, 200);
    const token = randomUUID();
    const paymentId = randomUUID();
    const started = Promise.withResolvers();
    const release = Promise.withResolvers();
    let initializations = 0;
    const provider = {
      initialize: async input => {
        assert.equal(input.paymentMethod, paymentMethod);
        initializations++;
        started.resolve();
        await release.promise;
        return { token, paymentPageUrl: 'https://sandbox-cpp.iyzipay.com/?token=' + token,
          reusableUntil: Date.now() + 60000 };
      },
      verify: async input => {
        assert.equal(input.amountKurus, 1000);
        assert.equal(input.orderId, orderId);
        return { status: 'SUCCEEDED', paymentId, itemTransactions: [
          { itemId: orderId, paymentTransactionId: randomUUID(), amountKurus: 1000 }
        ] };
      }
    };
    const profile = { buyer: { id: userId }, billingAddress: { address: 'Test' }, shippingAddress: { address: 'Test' } };
    await assert.rejects(startCheckout(db, { orderId, userId }, profile, provider), { code: 'CHECKOUT_UNAVAILABLE' });
    const app = express();
    const auth = createAccessTokenMiddleware(db, () => jwtSecret);
    app.use('/orders', createCheckoutRouter(db, auth, async () => profile, provider));
    app.use('/payments', createPaymentCallbackRouter(db, () => provider));
    const server = app.listen(0, '127.0.0.1');
    t.after(() => server.close());
    await once(server, 'listening');
    const base = 'http://127.0.0.1:' + server.address().port;
    const checkout = bearer => fetch(base + '/orders/' + orderId + '/checkout', {
      method: 'POST', headers: { authorization: 'Bearer ' + bearer }
    });
    const first = checkout(customerToken);
    try {
      await Promise.race([started.promise, first.then(() => assert.fail('missed handoff'))]);
      const busy = await checkout(customerToken);
      assert.equal(busy.status, 409);
      assert.equal((await busy.json()).code, 'CHECKOUT_IN_PROGRESS');
    } finally {
      release.resolve();
    }
    const response = await first;
    assert.equal(response.status, 200);
    assert.equal((await checkout(ownerToken)).status, 404);
    const reopened = await checkout(customerToken);
    assert.equal(reopened.status, 200);
    assert.ok((await reopened.json()).paymentPageUrl === (await response.json()).paymentPageUrl);
    assert.equal(initializations, 1);
    assert.equal(await db.paymentAttempt.count({ where: { orderId } }), 1);
    assert.equal((await db.order.findUniqueOrThrow({ where: { id: orderId } })).status, 'PENDING_PAYMENT');
    const pay = async () => (await fetch(base + '/payments/callback', {
      method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' }, body: 'token=' + token
    })).status;
    assert.deepEqual(await Promise.all([pay(), pay()]), [200, 200]);
    assert.equal((await db.order.findUniqueOrThrow({ where: { id: orderId } })).status, 'PAID');
    const paid = await checkout(customerToken);
    assert.equal(paid.status, 409);
    assert.equal((await paid.json()).code, 'CHECKOUT_UNAVAILABLE');
    const ticket = await issue();
    assert.equal(ticket.status, 200);
    const verify = () => verifyQrTicket(db, { userId: ownerId, [key]: ticket.body[key] }, { secret });
    process.env.APP_ENV = 'production';
    assert.equal((await verify()).status, 403);
    process.env.APP_ENV = 'demo';
    assert.equal((await verify()).body.status, 'PICKED_UP');
    assert.notEqual((await verify()).status, 200);
    const where = { orderId, recipientId: userId };
    assert.equal(await db.pickupNotification.count({ where }), 1);
    const sent = [];
    const run = () => deliverNextPickupNotification(db, async message => { sent.push(message.data); }, { orderId });
    await Promise.all([run(), run()]);
    assert.equal(sent.length, 1);
    assert.equal(sent[0].type, 'ORDER_PICKED_UP');
    assert.deepEqual(Object.keys(sent[0]).sort(), ['eventId', 'type']);
    assert.equal(await db.pickupNotification.count({ where }), 0);
  }
});
