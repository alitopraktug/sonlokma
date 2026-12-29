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
import { applyDemoFixtures, fixtureId, pickupWindow, readDemoSeedConfig, readPhotoBase, seedDemo } from '../src/demo/demo-seed.js';
import { businesses as shops, pastOrders, photoUrl } from '../src/demo/demo-catalog.js';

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

test('demo catalogue is complete and priced like a real surplus package', () => {
  const packs = shops.flatMap(shop => shop.packages);
  assert.equal(shops.filter(shop => shop.owner === 'demo').length, 1);
  assert.equal(new Set(shops.map(shop => shop.name)).size, shops.length);
  for (const shop of shops) assert.ok(shop.donated < shop.packages[0].quantity);
  for (const pack of packs) {
    assert.ok(pack.hints.length > 0);
    assert.ok(pack.price >= pack.original * 0.3 && pack.price <= pack.original * 0.5, pack.title);
  }
});

test('demo pickup windows always stay open for at least an hour', () => {
  for (const shop of shops) {
    for (const time of ['08:00', '18:30', '21:30', '23:50']) {
      const now = new Date('2026-12-18T' + time + ':00+03:00');
      const window = pickupWindow(shop, '2026-12-18', now);
      assert.ok(window.pickupEnd > window.pickupStart);
      assert.ok(window.pickupEnd - now >= 3600_000);
    }
  }
});

test('demo photos are optional and only accept an https folder', () => {
  assert.equal(readPhotoBase({}), null);
  assert.equal(photoUrl(null, shops[0], shops[0].packages[0]), null);
  const base = readPhotoBase({ DEMO_IMAGE_BASE_URL: 'https://example.invalid/demo/' });
  assert.equal(photoUrl(base, shops[0], shops[0].packages[0]), 'https://example.invalid/demo/bakery-simit.jpg');
  for (const value of ['http://example.invalid/demo/', 'https://example.invalid/demo', 'demo/']) {
    assert.throws(() => readPhotoBase({ DEMO_IMAGE_BASE_URL: value }), /https folder/);
  }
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
          where: { name: { in: shops.map(shop => shop.name) } },
          include: { owner: true }
        });
        assert.equal(businesses.length, shops.length);
        assert.ok(businesses.every(business => business.status === 'APPROVED'));
        assert.equal(new Set(businesses.map(business => business.ownerId)).size, shops.length);
        const bakery = businesses.find(business => business.name === shops[0].name);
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
        const daily = shops.flatMap(shop => shop.packages).length;
        const total = daily + pastOrders.length;
        const donated = shops.reduce((sum, shop) => sum + shop.donated, 0);
        const packs = await tx.package.findMany({ where: { ...where, status: 'ACTIVE' } });
        assert.equal(packs.length, daily);
        assert.ok(packs.every(pack => pack.available > 0 && pack.pickupEnd > now && pack.photoUrl === null));
        assert.ok(packs.filter(pack => pack.businessId === bakery.id).every(pack => pack.pickupStart <= now));
        const customer = users.find(user => user.role === 'CUSTOMER');
        const history = await tx.order.findMany({ where: { userId: customer.id } });
        assert.equal(history.length, pastOrders.length);
        assert.ok(history.every(order => order.status === 'PICKED_UP' && order.pickedUpAt < now));
        assert.equal(await tx.suspendedMeal.count({ where: { ...where, status: 'AVAILABLE',
          donationOrder: { type: 'DONATION', status: 'PAID' } } }), donated);
        await tx.package.update({ where: { id: packs[0].id }, data: { available: 1 } });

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
        await tx.business.update({ where: { id: bakery.id }, data: { name: 'Demo Fırın' } });
        await applyDemoFixtures(tx, emails, new Date(now.getTime() + 60_000), key);
        const restored = await tx.business.findMany({ where: { id: { in: ids } } });
        assert.equal(restored.find(row => row.id === bakery.id).name, shops[0].name);
        for (const business of businesses) {
          assert.equal(restored.find(row => row.id === business.id).ownerId, business.ownerId);
        }
        assert.equal(await tx.package.count({ where }), total + 1);
        assert.equal(await tx.suspendedMeal.count({ where }), donated);
        assert.equal(await tx.business.count({ where: { ownerId: owner.id } }), 1);
        await applyDemoFixtures(tx, emails, new Date(now.getTime() + 120_000), key);
        const rerun = await tx.business.findMany({ where: { id: { in: ids } } });
        for (const business of businesses) {
          assert.equal(rerun.find(row => row.id === business.id).ownerId, business.ownerId);
        }
        assert.equal(await tx.package.count({ where }), total + 1);
        assert.equal(await tx.user.count({ where: { loginEmail: { in: Object.values(emails) } } }), 3);
        assert.equal((await tx.package.findUniqueOrThrow({ where: { id: packs[0].id } })).available, 1);
        throw rollback;
      }, { timeout: 30_000 }), error => error === rollback);
      assert.equal(await db.user.count({ where: { loginEmail: { in: Object.values(emails) } } }), 0);
    } finally {
      await db.$disconnect();
    }
  });

