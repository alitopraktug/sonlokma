import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createSession } from './session.mjs';

test('OTP never sets a role and revoked sessions cannot decide again', async () => {
  const calls = [];
  const responses = [204, 200, 200, 200, 409, 403];
  const api = createSession(async (path, opts) => {
    calls.push([path, opts]);
    const status = responses.shift();
    return { status, ok: status < 300, json: async () => ({
      user: { role: 'ADMIN', phoneVerified: true }, accessToken: 'test'
    }) };
  });
  await api.send('phone');
  await api.verify('phone', 'code');
  assert.deepEqual(JSON.parse(calls[1][1].body), { phone: 'phone', code: 'code' });
  await api.list('a+b');
  assert.equal(calls[2][0], '/api/v1/admin/businesses/pending?cursor=a%2Bb');
  assert.equal(calls[2][1].headers.Authorization, 'Bearer test');
  const id = 'a'.repeat(36);
  await api.decide(id, 'APPROVED');
  assert.equal(JSON.parse(calls[3][1].body).decision, 'APPROVED');
  await assert.rejects(api.decide(id, 'REJECTED'), /409/);
  await assert.rejects(api.list(), /403/);
  await assert.rejects(api.list(), /401/);
  assert.equal(calls.length, 6);
});

test('non-admin, logout and delayed responses cannot unlock the queue', async () => {
  const api = createSession(async () => Response.json({
    user: { role: 'CUSTOMER', phoneVerified: true }, accessToken: 'test'
  }));
  await assert.rejects(api.verify('phone', 'code'), /403/);
  await assert.rejects(api.list(), /401/);
  const late = api.verify('phone', 'code');
  api.clear();
  await assert.rejects(late, /401/);
});

test('email OTP binds an administrator session to the verified login address', async () => {
  const calls = [];
  let loginEmail = 'demo@example.test';
  const api = createSession(async (_path, options) => {
    calls.push(JSON.parse(options.body));
    return Response.json({ user: { role: 'ADMIN', loginEmail }, accessToken: 'test' });
  });
  await api.send('Demo@example.test');
  await api.verify('Demo@example.test', '000000');
  assert.deepEqual(calls, [{ email: loginEmail }, { email: loginEmail, code: '000000' }]);
  loginEmail = 'other@example.test';
  await assert.rejects(api.verify('demo@example.test', '000000'), /403/);
  await assert.rejects(api.list(), /401/);
});
