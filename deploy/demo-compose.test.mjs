import { checkBeforeUp } from './demo-preflight.mjs';
import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
const env = Object.fromEntries([
  'POSTGRES_PASSWORD','RUNTIME_DB_PASSWORD','DATABASE_URL','JWT_SECRET','OTP_SECRET','QR_SECRET',
  'SMTP_HOST','SMTP_USER','SMTP_PASSWORD','SMTP_FROM','DEMO_HOST',
].map(key => [key, 'fixture']));
Object.assign(env, { BACKEND_PORT: '3301', IYZICO_API_KEY: 'wrong',
  DEMO_IYZICO_API_KEY: 'sandbox-fixture', DEMO_IYZICO_SECRET_KEY: 'sandbox-other',
  DEMO_IYZICO_CALLBACK_URL: 'https://demo.example.test/payment' });
function config(extra, fixtures = false) {
  return spawnSync('docker', ['compose','-p','sonlokma-demo','-f','docker-compose.yml',
    '-f','docker-compose.staging.yml','-f','docker-compose.demo.yml',...(fixtures ? ['--profile','fixtures'] : []),'config','--format','json'],
    { cwd: new URL('../', import.meta.url), encoding: 'utf8', env: {
      PATH: process.env.PATH, SystemRoot: process.env.SystemRoot, ...env, ...extra } });
}
test('demo compose isolates storage, runtime, port and payment configuration', () => {
  const result = config({});
  assert.equal(result.status, 0, result.stderr);
  const { services: s, volumes } = JSON.parse(result.stdout);
  assert.equal(volumes.postgres_data.name, 'sonlokma-demo_postgres_data');
  assert.equal(s.db.environment.POSTGRES_DB, 'sonlokma_demo');
  assert.match(s.migrate.environment.DATABASE_URL, /sonlokma:.*\/sonlokma_demo$/);
  assert.match(s.provision.command.join(' '), /-d sonlokma_demo/);
  assert.match(s.backend.environment.DATABASE_URL, /sonlokma_runtime:.*\/sonlokma_demo$/);
  assert.equal(s.backend.environment.DEMO_PROJECT, 'sonlokma-demo');
  assert.equal(s.backend.environment.DEMO_PAYMENT_ENABLED, 'false');
  assert.equal(s.backend.ports[0].published, '3301');
  assert.equal(s.backend.ports[0].host_ip, '127.0.0.1');
  for (const key of ['IYZICO_API_KEY','IYZICO_SECRET_KEY','IYZICO_CALLBACK_URL']) {
    assert.equal(s.backend.environment[key], env['DEMO_' + key]);
    assert.notEqual(config({ ['DEMO_' + key]: '' }).status, 0);
  }
});

test('database and both writers must wait for a successful isolated preflight', () => {
  const { services, volumes } = JSON.parse(config({}).stdout);
  for (const key of ['db', 'migrate', 'provision']) {
    assert.equal(services[key].depends_on?.preflight?.condition, 'service_completed_successfully');
  }
  assert.equal(services.preflight.network_mode, 'none');
  assert.equal(services.db.volumes[0].source, 'postgres_data');
  assert.equal(volumes.postgres_data.external ?? false, false);
});

test('host preflight accepts the merged demo configuration including seed', () => {
  const password = 'a'.repeat(40);
  const result = config({ POSTGRES_PASSWORD: password, RUNTIME_DB_PASSWORD: 'b'.repeat(40),
    DATABASE_URL: 'postgresql://sonlokma:' + password + '@db:5432/sonlokma_demo' }, true);
  assert.equal(result.status, 0);
  checkBeforeUp(JSON.parse(result.stdout), null);
});
