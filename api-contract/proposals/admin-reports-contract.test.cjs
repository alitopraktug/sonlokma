// Executable acceptance vectors for the proposal. No production handler.
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const proposal = readFileSync(join(__dirname, 'admin-reports-contract.yaml'), 'utf8');

function summarize(rows) {
  const start = Date.parse('2026-12-16T21:00:00Z');
  const end = Date.parse('2026-12-17T21:00:00Z');
  const inside = time => time >= start && time < end;
  const units = [...new Map(rows.filter(row => row.paid).map(row => [row.id, row])).values()];
  const created = units.filter(row => inside(row.createdAt));
  return {
    date: '2026-12-17',
    donationOrders: new Set(created.map(row => row.donationOrderId)).size,
    donatedMeals: created.length,
    claimedMeals: units.filter(row => inside(row.claimedAt)).length
  };
}

const midnight = Date.parse('2026-12-16T21:00:00Z');
const first = { id: 1, donationOrderId: 1, paid: true, createdAt: midnight };

test('anonymous daily summary exposes only the proposed counters', () => {
  assert.ok(proposal.includes('required: [' + Object.keys(summarize([])).join(', ') + ']'));
  assert.deepEqual(proposal.match(/^  \/admin\/.+:/gm), ['  /admin/reports/donations:']);
});

test('replaying the same persisted units does not add successful donations', () => {
  const second = { ...first, id: 2 };
  const unpaid = { ...first, id: 3, donationOrderId: 2, paid: false };
  assert.deepEqual(summarize([first, second, first, second, unpaid]),
    { date: '2026-12-17', donationOrders: 1, donatedMeals: 2, claimedMeals: 0 });
});

test('creation and claim use independent half-open Istanbul days', () => {
  const end = midnight + 86400000;
  const previous = { ...first, id: 2, createdAt: midnight - 1, claimedAt: midnight };
  const next = { ...first, id: 3, createdAt: end, donationOrderId: 2 };
  assert.deepEqual(summarize([{ ...first, claimedAt: end }, previous, next]),
    { date: '2026-12-17', donationOrders: 1, donatedMeals: 1, claimedMeals: 1 });
});
