import assert from 'node:assert/strict';
import { test } from 'node:test';
import { deliverNextPickupNotification, processPickupNotifications } from '../src/modules/notifications/pickup-notification-worker.js';

const job = { id: 'event', deviceId: 'device', recipientId: 'customer', leaseId: 'lease', attempts: 1 };
const where = { id: job.id, leaseId: job.leaseId };

function fixture({ jobs = [job], target = [{ token: 'device-token', canSend: true }] } = {}) {
  const calls = [];
  let queries = 0;
  const db = {
    $queryRaw: async (sql) => {
      calls.push(['query', sql.join(' ')]);
      return queries++ === 0 ? jobs : target;
    },
    pickupNotification: {
      deleteMany: async args => calls.push(['delete', args]),
      updateMany: async args => calls.push(['retry', args])
    },
    pushDevice: { deleteMany: async args => calls.push(['deleteDevice', args]) }
  };
  return { db, calls };
}

test('pickup worker selects a leased event and sends data only with stable id', async () => {
  const { db, calls } = fixture();
  const sent = [];
  assert.equal(await deliverNextPickupNotification(db, msg => sent.push(msg)), true);
  assert.match(calls[0][1], /FOR UPDATE SKIP LOCKED/);
  assert.match(calls[1][1], /device\."userId" = recipient.id/);
  assert.match(calls[1][1], /"deletedAt" IS NULL/);
  assert.deepEqual(sent, [{ token: 'device-token', data: {
    type: 'ORDER_PICKED_UP', eventId: 'event'
  }, android: { ttl: 60_000 } }]);
  assert.deepEqual(calls[2], ['delete', { where }]);
});

test('pickup worker skips empty queue and rechecks ownership before dispatch', async () => {
  for (const result of [
    { jobs: [] }, { target: [] }, { target: [{ token: 'old', canSend: false }] }
  ]) {
    const { db, calls } = fixture(result);
    const sent = [];
    assert.equal(await deliverNextPickupNotification(db, msg => sent.push(msg)), result.jobs ? false : true);
    assert.deepEqual(sent, []);
    if (result.target?.length === 0) {
      assert.equal(calls[2][0], 'delete');
      assert.equal(calls[2][1].where.leaseId, job.leaseId);
    }
  }
});

test('transient failure backs off and timeout also reschedules', async () => {
  for (const send of [async () => { throw new Error('provider down'); }, () => new Promise(() => {})]) {
    const { db, calls } = fixture();
    const start = Date.now();
    assert.equal(await deliverNextPickupNotification(db, send, { timeoutMs: 5 }), true);
    const [, args] = calls.find(call => call[0] === 'retry');
    assert.deepEqual(args.where, where);
    assert.equal(args.data.leaseId, null);
    assert.ok(args.data.availableAt >= new Date(start + 30_000));
  }
});

test('invalid token deletion is scoped to the claimed recipient, lease and unchanged token', async () => {
  const { db, calls } = fixture();
  const send = async () => { throw Object.assign(new Error('invalid'), {
    code: 'messaging/registration-token-not-registered'
  }); };
  await deliverNextPickupNotification(db, send);
  const [, args] = calls.find(call => call[0] === 'deleteDevice');
  assert.equal(args.where.id, job.deviceId);
  assert.equal(args.where.userId, job.recipientId);
  assert.equal(args.where.token, 'device-token');
  assert.equal(args.where.pickupNotifications.some.leaseId, job.leaseId);
});

test('fifth failure terminates and batch sweeps crashed final leases', async () => {
  const { db, calls } = fixture({ jobs: [{ ...job, attempts: 5 }] });
  await deliverNextPickupNotification(db, async () => { throw new Error('provider down'); });
  assert.deepEqual(calls[2], ['delete', { where }]);
  const sweep = fixture({ jobs: [] });
  await processPickupNotifications(sweep.db, () => assert.fail('empty queue sent'), { orderId: 'scope' });
  assert.equal(sweep.calls[0][1].where.attempts.gte, 5);
  assert.equal(sweep.calls[0][1].where.orderId, 'scope');
  assert.ok(sweep.calls[0][1].where.availableAt.lte instanceof Date);
});
