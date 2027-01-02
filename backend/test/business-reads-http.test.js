import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import express from 'express';
import { createSummaryRouter } from '../src/modules/payments/summary-routes.js';

test('business reads enforce authentication, role and strict query validation before SQL', async t => {
  const id = randomUUID();
  let role;
  let calls = 0;
  let rows = [];
  let failure = false;
  const db = { $queryRaw: async (_, ...params) => {
    calls++;
    assert.ok(params.some(value => value?.values?.includes(id)));
    if (failure) throw new Error('database unavailable');
    return rows;
  } };
  const app = express();
  app.use('/business', createSummaryRouter(db, (req, res, next) => {
    if (!role) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Unauthorized' });
    req.user = { id, role };
    next();
  }));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const get = path => fetch('http://127.0.0.1:' + server.address().port + '/business/' + path);

  for (const path of ['orders', 'suspended']) assert.equal((await get(path)).status, 401);
  for (const deniedRole of ['CUSTOMER', 'ADMIN']) {
    role = deniedRole;
    for (const path of ['orders', 'suspended']) assert.equal((await get(path)).status, 403);
  }
  role = 'BUSINESS';
  for (const path of ['orders?limit=0', 'orders?limit=101', 'orders?limit=1&limit=2',
    'orders?cursor=invalid', 'orders?businessId=' + id, 'suspended?ownerId=' + id]) {
    assert.equal((await get(path)).status, 400);
  }
  assert.equal(calls, 0);

  for (const path of ['orders', 'suspended']) {
    const res = await get(path);
    assert.equal(res.status, 403);
    assert.equal(res.headers.get('cache-control'), 'no-store');
    assert.equal((await res.json()).code, 'FORBIDDEN');
  }
  rows = [{ id: null }];
  assert.deepEqual(await (await get('orders')).json(), { items: [], nextCursor: null });
  rows = [{ total: 0, available: 0, claimed: 0 }];
  assert.deepEqual(await (await get('suspended')).json(), rows[0]);
  failure = true;
  for (const path of ['orders', 'suspended']) {
    const res = await get(path);
    assert.equal(res.status, 503);
    assert.equal((await res.json()).code, 'SERVICE_UNAVAILABLE');
  }
});
