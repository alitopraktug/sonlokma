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


test('production email opt-in requires valid SMTP, never console', () => {
  const smtp = { ...valid, NODE_ENV: 'production', EMAIL_LOGIN_ENABLED: 'true',
    EMAIL_OTP_PROVIDER: 'smtp', SMTP_HOST: 'smtp.example.invalid', SMTP_PORT: '587',
    SMTP_USER: 'example', SMTP_PASSWORD: 'test-only', SMTP_FROM: 'sender@example.invalid' };
  assert.doesNotThrow(() => validateProduction(smtp));
  assert.throws(() => validateProduction({ ...valid, EMAIL_LOGIN_ENABLED: 'true' }), /SMTP/);
  assert.throws(() => validateProduction({ ...smtp, EMAIL_OTP_PROVIDER: 'console' }), /SMTP/);
  assert.throws(() => validateProduction({ ...valid, EMAIL_LOGIN_ENABLED: 'yes' }), /EMAIL_LOGIN_ENABLED/);
});
