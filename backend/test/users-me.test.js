import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { createUsersRouter, impactFor } from '../src/modules/users/users-routes.js';

function fakeDb({ user, orders = [] }) {
  const calls = [];
  return {
    calls,
    user: {
      findFirst: async () => user,
      update: args => (calls.push(['user.update', args]), args.select ? { id: 'u1', ...args.data } : args)
    },
    order: { findMany: async ({ where }) => (calls.push(['order.findMany', where]), orders) },
    refreshSession: { deleteMany: args => (calls.push(['refreshSession.deleteMany', args]), args) },
    pushDevice: { deleteMany: args => (calls.push(['pushDevice.deleteMany', args]), args) },
    $transaction: async ops => (calls.push(['tx', ops.length]), ops)
  };
}

const auth = (req, res, next) => {
  if (req.get('Authorization') !== 'Bearer ok') return res.status(401).json({ code: 'UNAUTHORIZED' });
  req.user = { id: 'u1', role: 'CUSTOMER' };
  return next();
};

async function serve(db) {
  const app = express();
  app.use('/api/v1/users/me', createUsersRouter(db, auth));
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  const base = `http://127.0.0.1:${server.address().port}/api/v1/users/me`;
  return { base, close: () => new Promise(r => server.close(r)) };
}

test('impact yalnız teslim alınmış satın alma ve askıdan alımları sayar', async () => {
  const db = fakeDb({ orders: [
    { quantity: 2, totalPrice: 9000, package: { originalPrice: 15000 } },
    { quantity: 1, totalPrice: 0, package: { originalPrice: 12000 } }
  ] });
  const impact = await impactFor(db, 'u1');
  assert.deepEqual(impact, { packagesSaved: 3, kgSaved: 2.4, moneySaved: 33000, co2eKg: 6 });
  const where = db.calls[0][1];
  assert.equal(where.status, 'PICKED_UP');
  assert.deepEqual(where.type.in, ['PURCHASE', 'CLAIM']);
});

test('GET /users/me: token yoksa 401, varsa kullanıcı ve impact', async t => {
  const db = fakeDb({ user: { id: 'u1', phone: '+905321112233', name: 'Ayşe', email: null, role: 'CUSTOMER' } });
  const s = await serve(db);
  t.after(s.close);
  assert.equal((await fetch(s.base)).status, 401);
  const res = await fetch(s.base, { headers: { Authorization: 'Bearer ok' } });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.name, 'Ayşe');
  assert.deepEqual(body.impact, { packagesSaved: 0, kgSaved: 0, moneySaved: 0, co2eKg: 0 });
});

test('DELETE /users/me: anonimleştirir, oturum ve cihazları tek işlemde siler', async t => {
  const db = fakeDb({ user: { id: 'u1' } });
  const s = await serve(db);
  t.after(s.close);
  assert.equal((await fetch(s.base, { method: 'DELETE' })).status, 401);
  const res = await fetch(s.base, { method: 'DELETE', headers: { Authorization: 'Bearer ok' } });
  assert.equal(res.status, 204);
  const names = db.calls.map(c => c[0]);
  assert.deepEqual(names, ['refreshSession.deleteMany', 'pushDevice.deleteMany', 'user.update', 'tx']);
  const update = db.calls.find(c => c[0] === 'user.update')[1];
  assert.equal(update.where.id, 'u1');
  assert.ok(update.data.deletedAt instanceof Date);
  assert.equal(update.data.phone, null);
  assert.equal(update.data.name, null);
  assert.equal(update.data.email, null);
});

test('PATCH /users/me: ad ve e-postayı günceller, geçersiz ve fazladan alanı reddeder', async t => {
  const db = fakeDb({ user: { id: 'u1' } });
  const s = await serve(db);
  t.after(s.close);
  const patch = body => fetch(s.base, { method: 'PATCH', body: JSON.stringify(body),
    headers: { Authorization: 'Bearer ok', 'Content-Type': 'application/json' } });
  const ok = await patch({ name: ' Ayşe ', email: 'a@ornek.com' });
  assert.equal(ok.status, 200);
  assert.equal((await ok.json()).name, 'Ayşe');
  assert.equal((await patch({ email: 'gecersiz' })).status, 400);
  assert.equal((await patch({ role: 'ADMIN' })).status, 400);
});
