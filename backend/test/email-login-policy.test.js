import { test } from 'node:test';
import assert from 'node:assert/strict';
import { demoEmailEnabled, emailLoginEnabled, hasVerifiedIdentity, verifiedIdentityFilter } from '../src/modules/auth/identity-policy.js';
import { bankTransferEnabled } from '../src/modules/orders/order-service.js';

const live = { NODE_ENV: 'production', APP_ENV: 'production', EMAIL_LOGIN_ENABLED: 'true' };
const emailOnly = { phoneVerified: false, loginEmail: 'customer@example.invalid' };

test('production email access requires explicit flag; demo remains supported', () => {
  for (const env of [{}, { NODE_ENV: 'production' }, { ...live, EMAIL_LOGIN_ENABLED: 'false' },
    { NODE_ENV: 'development', EMAIL_LOGIN_ENABLED: 'true' }]) {
    assert.equal(emailLoginEnabled(env), false);
    assert.equal(hasVerifiedIdentity(emailOnly, env), false);
    assert.deepEqual(verifiedIdentityFilter(env), { phoneVerified: true });
  }
  assert.equal(emailLoginEnabled({ APP_ENV: 'demo' }), true);
  assert.equal(hasVerifiedIdentity(emailOnly, live), true);
  assert.deepEqual(verifiedIdentityFilter(live), { OR: [{ phoneVerified: true }, { loginEmail: { not: null } }] });
  assert.equal(hasVerifiedIdentity({ email: 'profile@example.invalid', contactPhone: '+905321234567' }, live), false);
  assert.equal(hasVerifiedIdentity({ phoneVerified: true }, {}), true);
});

test('production email login never enables demo bank transfer', () => {
  const env = { ...live, DEMO_BANK_TRANSFER_ENABLED: 'true' };
  assert.equal(demoEmailEnabled(env), false);
  assert.equal(bankTransferEnabled(env), false);
});
