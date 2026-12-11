import { URL } from 'node:url';
import test from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID, randomInt } from 'node:crypto';
import { PrismaClient } from '@prisma/client';

import {
  listPendingBusinesses,
  decideBusiness
} from '../src/modules/admin/admin-business-service.js';

const integration =
  process.env.NODE_ENV === 'test' &&
  Boolean(process.env.DATABASE_URL);

test('Admin approval with PostgreSQL',
  { skip: !integration }, async t => {
    const url = new URL(process.env.DATABASE_URL);

    assert.ok(
      ['localhost', '127.0.0.1'].includes(url.hostname) &&
      url.pathname === '/sonlokma_test',
      'An isolated local test database is required'
    );

    const db = new PrismaClient();

    const adminId = randomUUID();
    const secondAdminId = randomUUID();
    const ownerId = randomUUID();
    const customerId = randomUUID();
    const neighborhoodId = randomUUID();

    const businessIds = [
      randomUUID(),
      randomUUID(),
      randomUUID()
    ];

    const userIds = [
      adminId, secondAdminId, ownerId, customerId
    ];

    t.after(async () => {
      try {
        await db.business.deleteMany({
          where: { id: { in: businessIds } }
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
        [adminId, 'ADMIN'],
        [secondAdminId, 'ADMIN'],
        [ownerId, 'BUSINESS'],
        [customerId, 'CUSTOMER']
      ].map(([id, role]) => ({
        id,
        role,
        phone: '+905' + String(randomInt(100000000, 1000000000)),
        phoneVerified: true
      }))
    });

    await db.neighborhood.create({
      data: {
        id: neighborhoodId,
        name: 'Test ' + neighborhoodId,
        district: 'Test',
        city: 'Test',
        lat: 37,
        lng: 35
      }
    });

    await db.business.createMany({
      data: businessIds.map(id => ({
        id,
        ownerId,
        neighborhoodId,
        name: 'Integration Test Business',
        category: 'BAKERY',
        address: 'Test Address',
        lat: 37,
        lng: 35,
        status: 'PENDING'
      }))
    });

    await t.test('admin can list applications', async () => {
      const result = await listPendingBusinesses(db, {
        userId: adminId,
        limit: 100
      });

      assert.equal(result.status, 200);

      for (const id of businessIds) {
        assert.ok(result.body.items.some(b => b.id === id));
      }
    });

    await t.test('customer and business cannot approve', async () => {
      for (const userId of [customerId, ownerId]) {
        const result = await decideBusiness(db, {
          userId,
          businessId: businessIds[0],
          decision: 'APPROVED'
        });

        assert.equal(result.status, 403);
      }
    });

    await t.test('approval persists in database', async () => {
      const result = await decideBusiness(db, {
        userId: adminId,
        businessId: businessIds[0],
        decision: 'APPROVED'
      });

      assert.equal(result.status, 200);

      const business = await db.business.findUnique({
        where: { id: businessIds[0] }
      });

      assert.equal(business.status, 'APPROVED');
    });

    await t.test('rejection persists in database', async () => {
      const result = await decideBusiness(db, {
        userId: adminId,
        businessId: businessIds[1],
        decision: 'REJECTED'
      });

      assert.equal(result.status, 200);

      const business = await db.business.findUnique({
        where: { id: businessIds[1] }
      });

      assert.equal(business.status, 'REJECTED');
    });

    await t.test('concurrent admins cannot overwrite decision',
      async () => {
        const results = await Promise.all([
          decideBusiness(db, {
            userId: adminId,
            businessId: businessIds[2],
            decision: 'APPROVED'
          }),
          decideBusiness(db, {
            userId: secondAdminId,
            businessId: businessIds[2],
            decision: 'REJECTED'
          })
        ]);

        assert.deepEqual(
          results.map(r => r.status).sort(),
          [200, 409]
        );

        const winner = results.find(r => r.status === 200);

        const business = await db.business.findUnique({
          where: { id: businessIds[2] }
        });

        assert.equal(business.status, winner.body.status);
      });

    await t.test('reviewed applications leave pending queue',
      async () => {
        const result = await listPendingBusinesses(db, {
          userId: adminId,
          limit: 100
        });

        assert.equal(result.status, 200);

        assert.ok(
          result.body.items.every(
            b => !businessIds.includes(b.id)
          )
        );
      });
  });