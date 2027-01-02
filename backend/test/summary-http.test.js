import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import express from 'express';
import { createSummaryRouter } from '../src/modules/payments/summary-routes.js';

test('summary uses only the authenticated business and a single closed day', async t => {
  const id = randomUUID();
  let role;
  let rows = [];
  const db = { $queryRaw: async (_, ...params) => {
    assert.ok(params.some(value => value?.values?.includes(id)));
    return rows;
  } };
  const app = express();
  app.use('/business', createSummaryRouter(db, (req, res, next) => {
    if (!role) return res.sendStatus(401);
    req.user = { id, role };
    next();
  }));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const get = (date = '2026-01-01') =>
    fetch('http://127.0.0.1:' + server.address().port + '/business/daily-summary?date=' + date);
  assert.equal((await get()).status, 401);
  role = 'CUSTOMER';
  assert.equal((await get()).status, 403);
  role = 'BUSINESS';
  assert.equal((await get('2026-02-30')).status, 400);
  assert.equal((await get('2026-01-01&ownerId=' + id)).status, 400);
  assert.equal((await get()).status, 403);
  rows = [{ notClosed: true }];
  assert.equal((await get()).status, 400);
  rows = [{ sold: 3, delivered: 2, claimed: 1, carriedForward: 0 }];
  assert.deepEqual(await (await get()).json(), { date: '2026-01-01', ...rows[0] });
});
