import assert from 'node:assert/strict';
import { test } from 'node:test';
import { setupQrHttp } from './qr-http-fixture.js';

const integration =
  process.env.NODE_ENV === 'test' &&
  Boolean(process.env.DATABASE_URL);

test('QR endpoints through HTTP and PostgreSQL',
  { skip: !integration }, async t => {
    let now = Date.now();
    const { db, makeOrder, get, verify, error, sign, ownerId,
      customerToken, ownerToken, adminToken, strangerToken } = await setupQrHttp(t, () => now);

    const order = await makeOrder();

    await t.test('GET rejects missing and invalid sessions', async () => {
      await error(await get(order.id, null), 401, 'UNAUTHORIZED');
      await error(await get(order.id, 'invalid'), 401, 'UNAUTHORIZED');
    });

    await t.test('GET protects order ownership', async () => {
      await error(await get(order.id, strangerToken), 404, 'NOT_FOUND');
      await error(await get('invalid'), 404, 'NOT_FOUND');
    });

    await t.test('GET rejects unpaid orders', async () => {
      const unpaid = await makeOrder('PENDING_PAYMENT');
      await error(await get(unpaid.id), 409, 'QR_INVALID');
    });

    let ticket;

    await t.test('GET returns valid QR ticket', async () => {
      const response = await get(order.id);
      assert.equal(response.status, 200);
      assert.equal(response.headers.get('cache-control'), 'no-store');

      ticket = await response.json();

      assert.match(ticket.token, /^[A-Za-z0-9_-]{43}$/);
      assert.match(ticket.shortCode, /^[A-HJ-NP-Z2-9]{6}$/);
      assert.equal(Date.parse(ticket.expiresAt), now + 120000);
    });

    await t.test('POST rejects unauthenticated requests', async () => {
      await error(
        await verify({ token: ticket.token }, null),
        401, 'UNAUTHORIZED'
      );
    });

    await t.test('POST rejects an expired signed business session', async () => {
      const expired = await sign(ownerId, Math.floor(Date.now() / 1000) - 60);
      await error(await verify({ token: ticket.token }, expired), 401, 'UNAUTHORIZED');
    });

    await t.test('POST rejects CUSTOMER and ADMIN roles', async () => {
      for (const access of [customerToken, adminToken]) {
        await error(
          await verify({ token: ticket.token }, access),
          403, 'FORBIDDEN'
        );
      }
    });

    await t.test('POST rejects another business', async () => {
      await error(
        await verify({ token: ticket.token }, strangerToken),
        400, 'QR_INVALID'
      );
    });

    await t.test('POST requires exactly one credential', async () => {
      await error(await verify({}), 400, 'QR_INVALID');

      await error(await verify({
        token: ticket.token,
        shortCode: ticket.shortCode
      }), 400, 'QR_INVALID');
    });

    await t.test('an existing JWT loses pickup access when verification is revoked', async () => {
      const where = { id: ownerId };
      await db.user.update({ where, data: { phoneVerified: false } });
      try {
        await error(await verify({ token: ticket.token }, ownerToken), 401, 'UNAUTHORIZED');
      } finally {
        await db.user.update({ where, data: { phoneVerified: true } });
      }
    });

    await t.test('POST completes pickup with short code', async () => {
      const response = await verify({
        shortCode: ticket.shortCode
      });

      assert.equal(response.status, 200);

      const result = await response.json();

      assert.equal(result.id, order.id);
      assert.equal(result.status, 'PICKED_UP');

      const stored = await db.order.findUnique({
        where: { id: order.id }
      });

      assert.equal(stored.status, 'PICKED_UP');
      assert.ok(stored.pickedUpAt);
    });

    await t.test('production email-only owners can verify pickup only while login is enabled', async () => {
      const keys = ['APP_ENV', 'NODE_ENV', 'EMAIL_LOGIN_ENABLED'];
      const original = keys.map(key => [key, process.env[key]]);
      const where = { id: ownerId };
      const owner = await db.user.findUnique({ where, select: { phoneVerified: true, loginEmail: true } });
      try {
        process.env.APP_ENV = 'production';
        process.env.NODE_ENV = 'production';
        process.env.EMAIL_LOGIN_ENABLED = 'false';
        await db.user.update({ where, data: {
          phoneVerified: false, loginEmail: ownerId + '@example.test'
        } });
        const emailOrder = await makeOrder();
        const response = await get(emailOrder.id);
        assert.equal(response.status, 200);
        const { token } = await response.json();
        await error(await verify({ token }), 401, 'UNAUTHORIZED');

        process.env.EMAIL_LOGIN_ENABLED = 'true';
        const delivered = await verify({ token });
        assert.equal(delivered.status, 200);
        assert.equal((await delivered.json()).status, 'PICKED_UP');
      } finally {
        for (const [key, value] of original) {
          if (value === undefined) delete process.env[key];
          else process.env[key] = value;
        }
        await db.user.update({ where, data: owner });
      }
    });

    await t.test('POST rejects reused ticket', async () => {
      await error(
        await verify({ token: ticket.token }),
        409, 'QR_ALREADY_USED'
      );
    });

    await t.test('GET rejects delivered order', async () => {
      await error(
        await get(order.id),
        409, 'QR_ALREADY_USED'
      );
    });

    await t.test('POST rejects expired ticket', async () => {
      const second = await makeOrder();
      const response = await get(second.id);
      assert.equal(response.status, 200);
      const expired = await response.json();

      now += 121000;

      await error(
        await verify({ token: expired.token }),
        409, 'QR_EXPIRED'
      );
    });

    await t.test('POST supports valid camera token', async () => {
      const third = await makeOrder();
      const response = await get(third.id);
      assert.equal(response.status, 200);
      const fresh = await response.json();

      const delivered = await verify({ token: fresh.token });
      assert.equal(delivered.status, 200);
      assert.equal((await delivered.json()).status, 'PICKED_UP');
      await error(await verify({ shortCode: fresh.shortCode }), 409, 'QR_ALREADY_USED');
      await error(await verify({ token: fresh.token }), 409, 'QR_ALREADY_USED');
    });

    await t.test('POST enforces HTTP 429 rate limit', async () => {
      now += 61000;

      for (let i = 0; i < 10; i++) {
        await error(
          await verify({ shortCode: 'INVALID' }),
          400, 'QR_INVALID'
        );
      }

      await error(
        await verify({ shortCode: 'INVALID' }),
        429, 'RATE_LIMITED'
      );

      now += 61000;

      await error(
        await verify({ shortCode: 'INVALID' }),
        400, 'QR_INVALID'
      );
    });
  });