test('same-day upgrade from the first seed keeps its package, stock and donation (rollback-only PostgreSQL test)',
  { skip: !integration }, async () => {
    const db = new PrismaClient();
    const key = randomUUID();
    const id = name => fixtureId(key, name);
    const emails = Object.fromEntries(['CUSTOMER', 'BUSINESS', 'ADMIN'].map(role =>
      [role, role.toLowerCase() + '-' + key + '@example.invalid']));
    const now = new Date('2026-12-18T13:45:00Z');
    const day = '2026-12-18';
    const legacyShops = { bakery: 'Demo Fırın', market: 'Demo Market', cafe: 'Demo Kafe' };
    const legacyIds = Object.keys(legacyShops).map(shop => id('package:' + shop + ':' + day));
    const rollback = new Error('rollback legacy upgrade');
    try {
      await assert.rejects(db.$transaction(async tx => {
        // Yesterday's run provides accounts and businesses; today's rows below match the first seed version.
        await applyDemoFixtures(tx, emails, new Date(now.getTime() - 24 * 3600_000), key);
        const ids = shops.map(shop => id('business:' + shop.key));
        const pickupEnd = new Date('2026-12-18T21:00:00Z');
        for (const [shop, name] of Object.entries(legacyShops)) {
          const packageId = id('package:' + shop + ':' + day);
          const donationId = id('donation:' + shop + ':' + day);
          const { category } = shops.find(item => item.key === shop);
          await tx.package.create({ data: { id: packageId, businessId: id('business:' + shop),
            title: name + ' Paketi', category, contentHints: ['Eski'], allergens: [], originalPrice: 20000,
            price: 7500, quantity: 8, available: 7, suspendable: true, pickupStart: now, pickupEnd,
            status: 'ACTIVE' } });
          await tx.order.create({ data: { id: donationId, userId: id('synthetic-donor'), packageId,
            type: 'DONATION', quantity: 1, totalPrice: 7500, originalUnitPrice: 20000, status: 'PAID',
            idempotencyKey: id('key:' + donationId), reservationExpiresAt: pickupEnd, createdAt: now } });
          await tx.suspendedMeal.create({ data: { id: id('meal:' + donationId),
            businessId: id('business:' + shop), donationOrderId: donationId, createdAt: now } });
        }
        // A customer already bought two of the old bakery packages.
        const orderId = id('customer-order');
        await tx.order.create({ data: { id: orderId, userId: id('account:CUSTOMER'), packageId: legacyIds[0],
          type: 'PURCHASE', quantity: 2, totalPrice: 15000, originalUnitPrice: 20000, status: 'PAID',
          idempotencyKey: id('key:customer-order'), reservationExpiresAt: pickupEnd, createdAt: now } });
        await tx.package.update({ where: { id: legacyIds[0] }, data: { available: 5 } });

        for (const minutes of [1, 2]) {
          await applyDemoFixtures(tx, emails, new Date(now.getTime() + minutes * 60_000), key);
          const today = await tx.package.findMany({
            where: { businessId: { in: ids }, status: 'ACTIVE', pickupEnd: { gt: now } } });
          assert.equal(today.length, shops.flatMap(shop => shop.packages).length);
          for (const [index, shop] of Object.keys(legacyShops).entries()) {
            const pack = shops.find(item => item.key === shop).packages[0];
            const kept = today.find(row => row.id === legacyIds[index]);
            assert.equal(kept.title, pack.title);
            assert.deepEqual([kept.quantity, kept.available, kept.price], [8, index === 0 ? 5 : 7, 7500]);
            assert.ok(!today.some(row => row.id === id('package:' + shop + ':' + pack.key + ':' + day)));
            assert.equal(await tx.suspendedMeal.count({
              where: { donationOrderId: id('donation:' + shop + ':' + day) } }), 1);
          }
          // Every unit missing from stock is backed by a donation or a customer order.
          for (const row of today) {
            const sold = await tx.order.aggregate({ where: { packageId: row.id }, _sum: { quantity: true } });
            assert.equal(row.quantity - row.available, sold._sum.quantity ?? 0, row.title);
          }
          const order = await tx.order.findUniqueOrThrow({ where: { id: orderId } });
          assert.deepEqual([order.packageId, order.totalPrice], [legacyIds[0], 15000]);
        }
        throw rollback;
      }, { timeout: 30_000 }), error => error === rollback);
    } finally {
      await db.$disconnect();
    }
  });
