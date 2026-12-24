import assert from 'node:assert/strict';
import { randomUUID, randomBytes } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { once } from 'node:events';
import express from 'express';
import { SignJWT } from 'jose';
import { createAccessTokenMiddleware } from '../src/modules/auth/access-token.js';
import { createBusinessPackagesRouter } from '../src/modules/business/package-routes.js';
import { test } from 'node:test';
import { PrismaClient } from '@prisma/client';
import { applyDemoFixtures, readDemoSeedConfig, seedDemo } from '../src/demo/demo-seed.js';

const config = {
  APP_ENV: 'demo', DEMO_SEED_CONFIRM: 'sonlokma_demo',
  DATABASE_URL: 'postgresql://localhost:5432/sonlokma_demo',
  DEMO_CUSTOMER_EMAIL: ' CUSTOMER@example.invalid ', DEMO_BUSINESS_EMAIL: 'business@example.invalid',
  DEMO_ADMIN_EMAIL: 'admin@example.invalid'
};

test('demo seed requires explicit environment, dedicated DB URL and three distinct emails', () => {
  assert.deepEqual(readDemoSeedConfig(config), {
    CUSTOMER: 'customer@example.invalid', BUSINESS: 'business@example.invalid', ADMIN: 'admin@example.invalid'
  });
  assert.throws(() => readDemoSeedConfig({ ...config, APP_ENV: 'production' }), /requires APP_ENV/);
  assert.throws(() => readDemoSeedConfig({ ...config, DEMO_SEED_CONFIRM: '' }), /explicit confirmation/);
  assert.throws(() => readDemoSeedConfig({ ...config, DATABASE_URL: 'postgresql://localhost/sonlokma' }),
    /dedicated/);
  assert.throws(() => readDemoSeedConfig({ ...config, DEMO_ADMIN_EMAIL: config.DEMO_CUSTOMER_EMAIL }),
    /distinct/);
  assert.throws(() => readDemoSeedConfig({ ...config, DEMO_ADMIN_EMAIL: 'invalid' }), /distinct/);
});

test('demo seed verifies actual database name before allowing writes', async () => {
  const db = { $transaction: async action => action({
    $queryRaw: async () => [{ name: 'sonlokma' }],
    $executeRaw: async () => assert.fail('no writes or locks allowed')
  }) };
  await assert.rejects(seedDemo(db, config), /non-demo database/);
  await assert.rejects(seedDemo({ $transaction: () => assert.fail('invalid env must not connect') },
    { ...config, APP_ENV: 'production' }), /requires APP_ENV/);
});

const integration = process.env.NODE_ENV === 'test' && Boolean(process.env.DATABASE_URL);

