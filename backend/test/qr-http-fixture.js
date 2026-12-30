import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { URL } from 'node:url';
import express from 'express';
import { SignJWT } from 'jose';
import { PrismaClient } from '@prisma/client';

import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createQrRouter } from '../src/modules/qr/qr-routes.js';

export async function setupQrHttp(t, clock) {
  const url = new URL(process.env.DATABASE_URL);
  assert.ok(
    ['localhost', '127.0.0.1'].includes(url.hostname) &&
    url.pathname === '/sonlokma_test'
  );

  const db = new PrismaClient();
  const secret = randomBytes(32).toString('hex');
  const qrSecret = randomBytes(32).toString('hex');

  const customerId = randomUUID();
  const ownerId = randomUUID();
  const strangerId = randomUUID();
  const adminId = randomUUID();
  const neighborhoodId = randomUUID();
  const businessId = randomUUID();
  const otherBusinessId = randomUUID();
  const packageId = randomUUID();

  const userIds = [
    customerId, ownerId, strangerId, adminId
  ];


  const app = express();

  app.use('/api/v1', createQrRouter(
    db,
    createAccessTokenMiddleware(db, () => secret),
    () => qrSecret,
    clock
  ));

  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');

  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));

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

  const phone = randomInt(100000000, 999999995);

  await db.user.createMany({
    data: [
      [customerId, 'CUSTOMER'],
      [ownerId, 'BUSINESS'],
      [strangerId, 'BUSINESS'],
      [adminId, 'ADMIN']
    ].map(([id, role], i) => ({
      id,
      role,
      phone: '+905' + (phone + i),
      phoneVerified: true
    }))
  });

  await db.neighborhood.create({
    data: {
      id: neighborhoodId,
      name: 'HTTP QR Test',
      district: 'Test',
      city: randomUUID(),
      lat: 37,
      lng: 35
    }
  });

  const business = {
    neighborhoodId,
    name: 'HTTP Test Business',
    category: 'MARKET',
    address: 'Test',
    lat: 37,
    lng: 35,
    status: 'APPROVED'
  };

  await db.business.createMany({
    data: [
      { ...business, id: businessId, ownerId },
      {
        ...business,
        id: otherBusinessId,
        ownerId: strangerId
      }
    ]
  });

  await db.package.create({
    data: {
      id: packageId,
      businessId,
      title: 'HTTP QR Test Package',
      category: 'MARKET',
      originalPrice: 2000,
      price: 1000,
      quantity: 20,
      available: 10,
      pickupStart: new Date(clock() - 60000),
      pickupEnd: new Date(clock() + 3600000),
      status: 'ACTIVE'
    }
  });

  const makeOrder = (status = 'PAID') =>
    db.order.create({
      data: {
        userId: customerId,
        packageId,
        type: 'PURCHASE',
        quantity: 1,
        totalPrice: 1000,
        status,
        reservationExpiresAt: new Date(clock() - 1000),
        idempotencyKey: randomUUID()
      }
    });

  const sign = (id, expiration = '15m') =>
    new SignJWT({})
      .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
      .setSubject(id)
      .setIssuer('sonlokma')
      .setAudience('sonlokma-api')
      .setExpirationTime(expiration)
      .sign(Buffer.from(secret));

  const [
    customerToken,
    ownerToken,
    strangerToken,
    adminToken
  ] = await Promise.all(userIds.map(id => sign(id)));

  const base =
    'http://127.0.0.1:' +
    server.address().port +
    '/api/v1';

  const get = (id, access = customerToken) =>
    fetch(base + '/orders/' + id + '/qr', {
      headers: access
        ? { Authorization: 'Bearer ' + access }
        : {}
    });

  const verify = (body, access = ownerToken) =>
    fetch(base + '/business/orders/verify-qr', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(access
          ? { Authorization: 'Bearer ' + access }
          : {})
      },
      body: JSON.stringify(body)
    });

  async function error(response, status, code) {
    assert.equal(response.status, status);
    const body = await response.json();
    assert.equal(body.code, code);
    assert.equal(typeof body.message, 'string');
  }

  return { db, makeOrder, get, verify, error, sign, ownerId,
    customerToken, ownerToken, adminToken, strangerToken };
}
