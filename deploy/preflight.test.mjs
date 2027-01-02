import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { validate } from './preflight.mjs';

const valid = { PRODUCTION_HOST: 'api.company.com', BACKEND_PORT: '3100' };
for (const k of ['POSTGRES_PASSWORD', 'RUNTIME_DB_PASSWORD', 'JWT_SECRET', 'OTP_SECRET', 'QR_SECRET']) {
  valid[k] = randomBytes(32).toString('hex');
}
test('accepts separated configuration', () => assert.ok(validate(valid)));
test('rejects missing values', () => {
  for (const k of Object.keys(valid)) assert.equal(validate({ ...valid, [k]: '' }), false);
});
test('rejects unsafe overrides', () => {
  for (const change of [
    { APP_ENV: 'demo' }, { DEMO_BANK_TRANSFER_ENABLED: 'true' }, { DEMO_PAYMENT_ENABLED: 'true' }, { EMAIL_OTP_PROVIDER: 'smtp' },
    { JWT_SECRET: valid.QR_SECRET }, { RUNTIME_DB_PASSWORD: valid.POSTGRES_PASSWORD },
    { OTP_SECRET: 'a'.repeat(64) }, { BACKEND_PORT: '65536' }, { BACKEND_PORT: '80' },
    { STAGING_HOST: valid.PRODUCTION_HOST }, { PRODUCTION_HOST: 'https://foo.com/x' },
    { PRODUCTION_HOST: '127.0.0.1' }, { REVIEW_PHONE: 'fixture' }, { IYZICO_API_KEY: 'fixture' },
  ]) assert.equal(validate({ ...valid, ...change }), false);
});
