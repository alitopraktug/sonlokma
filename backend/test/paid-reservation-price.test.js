import assert from 'node:assert/strict';
import { test } from 'node:test';
import { reserveOrder } from '../src/modules/orders/order-service.js';

test('purchase and donation reservations reject nonpositive and invalid prices without reserving stock', async () => {
  const now = 1_800_000_000_000;
  for (const type of ['PURCHASE', 'DONATION']) {
    for (const price of [0, -1, 0.5, 2_147_483_648]) {
      const tx = {
        $executeRaw: async () => {},
        $queryRaw: async () => [{
          price, available: 2, status: 'ACTIVE', pickupEnd: new Date(now + 600_000), suspendable: true
        }],
        order: {
          findUnique: async () => null,
          updateManyAndReturn: async () => [],
          create: async () => assert.fail('invalid price created an order')
        },
        package: { update: async () => assert.fail('invalid price reserved stock') }
      };
      const db = { $transaction: run => run(tx) };
      const result = await reserveOrder(db, {
        userId: 'user', packageId: 'package', quantity: 1, idempotencyKey: 'key', type
      }, () => now);
      assert.equal(result.status, 409);
      assert.equal(result.body.code, 'VALIDATION_ERROR');
    }
  }
});
