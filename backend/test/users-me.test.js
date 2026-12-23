import assert from 'node:assert/strict';
import { once } from 'node:events';
import { test } from 'node:test';
import express from 'express';
import { createUsersRouter, impactFor } from '../src/modules/users/users-routes.js';

function fakeDb({ user, orders = [], active = true }) {
  const calls = [];
  const db = {
    calls,
    user: {
      findFirst: async () => user,
      update: async args => (calls.push(['user.update', args]), args.select ? { id: 'u1', ...args.data } : args)
    },
    order: { findMany: async ({ where }) => (calls.push(['order.findMany', where]), orders) },
    refreshSession: { deleteMany: async args => (calls.push(['refreshSession.deleteMany', args]), args) },
    pushDevice: { deleteMany: async args => (calls.push(['pushDevice.deleteMany', args]), args) },
    $queryRaw: async strings => (calls.push(['lock', strings.join('?').includes('FOR UPDATE') ? 'update' : 'share']),
      active ? [{ id: 'u1' }] : []),
    $transaction: async fn => (calls.push(['tx']), fn(db))
  };
  return db;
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

test('impact: paketler teslim alınmış alımlardan, tasarruf yalnız sipariş anı fiyatı kayıtlı satın almalardan', async () => {
  const db = fakeDb({ orders: [
    { type: 'PURCHASE', quantity: 2, totalPrice: 9000, originalUnitPrice: 15000 },
    { type: 'PURCHASE', quantity: 1, totalPrice: 5000, originalUnitPrice: null }, // eski sipariş
    { type: 'CLAIM', quantity: 1, totalPrice: 0, originalUnitPrice: null }
  ] });
  assert.deepEqual(await impactFor(db, 'u1'), { packagesSaved: 4, moneySaved: 21000 });
  const where = db.calls[0][1];
  assert.equal(where.status, 'PICKED_UP');
  assert.deepEqual(where.type.in, ['PURCHASE', 'CLAIM']);
});

test('GET /users/me: token yoksa 401, varsa kullanıcı ve impact', async t => {
  const db = fakeDb({ user: { id: 'u1', phone: '+905321112233', phoneVerified: true, contactPhone: null, name: 'Ayşe', email: null, role: 'CUSTOMER' } });
  const s = await serve(db);
  t.after(s.close);
  assert.equal((await fetch(s.base)).status, 401);
  const res = await fetch(s.base, { headers: { Authorization: 'Bearer ok' } });
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.name, 'Ayşe');
  assert.equal(body.phoneVerified, true);
  assert.equal(body.contactPhone, null);
  assert.deepEqual(body.impact, { packagesSaved: 0, moneySaved: 0 });
});

test('DELETE /users/me: kullanıcı kilitlenir, anonimleştirilir, oturum ve cihazlar aynı işlemde silinir', async t => {
  const db = fakeDb({ user: { id: 'u1' } });
  const s = await serve(db);
  t.after(s.close);
  assert.equal((await fetch(s.base, { method: 'DELETE' })).status, 401);
  const res = await fetch(s.base, { method: 'DELETE', headers: { Authorization: 'Bearer ok' } });
  assert.equal(res.status, 204);
  assert.deepEqual(db.calls.map(c => c[0] === 'lock' ? 'lock:' + c[1] : c[0]),
    ['tx', 'lock:update', 'refreshSession.deleteMany', 'pushDevice.deleteMany', 'user.update']);
  const update = db.calls.find(c => c[0] === 'user.update')[1];
  assert.equal(update.where.id, 'u1');
  assert.ok(update.data.deletedAt instanceof Date);
  assert.equal(update.data.phone, null);
  assert.equal(update.data.contactPhone, null);
  assert.equal(update.data.name, null);
  assert.equal(update.data.email, null);
});

test('DELETE /users/me: kilit alındığında hesap zaten silinmişse hiçbir şey yapılmaz', async t => {
  const db = fakeDb({ user: { id: 'u1' }, active: false });
  const s = await serve(db);
  t.after(s.close);
  const res = await fetch(s.base, { method: 'DELETE', headers: { Authorization: 'Bearer ok' } });
  assert.equal(res.status, 401);
  assert.ok(!db.calls.some(c => c[0].endsWith('deleteMany') || c[0] === 'user.update'));
});

test('PATCH /users/me: satırı baştan FOR UPDATE ile kilitler', async t => {
  const db = fakeDb({ user: { id: 'u1' } });
  const s = await serve(db);
  t.after(s.close);
  const res = await fetch(s.base, { method: 'PATCH', body: JSON.stringify({ name: 'X' }),
    headers: { Authorization: 'Bearer ok', 'Content-Type': 'application/json' } });
  assert.equal(res.status, 200);
  assert.deepEqual(db.calls.find(c => c[0] === 'lock'), ['lock', 'update']);
});

test('PATCH /users/me: silinmekte olan hesapta güncelleme yapılmaz', async t => {
  const db = fakeDb({ user: { id: 'u1' }, active: false });
  const s = await serve(db);
  t.after(s.close);
  const res = await fetch(s.base, { method: 'PATCH', body: JSON.stringify({ name: 'X' }),
    headers: { Authorization: 'Bearer ok', 'Content-Type': 'application/json' } });
  assert.equal(res.status, 401);
  assert.ok(!db.calls.some(c => c[0] === 'user.update'));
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


test('PATCH /users/me accepts only canonical unverified contact phone', async t => {
  const db = fakeDb({ user: { id: 'u1' } });
  const s = await serve(db);
  t.after(s.close);
  const patch = body => fetch(s.base, { method: 'PATCH', body: JSON.stringify(body),
    headers: { Authorization: 'Bearer ok', 'Content-Type': 'application/json' } });
  const response = await patch({ contactPhone: '+905321234567' });
  assert.equal(response.status, 200);
  assert.equal((await response.json()).contactPhone, '+905321234567');
  assert.deepEqual(db.calls.find(c => c[0] === 'user.update')[1].data, { contactPhone: '+905321234567' });
  for (const contactPhone of [null, '', '05321234567', '+904321234567', '+9053212345678', 5321234567]) {
    assert.equal((await patch({ contactPhone })).status, 400);
  }
  assert.equal((await patch({ contactPhone: '+905321234567', phoneVerified: true })).status, 400);
  assert.equal(db.calls.filter(c => c[0] === 'user.update').length, 1);
});
