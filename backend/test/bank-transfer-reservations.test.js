import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { bankTransferEnabled, reservationDeadline, reserveOrder } from '../src/modules/orders/order-service.js';
import { expirePackageReservations } from '../src/modules/orders/reservation-expiry.js';
import {
  bindCheckoutToken, processPaymentToken, reservePaymentAttempt
} from '../src/modules/payments/payment-store.js';

const minute = 60_000;

test('demo bank transfer is opt-in; deadlines never exceed pickup end', () => {
  const now = new Date('2026-12-18T14:00:00Z');
  const later = minutes => new Date(now.getTime() + minutes * minute);
  assert.equal(bankTransferEnabled({ DEMO_BANK_TRANSFER_ENABLED: 'true' }), false);
  assert.equal(bankTransferEnabled({ APP_ENV: 'production', DEMO_BANK_TRANSFER_ENABLED: 'true' }), false);
  assert.equal(bankTransferEnabled({ APP_ENV: 'demo' }), false);
  assert.equal(bankTransferEnabled({ APP_ENV: 'demo', DEMO_BANK_TRANSFER_ENABLED: 'true' }), true);
  assert.deepEqual(reservationDeadline(now, later(120), 'CARD'), later(10));
  assert.deepEqual(reservationDeadline(now, later(120), 'BANK_TRANSFER'), later(60));
  assert.deepEqual(reservationDeadline(now, later(20), 'BANK_TRANSFER'), later(20));
  assert.deepEqual(reservationDeadline(now, later(5), 'CARD'), later(5));
});

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('demo reservation, payment and expiry preserve inventory in PostgreSQL', { skip: !integration }, async t => {
  const db = new PrismaClient();
  const userId = randomUUID();
  const neighborhoodId = randomUUID();
  const businessId = randomUUID();
  const packageId = randomUUID();
  const shortPackageId = randomUUID();
  const now = Date.now();
  const clock = () => now;
  // This test also runs with the checkout adapter from the separate payment PR.
  // Keep the demo flags scoped to this test and restore them even on failure.
  const flags = { APP_ENV: 'demo', DEMO_BANK_TRANSFER_ENABLED: 'true' };
  const previous = Object.fromEntries(Object.keys(flags).map(key => [key, process.env[key]]));
  Object.assign(process.env, flags);
  t.after(() => {
    for (const [key, value] of Object.entries(previous)) {
      if (value === undefined) delete process.env[key];
      else process.env[key] = value;
    }
  });
  const enabled = { allowBankTransfer: bankTransferEnabled() };
  const phone = '+905' + randomInt(100_000_000, 999_999_999);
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
  await db.business.create({ data: { id: businessId, ownerId: userId, neighborhoodId,
    name: 'Test', category: 'MARKET', status: 'APPROVED', address: 'Test', lat: 37, lng: 35 } });
  const pack = { businessId, title: 'Test', category: 'MARKET', originalPrice: 2000, price: 1000,
    quantity: 4, available: 4, suspendable: true, pickupStart: new Date(now) };
  await db.package.createMany({ data: [
    { ...pack, id: packageId, pickupEnd: new Date(now + 120 * minute) },
    { ...pack, id: shortPackageId, pickupEnd: new Date(now + 20 * minute) }
  ] });
  const request = { userId, packageId, quantity: 1, idempotencyKey: randomUUID(),
    paymentMethod: 'BANK_TRANSFER' };
  assert.equal((await reserveOrder(db, request, clock)).status, 409);
  const timely = await reserveOrder(db, request, clock, enabled);
  assert.equal(timely.status, 201);
  assert.equal(timely.body.paymentMethod, 'BANK_TRANSFER');
  assert.equal(timely.body.reservationExpiresAt.getTime(), now + 60 * minute);
  assert.equal((await reserveOrder(db, request, clock, enabled)).body.id, timely.body.id);
  assert.equal((await reserveOrder(db, { ...request, paymentMethod: 'CARD' }, clock, enabled)).status, 409);

  const card = await reserveOrder(db, { ...request, idempotencyKey: randomUUID(), paymentMethod: 'CARD' }, clock);
  assert.equal(card.body.reservationExpiresAt.getTime(), now + 10 * minute);
  const late = await reserveOrder(db, { ...request, idempotencyKey: randomUUID(), type: 'DONATION' }, clock, enabled);
  assert.equal(late.status, 201);
  assert.equal(late.body.paymentMethod, 'BANK_TRANSFER');
  const capped = await reserveOrder(db, { ...request, packageId: shortPackageId,
    idempotencyKey: randomUUID() }, clock, enabled);
  assert.equal(capped.body.paymentMethod, 'BANK_TRANSFER');
  assert.equal(capped.body.reservationExpiresAt.getTime(), now + 20 * minute);
  assert.equal((await db.package.findUniqueOrThrow({ where: { id: packageId } })).available, 1);

  const setup = async order => {
    assert.equal(order.paymentMethod, 'BANK_TRANSFER');
    const attempt = await reservePaymentAttempt(db, { orderId: order.id, userId, paymentMethod: order.paymentMethod });
    const token = randomUUID();
    await bindCheckoutToken(db, attempt.id, token);
    const result = { status: 'SUCCEEDED', paymentId: randomUUID(), itemTransactions: [{
      itemId: 'basket', paymentTransactionId: randomUUID(), amountKurus: order.totalPrice
    }] };
    return { attempt, token, provider: { verify: async () => result } };
  };
  const first = await setup(timely.body);
  assert.equal(await processPaymentToken(db, first.provider, first.token), 'APPLIED');
  assert.equal((await db.order.findUniqueOrThrow({ where: { id: timely.body.id } })).status, 'PAID');

  const second = await setup(late.body);
  await db.order.update({ where: { id: late.body.id }, data: { reservationExpiresAt: new Date(now - 1) } });
  const releases = await Promise.all([
    expirePackageReservations(db, packageId, clock), expirePackageReservations(db, packageId, clock)
  ]);
  assert.equal(releases.reduce((sum, count) => sum + count, 0), 1);
  assert.equal((await db.order.findUniqueOrThrow({ where: { id: late.body.id } })).status, 'EXPIRED');
  assert.equal((await db.package.findUniqueOrThrow({ where: { id: packageId } })).available, 2);
  assert.equal(await processPaymentToken(db, second.provider, second.token), 'REVERSAL_REQUIRED');
  assert.equal(await processPaymentToken(db, second.provider, second.token), 'REVERSAL_REQUIRED');
  assert.equal(await db.paymentReversal.count({ where: { attemptId: second.attempt.id } }), 1);
  assert.equal(await db.suspendedMeal.count({ where: { donationOrderId: late.body.id } }), 0);
  assert.equal((await db.order.findUniqueOrThrow({ where: { id: late.body.id } })).status, 'EXPIRED');
  assert.equal((await db.package.findUniqueOrThrow({ where: { id: packageId } })).available, 2);
});
