import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { createApplicationRouter } from '../src/modules/business/application-routes.js';

test('application validates input and always uses the authenticated owner and pending state', async t => {
  const id = randomUUID();
  const input = { name: ' Cafe ', category: 'CAFE', lat: 37, lng: 35,
    neighborhoodId: randomUUID(), address: 'Adres' };
  const rows = [];
  let owner = true;
  let area = true;
  const tx = {
    $queryRaw: async sql => {
      const isOwner = sql[0].includes('"User"');
      if (!isOwner) assert.doesNotMatch(sql.join('?'), /FOR .*SHARE|FOR .*UPDATE/i);
      return (isOwner ? owner : area) ? [{ id, phoneVerified: true }] : [];
    },
    business: {
      findFirst: async ({ where }) => rows.find(row => row.ownerId === where.ownerId &&
        where.status.in.includes(row.status)),
      create: async ({ data }) => rows.push(data)
    }
  };
  const app = express();
  app.use('/business', createApplicationRouter({ $transaction: fn => fn(tx) }, (req, res, next) => {
    if (!req.headers.authorization) return res.sendStatus(401);
    req.user = { id, role: req.headers.authorization };
    next();
  }));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => server.close());
  const request = async (body, authorization = 'BUSINESS') =>
    fetch('http://127.0.0.1:' + server.address().port + '/business/apply', {
      method: 'POST', headers: { 'Content-Type': 'application/json', authorization },
      body: JSON.stringify(body)
    });
  const send = async (...args) => (await request(...args)).status;
  const checkConflict = async () => {
    const response = await request(input);
    assert.equal(response.status, 409);
    assert.deepEqual(await response.json(), {
      code: 'BUSINESS_APPLICATION_EXISTS',
      message: 'Bekleyen başvurunuz veya onaylı işletmeniz var.'
    });
  };
  assert.equal(await send(input, ''), 401);
  assert.equal(await send(input, 'CUSTOMER'), 403);
  for (const key of Object.keys(input)) assert.equal(await send({ ...input, [key]: undefined }), 400);
  for (const change of [{ name: ' ' }, { lat: 91 }, { lng: -181 }, { status: 'APPROVED' },
    { ownerId: randomUUID() }, { category: 'OTHER' }, { neighborhoodId: 'x' }]) {
    assert.equal(await send({ ...input, ...change }), 400);
  }
  owner = false;
  assert.equal(await send(input), 403);
  owner = true;
  area = false;
  assert.equal(await send(input), 400);
  area = true;
  assert.equal(await send(input), 202);
  assert.deepEqual(rows, [{ ...input, name: 'Cafe', ownerId: id, status: 'PENDING' }]);
  await checkConflict();
  rows[0].status = 'APPROVED';
  await checkConflict();
  rows[0].status = 'REJECTED';
  assert.equal(await send(input), 202);
  assert.deepEqual(rows.map(row => row.status), ['REJECTED', 'PENDING']);
});
