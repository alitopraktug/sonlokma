import { test } from 'node:test';
import assert from 'node:assert/strict';
import { provisionReviewAccount, readReviewProvisionConfig } from '../src/demo/review-account.js';

const settings = () => ({
  APP_ENV: 'demo', REVIEW_PROVISION_CONFIRM: 'sonlokma_demo',
  DATABASE_URL: 'postgresql://example:example@db:5432/sonlokma_demo',
  REVIEW_EMAIL: 'Review@Example.invalid', DEMO_CUSTOMER_EMAIL: 'demo@example.invalid'
});

test('review creation requires an isolated demo database, confirmation and separate email', () => {
  for (const patch of [
    { APP_ENV: 'production' }, { REVIEW_PROVISION_CONFIRM: '' },
    { DATABASE_URL: 'invalid' }, { DATABASE_URL: 'postgresql://db/sonlokma' },
    { DATABASE_URL: 'https://db/sonlokma_demo' }, { REVIEW_EMAIL: 'invalid' },
    { DEMO_CUSTOMER_EMAIL: '' }, { DEMO_CUSTOMER_EMAIL: ' review@example.invalid ' }
  ]) assert.throws(() => readReviewProvisionConfig({ ...settings(), ...patch }));
  const config = readReviewProvisionConfig(settings());
  assert.equal(config.email, 'review@example.invalid');
  assert.match(config.id, /^[a-f0-9-]{36}$/);
  assert.deepEqual(readReviewProvisionConfig({ ...settings(), REVIEW_EMAIL: ' review@example.invalid ' }), config);
});

test('provisioning is repeatable and never updates an existing account', async () => {
  let stored;
  let calls = 0;
  const db = { user: { upsert: async args => {
    calls++;
    assert.deepEqual(args.update, {});
    assert.equal(args.where.id, args.create.id);
    assert.equal(args.create.role, 'CUSTOMER');
    assert.equal(args.create.loginEmail, 'review@example.invalid');
    assert.equal('phoneVerified' in args.create, false);
    stored ??= { ...args.create, phone: null, phoneVerified: false, deletedAt: null };
    return stored;
  } } };
  const first = await provisionReviewAccount(db, settings());
  assert.equal(await provisionReviewAccount(db, settings()), first);
  assert.equal(calls, 2);
  await assert.rejects(provisionReviewAccount(db, { ...settings(), APP_ENV: 'production' }));
  assert.equal(calls, 2);
});

test('provisioning rejects collisions, elevated roles, deleted accounts and phone identities', async () => {
  const { id, email } = readReviewProvisionConfig(settings());
  const existing = { id, loginEmail: email, role: 'CUSTOMER', deletedAt: null, phone: null, phoneVerified: false };
  for (const patch of [
    { role: 'ADMIN' }, { role: 'BUSINESS' }, { loginEmail: 'other@example.invalid' },
    { deletedAt: new Date() }, { phone: '+12025550123' }, { phoneVerified: true }
  ]) {
    const db = { user: { upsert: async args => {
      assert.deepEqual(args.update, {});
      return { ...existing, ...patch };
    } } };
    await assert.rejects(provisionReviewAccount(db, settings()), /conflicts/);
  }
  const db = { user: { upsert: async () => { throw new Error('unique identity collision'); } } };
  await assert.rejects(provisionReviewAccount(db, settings()), /unique identity collision/);
});
