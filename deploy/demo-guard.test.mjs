import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';

const fixture = {
  APP_ENV: 'demo', DEMO_PROJECT: 'sonlokma-demo', DEMO_PORT: '3301',
  DEMO_HOST: 'demo.example.test', IYZICO_API_KEY: 'sandbox-fixture',
  IYZICO_SECRET_KEY: 'sandbox-other', IYZICO_CALLBACK_URL: 'https://demo.example.test/payment',
  SMTP_HOST: 'smtp.example.test', SMTP_FROM: 'demo@example.test', SMTP_USER: 'test',
  SMTP_PASSWORD: 'test', SMTP_PORT: '587',
};
function guard(overrides) {
  return spawnSync(process.execPath, ['--import', './demo-guard.mjs', '-e', ''], {
    cwd: import.meta.dirname, env: { ...fixture, ...overrides },
  }).status;
}
test('accepts isolated sandbox and SMTP configuration', () => assert.equal(guard({}), 0));
test('rejects unsafe overrides before server startup', () => {
  for (const override of [
    { APP_ENV: 'production' }, { DEMO_PROJECT: 'sonlokma-production' },
    { DEMO_PORT: '3000' }, { IYZICO_API_KEY: 'live' }, { IYZICO_SECRET_KEY: '' },
    { IYZICO_CALLBACK_URL: 'https://demo.example.test.evil/payment' },
    { SMTP_PORT: '25' }, { SMTP_FROM: 'invalid' },
  ]) assert.equal(guard(override), 1);
});
