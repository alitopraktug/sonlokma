import assert from 'node:assert/strict';
import test from 'node:test';
import { validateProduction } from '../src/production.js';

const valid = {
  DATABASE_URL: 'postgresql://db/app',
  JWT_SECRET: 'jwt-0123456789abcdef0123456789abcdef',
  QR_SECRET: 'qr-0123456789abcdef0123456789abcdef',
  OTP_SECRET: 'otp-0123456789abcdef0123456789abcdef'
};

test('production accepts independent secrets', () => validateProduction(valid));
for (const key of ['JWT_SECRET', 'OTP_SECRET', 'QR_SECRET']) {
  test(key + ' rejects weak or absent material without disclosure', () => {
    for (const value of [undefined, '', ' '.repeat(40), 'short', 'a'.repeat(64), 'changeme'.repeat(6)]) {
      assert.throws(() => validateProduction({ ...valid, [key]: value }),
        error => error.message.startsWith(key) && (!value || !error.message.includes(value)));
    }
  });
  for (const other of ['JWT_SECRET', 'OTP_SECRET', 'QR_SECRET']) {
    if (key === other) continue;
    test(key + ' rejects reuse of ' + other, () => {
      assert.throws(() => validateProduction({ ...valid, [key]: ' ' + valid[other] + ' ' }));
    });
  }
}
