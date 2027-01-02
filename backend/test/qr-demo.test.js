import assert from 'node:assert/strict';
import { test } from 'node:test';
import { verifyQrTicket } from '../src/modules/qr/qr-verification.js';

test('only demo enables loginEmail and business approval is still mandatory', async t => {
  const saved = process.env;
  t.after(() => { process.env = saved; });
  for (const mode of ['production', 'demo']) {
    process.env = { ...saved, APP_ENV: mode };
    let checked = false;
    const db = {
      $transaction: fn => fn(db),
      $queryRaw: async (sql, id, enabled) => {
        assert.equal(enabled, mode === 'demo');
        assert.match(sql.join(' '), /loginEmail/);
        return enabled ? [{ id }] : [];
      },
      business: { count: async ({ where }) => {
        checked = true;
        assert.deepEqual(where, { ownerId: 'owner', status: 'APPROVED' });
        return 0;
      } }
    };
    const result = await verifyQrTicket(db, { userId: 'owner', token: 'unused' }, { secret: 'x'.repeat(32) });
    assert.equal(result.status, 403);
    assert.equal(checked, mode === 'demo');
  }
});
