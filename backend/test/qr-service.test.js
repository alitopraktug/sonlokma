import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  checkQrEligibility,
  issueQrTicket
} from '../src/modules/qr/qr-service.js';

const now = new Date('2026-12-08T18:00:00Z');

function order(overrides = {}) {
  return {
    status: 'PAID',
    type: 'PURCHASE',
    reservationExpiresAt: new Date(now.getTime() - 600000),
    package: {
      pickupEnd: new Date(now.getTime() + 3600000),
      business: { status: 'APPROVED' }
    },
    ...overrides
  };
}

test('allows paid purchases after payment reservation expires', () => {
  assert.equal(checkQrEligibility(order(), now), null);
});

test('allows free claim orders', () => {
  assert.equal(checkQrEligibility(order({ type: 'CLAIM' }), now), null);
});

test('rejects donation orders', () => {
  assert.equal(
    checkQrEligibility(order({ type: 'DONATION' }), now).body.code,
    'QR_INVALID'
  );
});

test('rejects unpaid cancelled and expired orders', () => {
  for (const status of ['PENDING_PAYMENT', 'CANCELLED', 'EXPIRED']) {
    assert.equal(
      checkQrEligibility(order({ status }), now).body.code,
      'QR_INVALID'
    );
  }
});

test('rejects delivered orders', () => {
  assert.equal(
    checkQrEligibility(order({ status: 'PICKED_UP' }), now).body.code,
    'QR_ALREADY_USED'
  );
});

test('rejects missing orders', () => {
  assert.equal(checkQrEligibility(null, now).status, 404);
});

test('rejects orders after the pickup period', () => {
  const expired = order();
  expired.package.pickupEnd = now;

  assert.equal(
    checkQrEligibility(expired, now).body.code,
    'QR_EXPIRED'
  );
});

test('rejects unapproved businesses', () => {
  const pending = order();
  pending.package.business.status = 'PENDING';

  assert.equal(
    checkQrEligibility(pending, now).body.code,
    'QR_INVALID'
  );
});

test('rejects missing QR secret before database access', async () => {
  const result = await issueQrTicket(null, {
    orderId: 'order',
    userId: 'user'
  }, { secret: 'weak' });

  assert.equal(result.status, 503);
});
