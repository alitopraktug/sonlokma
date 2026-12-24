import assert from 'node:assert/strict';
import { test } from 'node:test';
import { once } from 'node:events';
import express from 'express';
import { createOtpRouter } from '../src/modules/auth/otp-routes.js';
import { createSmsConfig, deliverSms, SmsDeliveryError, smsTimeoutMs } from '../src/modules/auth/sms-delivery.js';

test('SMS config fails closed in production; development console cannot leak into production', () => {
  assert.equal(createSmsConfig({ NODE_ENV: 'production' }), null);
  assert.equal(createSmsConfig({ NODE_ENV: 'production', SMS_PROVIDER: 'console' }), null);
  assert.equal(createSmsConfig({ NODE_ENV: 'production', SMS_PROVIDER: 'unknown' }), null);
  assert.equal(createSmsConfig({ NODE_ENV: 'production', SMS_PROVIDER: 'constructor' }), null);
  assert.equal(createSmsConfig({ NODE_ENV: 'development', SMS_TIMEOUT_MS: '60000' }), null);
  assert.equal(typeof createSmsConfig({ NODE_ENV: 'development' }).sendSms, 'function');
  assert.equal(smsTimeoutMs(''), 5000);
  assert.equal(smsTimeoutMs('100'), 100);
  assert.equal(smsTimeoutMs('NaN'), null);
});

test('SMS provider factory can validate configuration and supply an adapter', async () => {
  const calls = [];
  const providers = { sample: env => env.SAMPLE_KEY
    ? (phone, code, { signal }) => calls.push({ phone, code, signal }) : null };
  const env = { NODE_ENV: 'production', SMS_PROVIDER: 'sample', SMS_TIMEOUT_MS: '100' };
  assert.equal(createSmsConfig(env, providers), null);
  const config = createSmsConfig({ ...env, SAMPLE_KEY: 'synthetic' }, providers);
  await deliverSms(config.sendSms, '+12025550123', '123456', config.timeoutMs);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].signal.aborted, false);
});

test('SMS rejection and network errors retain only a safe classification', async () => {
  await assert.rejects(deliverSms(() => { throw new SmsDeliveryError('REJECTED'); }, 'p', 'c'), {
    name: 'SmsDeliveryError', kind: 'REJECTED', message: 'SMS delivery failed'
  });
  await assert.rejects(deliverSms(() => { throw new Error('secret and OTP'); }, 'p', 'c'), {
    kind: 'UNKNOWN', message: 'SMS delivery failed'
  });
});

test('SMS timeout aborts slow provider without leaking payload', async () => {
  let signal;
  await assert.rejects(deliverSms((_phone, _code, options) => {
    signal = options.signal;
    return new Promise(() => {});
  }, '+12025550123', '555555', 10), { kind: 'TIMEOUT', message: 'SMS delivery failed' });
  assert.equal(signal.aborted, true);
});

test('production OTP route returns contract-shaped 503 without a provider', async t => {
  const keys = ['NODE_ENV', 'SMS_PROVIDER', 'OTP_SECRET', 'JWT_SECRET',
    'REVIEW_PHONE', 'REVIEW_OTP', 'REVIEW_USER_ID'];
  const before = Object.fromEntries(keys.map(key => [key, process.env[key]]));
  delete process.env.REVIEW_PHONE;
  delete process.env.REVIEW_OTP;
  delete process.env.REVIEW_USER_ID;
  process.env.NODE_ENV = 'production';
  process.env.SMS_PROVIDER = 'console';
  process.env.OTP_SECRET = 'a'.repeat(32);
  process.env.JWT_SECRET = 'b'.repeat(32);
  const app = express();
  app.use('/otp', createOtpRouter());
  const server = app.listen(0, '127.0.0.1');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    for (const key of keys) {
      if (before[key] === undefined) delete process.env[key];
      else process.env[key] = before[key];
    }
  });
  await once(server, 'listening');
  for (const [path, body] of [
    ['send', { phone: '+12025550123' }],
    ['verify', { phone: '+12025550123', code: '123456' }]
  ]) {
    const response = await fetch('http://127.0.0.1:' + server.address().port + '/otp/' + path, {
      method: 'POST', headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    });
    assert.equal(response.status, 503);
    assert.deepEqual(await response.json(), { code: 'SERVICE_UNAVAILABLE', message: 'SMS hizmeti hazır değil.' });
  }
});