test('demo fixtures are visible and idempotent, without resetting stock (rollback-only PostgreSQL test)',
  { skip: !integration }, async () => {
    const db = new PrismaClient();
    const key = randomUUID();
    const emails = Object.fromEntries(['CUSTOMER', 'BUSINESS', 'ADMIN'].map(role =>
      [role, role.toLowerCase() + '-' + key + '@example.invalid']));
    const now = new Date('2026-12-18T13:45:00Z');
    const rollback = new Error('rollback demo fixtures');
    try {
      await assert.rejects(db.$transaction(async tx => {
        await applyDemoFixtures(tx, emails, now, key);
        const users = await tx.user.findMany({ where: { loginEmail: { in: Object.values(emails) } } });
        assert.deepEqual(users.map(user => user.role).sort(), ['ADMIN', 'BUSINESS', 'CUSTOMER']);
        assert.ok(users.every(user => user.phone === null && !user.phoneVerified && !user.deletedAt));
        const owner = users.find(user => user.role === 'BUSINESS');
        const businesses = await tx.business.findMany({
          where: { neighborhood: { district: 'Demo İlçe', city: 'İstanbul',
            name: { in: ['Demo Mahalle A', 'Demo Mahalle B', 'Demo Mahalle C'] } } },
          include: { owner: true }
        });
        assert.equal(businesses.length, 3);
        assert.ok(businesses.every(business => business.status === 'APPROVED'));
        assert.equal(new Set(businesses.map(business => business.ownerId)).size, 3);
        const bakery = businesses.find(business => business.category === 'BAKERY');
        assert.equal(bakery.ownerId, owner.id);
        assert.equal(await tx.business.count({ where: { ownerId: owner.id, status: 'APPROVED' } }), 1);
        for (const business of businesses.filter(business => business.id !== bakery.id)) {
          assert.equal(business.owner.role, 'BUSINESS');
          assert.ok(business.owner.deletedAt);
          assert.equal(business.owner.phone, null);
          assert.equal(business.owner.loginEmail, null);
          assert.equal(business.owner.phoneVerified, false);
        }
        const ids = businesses.map(business => business.id);
        const where = { businessId: { in: ids } };
        const packs = await tx.package.findMany({ where });
        assert.equal(packs.length, 3);
        assert.ok(packs.every(pack => pack.status === 'ACTIVE' && pack.available === 7 &&
          pack.pickupStart <= now && pack.pickupEnd > now));
        assert.equal(await tx.suspendedMeal.count({ where: { ...where, status: 'AVAILABLE',
          donationOrder: { type: 'DONATION', status: 'PAID' } } }), 3);
        await tx.package.update({ where: { id: packs[0].id }, data: { available: 6 } });

        // Exercise the real business HTTP router and its PostgreSQL owner check
        // inside the same rollback-only fixture transaction.
        const env = { APP_ENV: 'demo' };
        const secret = randomBytes(32).toString('hex');
        const app = express();
        const adapter = { business: tx.business, package: tx.package,
          $transaction: action => action(tx) };
        app.use('/business', createBusinessPackagesRouter(adapter,
          createAccessTokenMiddleware(tx, () => secret, { env }), () => now.getTime(), { env }));
        const server = app.listen(0, '127.0.0.1');
        await once(server, 'listening');
        const token = await new SignJWT({}).setProtectedHeader({ alg: 'HS256' }).setSubject(owner.id)
          .setIssuer('sonlokma').setAudience('sonlokma-api').setExpirationTime('5m').sign(Buffer.from(secret));
        try {
          const response = await fetch('http://127.0.0.1:' + server.address().port + '/business/packages', {
            method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + token },
            body: JSON.stringify({ title: 'Demo yeni paket', category: 'BAKERY', quantity: 2,
              originalPrice: 12000, price: 4000, pickupStart: now.toISOString(),
              pickupEnd: new Date(now.getTime() + 3600_000).toISOString() })
          });
          assert.equal(response.status, 201);
          assert.equal((await response.json()).business.id, bakery.id);
        } finally {
          server.closeAllConnections();
          await new Promise(resolve => server.close(resolve));
        }

        // Reproduce the old seed's ownership assignment, then repair it without resetting stock.
        await tx.business.updateMany({ where: { id: { in: ids } }, data: { ownerId: owner.id } });
        await applyDemoFixtures(tx, emails, new Date(now.getTime() + 60_000), key);
        const restored = await tx.business.findMany({ where: { id: { in: ids } } });
        for (const business of businesses) {
          assert.equal(restored.find(row => row.id === business.id).ownerId, business.ownerId);
        }
        assert.equal(await tx.package.count({ where }), 4);
        assert.equal(await tx.suspendedMeal.count({ where }), 3);
        assert.equal(await tx.business.count({ where: { ownerId: owner.id } }), 1);
        await applyDemoFixtures(tx, emails, new Date(now.getTime() + 120_000), key);
        const rerun = await tx.business.findMany({ where: { id: { in: ids } } });
        for (const business of businesses) {
          assert.equal(rerun.find(row => row.id === business.id).ownerId, business.ownerId);
        }
        assert.equal(await tx.package.count({ where }), 4);
        assert.equal(await tx.user.count({ where: { loginEmail: { in: Object.values(emails) } } }), 3);
        assert.equal((await tx.package.findUniqueOrThrow({ where: { id: packs[0].id } })).available, 6);
        throw rollback;
      }, { timeout: 30_000 }), error => error === rollback);
      assert.equal(await db.user.count({ where: { loginEmail: { in: Object.values(emails) } } }), 0);
    } finally {
      await db.$disconnect();
    }
  });
