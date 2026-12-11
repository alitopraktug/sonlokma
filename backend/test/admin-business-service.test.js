import test from 'node:test';
import assert from 'node:assert/strict';
import {
  listPendingBusinesses,
  decideBusiness
} from '../src/modules/admin/admin-business-service.js';

const userId = '10000000-0000-4000-8000-000000000001';
const businessId = '20000000-0000-4000-8000-000000000001';
const secondId = '20000000-0000-4000-8000-000000000002';
const missingId = '20000000-0000-4000-8000-000000000099';

function fixture({
  role = 'ADMIN',
  deletedAt = null,
  phoneVerified = true,
  status = 'PENDING'
} = {}) {
  const users = [{ id: userId, role, deletedAt, phoneVerified }];

  const businesses = [
    {
      id: businessId,
      name: 'Test Bakery',
      category: 'BAKERY',
      address: 'Test Address',
      status
    },
    {
      id: secondId,
      name: 'Test Cafe',
      category: 'CAFE',
      address: 'Test Address',
      status: 'PENDING'
    }
  ];

  const db = {
    user: {
      async findFirst({ where }) {
        return users.find(user =>
          Object.entries(where).every(
            ([key, value]) => user[key] === value
          )
        ) ?? null;
      }
    },
    business: {
      async findMany({ where, take }) {
        return businesses
          .filter(b =>
            b.status === where.status &&
            (!where.id || b.id > where.id.gt)
          )
          .sort((a, b) => a.id.localeCompare(b.id))
          .slice(0, take)
          .map(b => ({ ...b }));
      },
      async updateMany({ where, data }) {
        const business = businesses.find(b =>
          b.id === where.id && b.status === where.status
        );

        if (!business) return { count: 0 };

        Object.assign(business, data);
        return { count: 1 };
      },
      async findUnique({ where }) {
        const business = businesses.find(b => b.id === where.id);
        return business ? { ...business } : null;
      }
    },
    async $transaction(callback) {
      return callback(db);
    }
  };

  return { db, businesses };
}

test('admin lists pending businesses', async () => {
  const { db } = fixture();
  const result = await listPendingBusinesses(db, { userId });

  assert.equal(result.status, 200);
  assert.equal(result.body.items.length, 2);
  assert.equal(result.body.nextCursor, null);
});

test('pagination returns next cursor', async () => {
  const { db } = fixture();

  const first = await listPendingBusinesses(db, {
    userId,
    limit: 1
  });

  assert.equal(first.body.items.length, 1);
  assert.equal(first.body.nextCursor, businessId);

  const second = await listPendingBusinesses(db, {
    userId,
    cursor: first.body.nextCursor,
    limit: 1
  });

  assert.equal(second.body.items[0].id, secondId);
  assert.equal(second.body.nextCursor, null);
});

test('approved businesses are excluded from pending queue', async () => {
  const { db } = fixture({ status: 'APPROVED' });
  const result = await listPendingBusinesses(db, { userId });

  assert.equal(result.body.items.length, 1);
  assert.equal(result.body.items[0].id, secondId);
});

for (const role of ['CUSTOMER', 'BUSINESS']) {
  test(`${role} cannot list or decide applications`, async () => {
    const { db, businesses } = fixture({ role });

    const list = await listPendingBusinesses(db, { userId });

    const decision = await decideBusiness(db, {
      userId,
      businessId,
      decision: 'APPROVED'
    });

    assert.equal(list.status, 403);
    assert.equal(decision.status, 403);
    assert.equal(businesses[0].status, 'PENDING');
  });
}

for (const options of [
  { deletedAt: new Date() },
  { phoneVerified: false }
]) {
  test(`inactive admin rejected: ${Object.keys(options)[0]}`, async () => {
    const { db } = fixture(options);

    const result = await decideBusiness(db, {
      userId,
      businessId,
      decision: 'APPROVED'
    });

    assert.equal(result.status, 403);
  });
}

for (const decision of ['APPROVED', 'REJECTED']) {
  test(`pending business becomes ${decision}`, async () => {
    const { db, businesses } = fixture();

    const result = await decideBusiness(db, {
      userId,
      businessId,
      decision
    });

    assert.equal(result.status, 200);
    assert.equal(result.body.status, decision);
    assert.equal(businesses[0].status, decision);
  });
}

test('invalid decision is rejected', async () => {
  const { db } = fixture();

  const result = await decideBusiness(db, {
    userId,
    businessId,
    decision: 'PENDING'
  });

  assert.equal(result.status, 400);
});

test('invalid business id is rejected', async () => {
  const { db } = fixture();

  const result = await decideBusiness(db, {
    userId,
    businessId: 'invalid',
    decision: 'APPROVED'
  });

  assert.equal(result.status, 400);
});

test('missing business returns not found', async () => {
  const { db } = fixture();

  const result = await decideBusiness(db, {
    userId,
    businessId: missingId,
    decision: 'APPROVED'
  });

  assert.equal(result.status, 404);
});

test('reviewed business cannot be reviewed again', async () => {
  const { db, businesses } = fixture({ status: 'APPROVED' });

  const result = await decideBusiness(db, {
    userId,
    businessId,
    decision: 'REJECTED'
  });

  assert.equal(result.status, 409);
  assert.equal(result.body.code, 'BUSINESS_ALREADY_REVIEWED');
  assert.equal(businesses[0].status, 'APPROVED');
});

test('competing decisions produce one successful result', async () => {
  const { db } = fixture();

  const results = await Promise.all(
    ['APPROVED', 'REJECTED'].map(decision =>
      decideBusiness(db, { userId, businessId, decision })
    )
  );

  assert.deepEqual(
    results.map(result => result.status).sort(),
    [200, 409]
  );
});

test('invalid pagination parameters are rejected', async () => {
  const { db } = fixture();

  for (const input of [
    { limit: 0 },
    { limit: 101 },
    { limit: 1.5 },
    { cursor: 'invalid' }
  ]) {
    const result = await listPendingBusinesses(db, {
      userId,
      ...input
    });

    assert.equal(result.status, 400);
  }
});