import assert from 'node:assert/strict';
import { randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { URL } from 'node:url';
import express from 'express';
import { PrismaClient } from '@prisma/client';
import { createApplicationRouter } from '../src/modules/business/application-routes.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('parallel applications create exactly one pending business in PostgreSQL',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);
    assert.ok(['localhost', '127.0.0.1'].includes(url.hostname));
    assert.equal(url.pathname, '/sonlokma_test');
    const db = new PrismaClient();
    const ownerId = randomUUID();
    const neighborhoodId = randomUUID();
    t.after(async () => {
      try {
        await db.business.deleteMany({ where: { ownerId } });
        await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
        await db.user.deleteMany({ where: { id: ownerId } });
      } finally {
        await db.$disconnect();
      }
    });
    await db.user.create({ data: { id: ownerId, role: 'BUSINESS', phoneVerified: true,
      phone: '+905' + randomInt(100000000, 999999999) } });
    await db.neighborhood.create({ data: { id: neighborhoodId, name: 'Test', district: 'Test',
      city: randomUUID(), lat: 37, lng: 35 } });
    const env = { APP_ENV: 'demo' };
    const app = express();
    app.use('/business', createApplicationRouter(db, (req, res, next) => {
      req.user = { id: ownerId, role: 'BUSINESS' };
      next();
    }, env));
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    t.after(() => server.close());
    const submit = async area => (await fetch('http://127.0.0.1:' + server.address().port + '/business/apply', {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ name: 'Test', category: 'CAFE', lat: 37, lng: 35,
        address: 'Test', neighborhoodId: area })
    })).status;
    assert.equal(await submit(randomUUID()), 400);
    const results = await Promise.all([submit(neighborhoodId), submit(neighborhoodId)]);
    assert.deepEqual(results.sort(), [202, 409]);
    assert.deepEqual(await db.business.findMany({ where: { ownerId }, select: {
      status: true, neighborhoodId: true
    } }), [{ status: 'PENDING', neighborhoodId }]);
    const first = await db.business.findFirstOrThrow({ where: { ownerId } });
    await db.business.update({ where: { id: first.id }, data: { status: 'REJECTED' } });
    await db.user.update({ where: { id: ownerId }, data: {
      phoneVerified: false, phone: null, loginEmail: ownerId + '@example.invalid'
    } });
    env.APP_ENV = 'production';
    assert.equal(await submit(neighborhoodId), 403);
    env.APP_ENV = 'demo';
    assert.equal(await submit(neighborhoodId), 202);
    const history = await db.business.findMany({ where: { ownerId } });
    assert.equal(history.length, 2);
    assert.equal(history.find(row => row.id === first.id).status, 'REJECTED');
    assert.equal(history.find(row => row.id !== first.id).status, 'PENDING');
  });
