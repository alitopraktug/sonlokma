import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import express from 'express';
import { SignJWT } from 'jose';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { deliverNextClaimNotification } from '../src/modules/notifications/claim-notification-worker.js';
import { createPushDevicesRouter } from '../src/modules/notifications/push-devices-routes.js';
import { createSuspendedMealsRouter } from '../src/modules/suspended-meals/suspended-meals-routes.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('suspended meals carry over and claims are private and limited to one per Istanbul day',
  { skip: !integration }, async t => {
    const db = new PrismaClient();
    const secret = randomBytes(32).toString('hex');
    const users = Array.from({ length: 4 }, () => randomUUID());
    const [donorId, , , unverifiedId] = users;
    const neighborhoodId = randomUUID();
    const businessId = randomUUID();
    const packageId = randomUUID();
    const nextPackageId = randomUUID();
    const phone = randomInt(100_000_000, 999_999_995);
    let now = Date.parse('2026-12-04T20:59:30Z');

    const app = express();
    app.use('/api/v1/users/me', createPushDevicesRouter(db, createAccessTokenMiddleware(db, () => secret)));
    app.use('/api/v1', createSuspendedMealsRouter(db,
      createAccessTokenMiddleware(db, () => secret),
      createAccessTokenMiddleware(db, () => secret, { unverifiedStatus: 403 }), () => now));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(async () => {
      server.closeAllConnections();
      await new Promise(resolve => server.close(resolve));
      try {
        await db.suspendedMeal.deleteMany({ where: { businessId } });
        await db.order.deleteMany({ where: { userId: { in: users } } });
        await db.package.deleteMany({ where: { businessId } });
        await db.business.deleteMany({ where: { id: businessId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: { in: users } } });
      } finally {
        await db.$disconnect();
      }
    });

    await db.user.createMany({ data: users.map((id, i) =>
      ({ id, phone: '+905' + (phone + i), phoneVerified: id !== unverifiedId })) });
    await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test',
      city: randomUUID(), lat: 37, lng: 35 } });
    await db.business.create({ data: { id: businessId, ownerId: donorId, neighborhoodId,
      name: 'Test Firm', category: 'MARKET', status: 'APPROVED', address: 'Test', lat: 37, lng: 35 } });
    await db.package.create({ data: { id: packageId, businessId, title: 'Test Pack',
      category: 'MARKET', originalPrice: 2000, price: 1000, quantity: 2, available: 2, suspendable: true,
      pickupStart: new Date(now - 180 * 60_000), pickupEnd: new Date(now + 30_000) } });

    const tokens = await Promise.all(users.map(id => new SignJWT({ role: 'CUSTOMER' })
      .setProtectedHeader({ alg: 'HS256', typ: 'JWT' }).setSubject(id).setIssuer('sonlokma')
      .setAudience('sonlokma-api').setExpirationTime('15m').sign(Buffer.from(secret))));
    const base = 'http://127.0.0.1:' + server.address().port + '/api/v1';
    const auth = index => ({ Authorization: 'Bearer ' + tokens[index] });
    const post = (route, index, key, body) => fetch(base + route, {
      method: 'POST',
      headers: { ...auth(index), 'Idempotency-Key': key, 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    const reserve = key => post('/donations', 0, key, { packageId, quantity: 2 });
    const claim = (index, key = randomUUID()) => post('/suspended/claim', index, key, { businessId });
    const list = async index => (await fetch(base + '/donations/me?limit=1', { headers: auth(index) })).json();
    const deviceToken = 'device-' + randomUUID();
    const logoutToken = 'device-' + randomUUID();
    const unregister = (token, headers = {}) => fetch(base + '/users/me/device-token', {
      method: 'DELETE',
      headers: { ...headers, 'Content-Type': 'application/json' },
      body: JSON.stringify({ token })
    });
    assert.equal((await post('/users/me/device-token', 0, randomUUID(), { token: deviceToken })).status, 204);
    assert.equal((await post('/users/me/device-token', 0, randomUUID(), { token: deviceToken })).status, 204);
    assert.equal(await db.pushDevice.count({ where: { userId: donorId } }), 1);

    const donationKey = randomUUID();
    const [pending, unverified] = await Promise.all([reserve(donationKey).then(async res => {
      assert.equal(res.status, 201);
      return res.json();
    }), claim(3)]);
    assert.equal(unverified.status, 403);
    assert.equal(pending.status, 'PENDING_PAYMENT');
    assert.equal(pending.type, 'DONATION');
    assert.equal(pending.totalPrice, 2000);
    assert.deepEqual(await (await reserve(donationKey)).json(), pending);
    assert.equal(await db.suspendedMeal.count({ where: { businessId } }), 0);
    assert.equal((await claim(1)).status, 409);
    assert.equal((await list(0)).total, 0);

    // Confirmed payment is staged in the fixture until the payment callback integration lands.
    await db.$transaction([
      db.order.update({ where: { id: pending.id }, data: { status: 'PAID' } }),
      db.suspendedMeal.createMany({ data: Array.from({ length: 2 }, () =>
        ({ businessId, donationOrderId: pending.id, createdAt: new Date(now) })) })
    ]);

    assert.equal((await post('/users/me/device-token', 0, randomUUID(), { token: logoutToken })).status, 204);
    const logoutDevice = await db.pushDevice.findUniqueOrThrow({ where: { token: logoutToken } });
    const oneKey = randomUUID();
    const firstResponse = await claim(1, oneKey);
    assert.equal(firstResponse.status, 201);
    const first = await firstResponse.json();
    assert.equal(first.totalPrice, 0);
    assert.equal(first.status, 'PAID');
    assert.equal(first.packageId, packageId);
    assert.deepEqual(await (await claim(1, oneKey)).json(), first);
    assert.equal(await db.claimNotification.count({ where: { claimOrderId: first.id } }), 2);
    assert.equal((await unregister(logoutToken)).status, 401);
    assert.equal((await unregister(' ', auth(0))).status, 400);
    assert.equal((await unregister(logoutToken, auth(1))).status, 204);
    assert.equal(await db.claimNotification.count({ where: { deviceId: logoutDevice.id } }), 1);
    assert.equal((await unregister(logoutToken, auth(0))).status, 204);
    assert.equal((await unregister(logoutToken, auth(0))).status, 204);
    assert.equal(await db.pushDevice.findUnique({ where: { token: logoutToken } }), null);
    assert.equal(await db.claimNotification.count({ where: { claimOrderId: first.id } }), 1);
    assert.equal((await (await claim(1)).json()).code, 'CLAIM_LIMIT_REACHED');
    const summary = await list(0);
    assert.equal(summary.total, 2);
    assert.equal(summary.pending, 1);
    assert.equal(summary.claimed, 1);
    assert.ok(summary.nextCursor);
    assert.equal(Object.hasOwn(summary.items[0], 'claimOrderId'), false);
    assert.equal((await list(2)).total, 0);

    now += 60_000;
    const noPickupSlot = await claim(1);
    assert.equal(noPickupSlot.status, 409);
    assert.equal((await noPickupSlot.json()).code, 'NO_SUSPENDED_AVAILABLE');
    assert.equal((await list(0)).pending, 1);

    const nextPickupEnd = new Date(now + 180 * 60_000);
    await db.package.create({ data: { id: nextPackageId, businessId, title: 'Next pickup package',
      category: 'MARKET', originalPrice: 2000, price: 1000, quantity: 2, available: 2, suspendable: true,
      pickupStart: new Date(now), pickupEnd: nextPickupEnd } });

    const race = await Promise.all([claim(1), claim(2)]);
    assert.deepEqual(race.map(response => response.status).sort(), [201, 409]);
    const carriedClaim = await race.find(response => response.status === 201).json();
    assert.equal(carriedClaim.packageId, nextPackageId);
    assert.equal(carriedClaim.reservationExpiresAt, nextPickupEnd.toISOString());
    const carriedMeal = await db.suspendedMeal.findUniqueOrThrow({ where: { claimOrderId: carriedClaim.id } });
    assert.equal(carriedMeal.donationOrderId, pending.id);
    assert.equal((await list(0)).claimed, 2);
    assert.equal((await db.package.findUnique({ where: { id: packageId } })).available, 0);
    assert.equal(await db.order.count({ where: { packageId: { in: [packageId, nextPackageId] }, type: 'CLAIM' } }), 2);
    const jobs = await db.claimNotification.findMany({ where: { recipientId: donorId } });
    assert.equal(jobs.length, 2);
    const sent = [];
    const retryJob = async () => { throw new Error('transient FCM error'); };
    assert.equal(await deliverNextClaimNotification(db, retryJob), true);
    const retried = await db.claimNotification.findFirstOrThrow({ where: { recipientId: donorId, attempts: 1 } });
    assert.ok(retried.availableAt.getTime() > Date.now());
    await db.claimNotification.update({ where: { id: retried.id }, data: { availableAt: new Date(0) } });
    const send = async message => { sent.push(message); };
    const deliveries = await Promise.all([deliverNextClaimNotification(db, send), deliverNextClaimNotification(db, send)]);
    assert.deepEqual(deliveries, [true, true]);
    assert.deepEqual(new Set(sent.map(message => message.data.eventId)), new Set(jobs.map(job => job.id)));
    assert.ok(sent.every(message => message.token === deviceToken &&
      message.data.type === 'DONATION_CLAIMED' && !Object.hasOwn(message.data, 'claimOrderId')));
    assert.equal(await db.claimNotification.count({ where: { recipientId: donorId } }), 0);
  });
