import { URL } from 'node:url';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { createOtpService } from '../src/modules/auth/otp-service.js';
import { reserveOrder } from '../src/modules/orders/order-service.js';
import { startCheckout } from '../src/modules/payments/checkout-service.js';
import { processPaymentToken } from '../src/modules/payments/payment-store.js';
import { issueQrTicket } from '../src/modules/qr/qr-service.js';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';

test('demo OTP to bank payment and pickup with one local device', async t => {
  const url = new URL(process.env.DATABASE_URL);
  assert.equal(url.hostname, '127.0.0.1');
  assert.equal(url.pathname, '/sonlokma_test');
  assert.equal(process.env.NODE_ENV, 'test');
  process.env.APP_ENV = 'demo';
  process.env.DEMO_BANK_TRANSFER_ENABLED = 'true';
  const db = new PrismaClient();
  t.after(() => db.$disconnect());
  const secret = randomBytes(32).toString('hex');
  let code;
  const service = createOtpService({ db, otpSecret: secret, jwtSecret: randomBytes(32).toString('hex'),
    sendEmail: async (_, value) => { code = value; } });
  async function login(role) {
    const email = randomUUID() + '@example.invalid';
    assert.equal((await service.send({ email })).status, 204);
    const result = await service.verify({ email, code, name: 'Demo', role, kvkkAccepted: true });
    assert.equal(result.status, 200);
    assert.equal(result.body.user.loginEmail, email);
    return result.body.user.id;
  }
  const userId = await login('CUSTOMER');
  const ownerId = await login('BUSINESS');
  await db.pushDevice.create({ data: { userId, token: randomUUID() } });
  const now = Date.now();
  const area = await db.neighborhood.create({ data: { name: 'Test', district: 'Test', city: randomUUID(), lat: 37, lng: 35 } });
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
    const provider = {
      initialize: async () => ({ token, paymentPageUrl: 'https://example.invalid' }),
      verify: async input => {
        assert.equal(input.amountKurus, 1000);
        assert.equal(input.orderId, orderId);
        return { status: 'SUCCEEDED', paymentId, itemTransactions: [
          { itemId: orderId, paymentTransactionId: randomUUID(), amountKurus: 1000 }
        ] };
      }
    };
    const profile = { buyer: { id: userId }, billingAddress: { address: 'Test' }, shippingAddress: { address: 'Test' } };
    const start = () => startCheckout(db, { orderId, userId, paymentMethod }, profile, provider);
    await assert.rejects(startCheckout(db, { orderId, userId }, profile, provider), { code: 'CHECKOUT_UNAVAILABLE' });
    await start();
    const pay = () => processPaymentToken(db, provider, token);
    assert.deepEqual(await Promise.all([pay(), pay()]), ['APPLIED', 'APPLIED']);
    assert.equal((await db.order.findUniqueOrThrow({ where: { id: orderId } })).status, 'PAID');
    const ticket = await issue();
    assert.equal(ticket.status, 200);
    const verify = () => verifyQrTicket(db, { userId: ownerId, [key]: ticket.body[key] }, { secret });
    process.env.APP_ENV = 'production';
    assert.equal((await verify()).status, 403);
    process.env.APP_ENV = 'demo';
    assert.equal((await verify()).body.status, 'PICKED_UP');
    assert.notEqual((await verify()).status, 200);
    assert.equal(await db.pickupNotification.count({ where: { orderId, recipientId: userId } }), 1);
  }
});

