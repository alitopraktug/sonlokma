import test from 'node:test';
import assert from 'node:assert/strict';
import { checkBeforeUp } from './demo-preflight.mjs';

const volume = 'sonlokma-demo_postgres_data';
const url = 'postgresql://sonlokma:' + 'a'.repeat(40) + '@db:5432/sonlokma_demo';
const config = {
  name: 'sonlokma-demo', volumes: { postgres_data: { name: volume } },
  services: {
    db: { volumes: [{ type: 'volume', source: 'postgres_data', target: '/var/lib/postgresql/data' }],
      environment: { POSTGRES_DB: 'sonlokma_demo' } },
    migrate: { environment: { DATABASE_URL: url } },
    provision: { command: ['exec psql -X -h db -U sonlokma -d sonlokma_demo -f /runtime.sql'] },
    backend: { environment: { DATABASE_URL: url.replace('sonlokma:', 'sonlokma_runtime:') } },
    seed: { environment: { DATABASE_URL: url } },
    preflight: { environment: { DEMO_DATABASE_URL: url } }
  }
};
for (const name of ['migrate', 'provision', 'db']) {
  config.services[name].depends_on = { preflight: { condition: 'service_completed_successfully' } };
}
test('unsafe Compose inputs never reach startup or database writes', () => {
  for (const change of [
    c => { c.name = 'production'; },
    c => { c.volumes.postgres_data.external = true; },
    c => { c.volumes.postgres_data.name = 'prod'; },
    c => { c.services.db.environment.POSTGRES_DB = 'live'; },
    c => { c.services.migrate.environment.DATABASE_URL = url.replace('@db', '@outside'); },
    c => { delete c.services.provision.depends_on; }
  ]) {
    const copy = structuredClone(config);
    change(copy);
    let writes = 0;
    assert.throws(() => { checkBeforeUp(copy, null); writes++; });
    assert.equal(writes, 0);
  }
});
test('accept fresh storage and reject unrelated existing volumes', () => {
  checkBeforeUp(config, null);
  assert.throws(() => checkBeforeUp(config, { Labels: {} }));
});
