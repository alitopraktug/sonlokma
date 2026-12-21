import assert from 'node:assert/strict';
import { randomUUID, randomInt } from 'node:crypto';
import { test } from 'node:test';
import { setTimeout as delay } from 'node:timers/promises';
import { PrismaClient } from '@prisma/client';

import { reservePaymentAttempt } from '../src/modules/payments/payment-store.js';
import { issueQrTicket } from '../src/modules/qr/qr-service.js';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';
import {
  hashToken,
  hashShortCode
} from '../src/modules/qr/qr-token.js';

const integration =
  process.env.NODE_ENV === 'test' &&
  Boolean(process.env.DATABASE_URL);

test('QR security and atomic pickup in PostgreSQL',
  { skip: !integration }, async t => {

    const db = new PrismaClient();
    const customerId = randomUUID();
    const ownerId = randomUUID();
    const strangerId = randomUUID();
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const otherBusinessId = randomUUID();
    const packageId = randomUUID();

    const secret = 'qr-integration-test-secret-at-least-32-characters';

    let now = Date.now();

    const options = {
      secret,
      clock: () => now
    };

    const userIds = [
      customerId,
      ownerId,
      strangerId
    ];

    t.after(async () => {
      try {
        await db.qrVerificationLimit.deleteMany({
          where: { userId: { in: userIds } }
        });

        await db.qrTicket.deleteMany({
          where: { order: { packageId } }
        });

        await db.order.deleteMany({
          where: { packageId }
        });

        await db.package.deleteMany({
          where: { id: packageId }
        });

        await db.business.deleteMany({
          where: {
            id: { in: [businessId, otherBusinessId] }
          }
        });

        await db.neighborhood.deleteMany({
          where: { id: neighborhoodId }
        });

        await db.user.deleteMany({
          where: { id: { in: userIds } }
        });
      } finally {
        await db.$disconnect();
      }
    });

    await db.user.createMany({
      data: [
        {
          id: customerId,
          role: 'CUSTOMER',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        },
        {
          id: ownerId,
          role: 'BUSINESS',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        },
        {
          id: strangerId,
          role: 'BUSINESS',
          phone: '+905' + String(randomInt(100000000, 1000000000)),
          phoneVerified: true
        }
      ]
    });

    await db.neighborhood.create({
      data: {
        id: neighborhoodId,
        name: 'QR Test',
        district: 'Test',
        city: randomUUID(),
        lat: 37,
        lng: 35
      }
    });

    const businessData = {
      neighborhoodId,
      name: 'QR Test Business',
      category: 'MARKET',
      address: 'Test',
      lat: 37,
      lng: 35,
      status: 'APPROVED'
    };

    await db.business.createMany({
      data: [
        {
          ...businessData,
          id: businessId,
          ownerId
        },
        {
          ...businessData,
          id: otherBusinessId,
          ownerId: strangerId
        }
      ]
    });

    await db.package.create({
      data: {
        id: packageId,
        businessId,
        title: 'QR Test Package',
        category: 'MARKET',
        originalPrice: 2000,
        price: 1000,
        quantity: 20,
        available: 10,
        pickupStart: new Date(now - 60000),
        pickupEnd: new Date(now + 3600000),
        status: 'ACTIVE',
        suspendable: true
      }
    });

    const makeOrder = (
      type = 'PURCHASE',
      status = 'PAID'
    ) => db.order.create({
      data: {
        userId: customerId,
        packageId,
        type,
        status,
        quantity: 1,
        totalPrice: type === 'CLAIM' ? 0 : 1000,
        reservationExpiresAt: new Date(now - 1000),
        idempotencyKey: randomUUID()
      }
    });

    const issue = (order, userId = customerId) =>
      issueQrTicket(db, {
        orderId: order.id,
        userId
      }, options);

    const verify = (credential, userId = ownerId) =>
      verifyQrTicket(db, {
        userId,
        ...credential
      }, options);

    await t.test('QR waits for the payment package lock without locking the order', async () => {
      const order = await makeOrder();
      const issuedTicket = await issue(order);
      assert.equal(issuedTicket.status, 200);

      const paymentHasPackage = Promise.withResolvers();
      const releasePayment = Promise.withResolvers();
      const qrConnection = Promise.withResolvers();
      const paymentDb = {
        $transaction: callback => db.$transaction(async tx => {
          const [{ pid }] = await tx.$queryRaw`SELECT pg_backend_pid() AS pid`;
          return callback({
            ...tx,
            $queryRaw: async (sql, ...values) => {
              const rows = await tx.$queryRaw(sql, ...values);
              if (sql.join('').includes('FROM "Package"') && sql.join('').includes('FOR UPDATE')) {
                paymentHasPackage.resolve(pid);
                await releasePayment.promise;
              }
              return rows;
            }
          });
        }, { timeout: 15000 })
      };
      const qrDb = {
        $transaction: (callback, options) => db.$transaction(async tx => {
          const [{ pid }] = await tx.$queryRaw`SELECT pg_backend_pid() AS pid`;
          qrConnection.resolve(pid);
          return callback(tx);
        }, { ...options, timeout: 15000 })
      };

      const payment = assert.rejects(
        reservePaymentAttempt(paymentDb, { orderId: order.id, userId: customerId }),
        { code: 'CHECKOUT_UNAVAILABLE' }
      );
      const verification = paymentHasPackage.promise.then(() => verifyQrTicket(qrDb, {
        userId: ownerId,
        token: issuedTicket.body.token
      }, options));
      // Observe the real PostgreSQL wait chain before probing the order lock.
      try {
        await Promise.race([
          (async () => {
            const [paymentPid, qrPid] = await Promise.all([
              paymentHasPackage.promise, qrConnection.promise
            ]);
            const deadline = Date.now() + 5000;
            while (Date.now() < deadline) {
              const [{ waiting }] = await db.$queryRaw`
                SELECT ${paymentPid}::int = ANY(pg_blocking_pids(${qrPid}::int)) AS waiting
              `;
              if (waiting) return;
              await delay(20);
            }
            assert.fail('QR did not wait on the payment transaction');
          })(),
          payment.then(() => assert.fail('Payment completed before QR waited')),
          verification.then(() => assert.fail('QR completed before waiting for payment'))
        ]);

        const [unlocked] = await db.$queryRaw`
          SELECT id FROM "Order" WHERE id = ${order.id}::uuid FOR UPDATE NOWAIT
        `;
        assert.equal(unlocked.id, order.id);
      } finally {
        releasePayment.resolve();
        await Promise.allSettled([payment, verification]);
      }

      await payment;
      assert.equal((await verification).status, 200);
      assert.equal((await verify({ token: issuedTicket.body.token })).body.code, 'QR_ALREADY_USED');
      now += 61000;
    });

    const purchase = await makeOrder();

    assert.equal(
      (await issue(purchase, strangerId)).status,
      404
    );

    const issued = await issue(purchase);
    assert.equal(issued.status, 200);

    const first = issued.body;

    const stored = await db.qrTicket.findUnique({
      where: { tokenDigest: hashToken(first.token) }
    });

    assert.ok(stored);
    assert.notEqual(stored.tokenDigest, first.token);
    assert.notEqual(stored.shortCodeDigest, first.shortCode);

    assert.equal(
      stored.shortCodeDigest,
      hashShortCode(first.shortCode, secret)
    );

    assert.equal(
      (await verify({ token: first.token }, strangerId)).status,
      400
    );

    assert.equal(
      (await verify({ token: first.token }, customerId)).status,
      403
    );

    await db.business.update({
      where: { id: businessId },
      data: { status: 'PENDING' }
    });

    assert.equal(
      (await verify({ token: first.token })).status,
      403
    );

    await db.business.update({
      where: { id: businessId },
      data: { status: 'APPROVED' }
    });

    const renewed = await issue(purchase);
    assert.equal(renewed.status, 200);

    assert.equal(
      (await verify({ token: first.token })).body.code,
      'QR_EXPIRED'
    );

    const current = renewed.body;

    const deliveries = await Promise.all([
      verify({ token: current.token }),
      verify({ shortCode: current.shortCode })
    ]);

    assert.deepEqual(
      deliveries.map(result => result.status).sort(),
      [200, 409]
    );

    assert.equal(
      deliveries.find(result => result.status === 409).body.code,
      'QR_ALREADY_USED'
    );

    const delivered = await db.order.findUnique({
      where: { id: purchase.id }
    });

    assert.equal(delivered.status, 'PICKED_UP');
    assert.ok(delivered.pickedUpAt);

    assert.equal(
      (await issue(purchase)).body.code,
      'QR_ALREADY_USED'
    );

    const donation = await makeOrder('DONATION');
    assert.equal((await issue(donation)).body.code, 'QR_INVALID');

    const unpaid = await makeOrder(
      'PURCHASE', 'PENDING_PAYMENT'
    );

    assert.equal(
      (await issue(unpaid)).body.code,
      'QR_INVALID'
    );

    const claim = await makeOrder('CLAIM');
    const claimTicket = await issue(claim);
    assert.equal(claimTicket.status, 200);

    now += 121000;

    assert.equal(
      (await verify({
        token: claimTicket.body.token
      })).body.code,
      'QR_EXPIRED'
    );

    const freshClaim = await issue(claim);

    assert.equal(
      (await verify({
        shortCode: freshClaim.body.shortCode
      })).status,
      200
    );

    const stock = await db.package.findUnique({
      where: { id: packageId }
    });

    assert.equal(stock.available, 10);

    // Start a fresh rate-limit window.
    now += 61000;

    for (let i = 0; i < 10; i++) {
      assert.equal(
        (await verify({ shortCode: 'INVALID' })).status,
        400
      );
    }

    const limited = await verify({ shortCode: 'INVALID' });
    assert.equal(limited.status, 429);
    assert.equal(limited.body.code, 'RATE_LIMITED');

    now += 61000;

    assert.equal(
      (await verify({ shortCode: 'INVALID' })).status,
      400
    );
  });
