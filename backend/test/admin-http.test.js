import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { randomBytes, randomInt, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import { URL } from 'node:url';
import express from 'express';
import { SignJWT } from 'jose';
import { PrismaClient } from '@prisma/client';

import { createAdminRouter } from '../src/modules/admin/admin-review-routes.js';

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('admin review over HTTP and PostgreSQL', { skip: !integration }, async t => {
  const database = new URL(process.env.DATABASE_URL);
  assert.ok(['localhost', '127.0.0.1'].includes(database.hostname));
  assert.equal(database.pathname, '/sonlokma_test');

  const db = new PrismaClient();
  const secret = randomBytes(32).toString('hex');
  const admin = randomUUID();
  const otherAdmin = randomUUID();
  const unverified = randomUUID();
  const customer = randomUUID();
  const neighborhoodId = randomUUID();
  const [first, second, failure, revoked] = Array.from({ length: 4 }, () =>
    '00000000-0000-4000-8000-' + randomUUID().slice(-12)).sort();
  const ids = [first, second, failure, revoked];
  const app = express();
  let beforeTransaction;
  const reviewDb = {
    user: db.user,
    async $transaction(callback) {
      if (beforeTransaction) await beforeTransaction();
      return db.$transaction(callback);
    }
  };
  app.use('/api/v1/admin/businesses', createAdminRouter(reviewDb, () => secret));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    try {
      await db.$executeRaw`DELETE FROM "AdminBusinessDecision" WHERE "businessId" IN (${first}::uuid, ${second}::uuid, ${failure}::uuid, ${revoked}::uuid)`;
      await db.business.deleteMany({ where: { id: { in: ids } } });
      await db.neighborhood.deleteMany({ where: { id: neighborhoodId } });
      await db.user.deleteMany({ where: { id: { in: [admin, otherAdmin, unverified, customer] } } });
    } finally {
      await db.$disconnect();
    }
  });

  const phone = randomInt(100000000, 999999995);
  await db.user.createMany({
    data: [
      { id: admin, role: 'ADMIN', phoneVerified: true },
      { id: otherAdmin, role: 'ADMIN', phoneVerified: true },
      { id: unverified, role: 'ADMIN', phoneVerified: false },
      { id: customer, role: 'CUSTOMER', phoneVerified: true }
    ].map((user, index) => ({ ...user, phone: '+905' + (phone + index) }))
  });
  await db.neighborhood.create({
    data: { id: neighborhoodId, name: 'Admin test', district: 'Test', city: randomUUID(), lat: 41, lng: 29 }
  });
  await db.business.createMany({
    data: ids.map(id => ({
      id, ownerId: customer, neighborhoodId, name: 'Test business', address: 'Test',
      category: 'BAKERY', lat: 41, lng: 29
    }))
  });

  const base = 'http://127.0.0.1:' + server.address().port + '/api/v1/admin/businesses';
  async function request(path, user, body) {
    const headers = {};
    if (user) {
      const token = await new SignJWT({ role: 'ADMIN' })
        .setProtectedHeader({ alg: 'HS256' })
        .setIssuer('sonlokma').setAudience('sonlokma-api')
        .setSubject(user).setExpirationTime('5m').sign(Buffer.from(secret));
      headers.Authorization = 'Bearer ' + token;
    }
    if (body) headers['Content-Type'] = 'application/json';
    return fetch(base + path, { method: body ? 'POST' : 'GET', headers, body: JSON.stringify(body) });
  }

  await t.test('both endpoints require a current verified ADMIN', async () => {
    for (const [path, body] of [['/pending', undefined], ['/' + first + '/decision', { decision: 'APPROVED' }]]) {
      assert.equal((await request(path, undefined, body)).status, 401);
      assert.equal((await request(path, unverified, body)).status, 403);
      assert.equal((await request(path, customer, body)).status, 403);
    }
    await db.user.update({ where: { id: otherAdmin }, data: { role: 'CUSTOMER' } });
    assert.equal((await request('/' + revoked + '/decision', otherAdmin, { decision: 'APPROVED' })).status, 403);
    await db.user.update({ where: { id: otherAdmin }, data: { role: 'ADMIN' } });
  });

  await t.test('list paginates by UUID and rejects invalid input', async () => {
    assert.equal((await request('/pending?limit=0', admin)).status, 400);
    assert.equal((await request('/pending?cursor=invalid', admin)).status, 400);
    const page = await request('/pending?limit=1&cursor=00000000-0000-4000-8000-000000000000', admin);
    assert.equal(page.status, 200);
    assert.deepEqual(await page.json(), {
      items: [{ id: first, name: 'Test business', address: 'Test', category: 'BAKERY', status: 'PENDING' }],
      nextCursor: first
    });
    const after = await request('/pending?cursor=' + first, admin);
    assert.deepEqual((await after.json()).items.slice(0, 3).map(item => item.id), [second, failure, revoked]);
  });

  await t.test('role revoked after token authentication is checked again inside the transaction', async () => {
    beforeTransaction = () => db.user.update({ where: { id: otherAdmin }, data: { role: 'CUSTOMER' } });
    try {
      const res = await request('/' + revoked + '/decision', otherAdmin, { decision: 'REJECTED' });
      assert.equal(res.status, 403);
      assert.equal((await db.business.findUniqueOrThrow({ where: { id: revoked } })).status, 'PENDING');
      assert.equal(await db.adminBusinessDecision.count({ where: { businessId: revoked } }), 0);
    } finally {
      beforeTransaction = undefined;
      await db.user.update({ where: { id: otherAdmin }, data: { role: 'ADMIN' } });
    }
  });

  await t.test('concurrent decisions yield one transition and exactly one audit event', async () => {
    const path = '/' + first + '/decision';
    assert.equal((await request(path, admin, { decision: 'APPROVED', reason: 'extra' })).status, 400);
    assert.equal((await request('/' + randomUUID() + '/decision', admin, { decision: 'APPROVED' })).status, 404);
    const responses = await Promise.all([
      request(path, admin, { decision: 'APPROVED' }),
      request(path, otherAdmin, { decision: 'REJECTED' })
    ]);
    assert.deepEqual(responses.map(response => response.status).sort(), [200, 409]);
    const winner = responses.findIndex(response => response.status === 200);
    const decision = await responses[winner].json();
    const loser = await responses[1 - winner].json();
    assert.equal(loser.code, 'BUSINESS_ALREADY_REVIEWED');
    const audit = await db.adminBusinessDecision.findMany({ where: { businessId: first } });
    assert.equal(audit.length, 1);
    assert.equal(audit[0].actorId, winner === 0 ? admin : otherAdmin);
    assert.equal(audit[0].previousStatus, 'PENDING');
    assert.equal(audit[0].nextStatus, decision.status);
    assert.equal((await request(path, admin, { decision: 'APPROVED' })).status, 409);
  });

  await t.test('a database rejected audit insert rolls back the state transition', async () => {
    await db.adminBusinessDecision.create({
      data: { actorId: admin, businessId: failure, previousStatus: 'PENDING', nextStatus: 'APPROVED' }
    });
    const res = await request('/' + failure + '/decision', admin, { decision: 'REJECTED' });
    assert.equal(res.status, 503);
    assert.equal((await res.json()).code, 'SERVICE_UNAVAILABLE');
    assert.equal((await db.business.findUniqueOrThrow({ where: { id: failure } })).status, 'PENDING');
    assert.equal(await db.adminBusinessDecision.count({ where: { businessId: failure } }), 1);
  });

  await t.test('a restricted runtime role can insert audit events only', async () => {
    // The generated identifier contains only lowercase hex and a fixed prefix.
    const role = 'admin_runtime_' + randomUUID().replaceAll('-', '');
    const rollback = new Error('rollback test role and event');
    await assert.rejects(db.$transaction(async tx => {
      await tx.$executeRawUnsafe('CREATE ROLE ' + role);
      await tx.$executeRawUnsafe('GRANT USAGE ON SCHEMA public TO ' + role);
      await tx.$executeRawUnsafe('GRANT INSERT ON TABLE "AdminBusinessDecision" TO ' + role);
      await tx.$executeRawUnsafe('SET LOCAL ROLE ' + role);
      const [acl] = await tx.$queryRaw`
        SELECT has_table_privilege('"AdminBusinessDecision"', 'INSERT') AS "insert",
               has_table_privilege('"AdminBusinessDecision"', 'SELECT') AS "select",
               has_table_privilege('"AdminBusinessDecision"', 'UPDATE') AS "update",
               has_table_privilege('"AdminBusinessDecision"', 'DELETE') AS "delete",
               has_table_privilege('"AdminBusinessDecision"', 'TRUNCATE') AS "truncate"
      `;
      assert.deepEqual(acl, { insert: true, select: false, update: false, delete: false, truncate: false });
      const inserted = await tx.$executeRaw`
        INSERT INTO "AdminBusinessDecision" ("actorId", "businessId", "previousStatus", "nextStatus")
        VALUES (${admin}::uuid, ${second}::uuid, 'PENDING', 'APPROVED')
      `;
      assert.equal(inserted, 1);
      throw rollback;
    }), error => error === rollback);
    assert.equal(await db.adminBusinessDecision.count({ where: { businessId: second } }), 0);
  });
  await t.test('rejection is final and a business account cannot decide its own application', async () => {
    const path = '/' + revoked + '/decision';
    const { ownerId } = await db.business.findUniqueOrThrow({ where: { id: revoked } });
    assert.equal(ownerId, customer);
    await db.user.update({ where: { id: customer }, data: { role: 'BUSINESS' } });
    assert.equal((await request(path, customer, { decision: 'APPROVED' })).status, 403);
    assert.equal((await request(path, admin, { decision: 'PENDING' })).status, 400);
    const rejection = await request(path, admin, { decision: 'REJECTED' });
    assert.equal(rejection.status, 200);
    assert.equal((await rejection.json()).status, 'REJECTED');
    for (const decision of ['APPROVED', 'REJECTED']) {
      assert.equal((await request(path, otherAdmin, { decision })).status, 409);
    }
    assert.equal((await db.business.findUniqueOrThrow({ where: { id: revoked } })).status, 'REJECTED');
    assert.deepEqual(await db.adminBusinessDecision.findMany({
      where: { businessId: revoked }, select: { actorId: true, nextStatus: true }
    }), [{ actorId: admin, nextStatus: 'REJECTED' }]);
  });
});
