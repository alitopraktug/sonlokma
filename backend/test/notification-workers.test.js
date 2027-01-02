import { test } from 'node:test';
import assert from 'node:assert/strict';
import { notificationConfig, startNotificationWorkers } from '../src/modules/notifications/notification-workers.js';

test('FCM and pickup default to disabled', () => {
  assert.deepEqual(notificationConfig({}), { projectId: '', pickupEnabled: false });
  assert.deepEqual(notificationConfig({ FCM_PROJECT_ID: ' project ', PICKUP_NOTIFICATIONS_ENABLED: 'false' }),
    { projectId: 'project', pickupEnabled: false });
});

test('pickup requires explicit demo flag, project and valid boolean', () => {
  for (const env of [
    { PICKUP_NOTIFICATIONS_ENABLED: 'yes' },
    { PICKUP_NOTIFICATIONS_ENABLED: 'true', APP_ENV: 'demo', FCM_PROJECT_ID: ' ' },
    { PICKUP_NOTIFICATIONS_ENABLED: 'true', FCM_PROJECT_ID: 'project' },
    { PICKUP_NOTIFICATIONS_ENABLED: 'true', FCM_PROJECT_ID: 'project', APP_ENV: 'production' }
  ]) assert.throws(() => notificationConfig(env), /PICKUP_NOTIFICATIONS_ENABLED|Pickup notifications/);
  assert.deepEqual(notificationConfig({
    PICKUP_NOTIFICATIONS_ENABLED: 'true', APP_ENV: 'demo', FCM_PROJECT_ID: 'project'
  }), { projectId: 'project', pickupEnabled: true });
});

test('no FCM starts no workers; FCM alone preserves claim worker', async () => {
  const events = [];
  const db = {};
  const send = () => {};
  const startClaim = (actualDb, actualSend) => {
    assert.equal(actualDb, db);
    assert.equal(actualSend, send);
    events.push('claim');
    return async () => { events.push('stop claim'); };
  };
  const startPickup = () => { assert.fail('pickup must stay disabled'); };
  await startNotificationWorkers(db, send, notificationConfig({}), { startClaim, startPickup })();
  assert.deepEqual(events, []);
  await startNotificationWorkers(db, send, notificationConfig({ FCM_PROJECT_ID: 'project' }),
    { startClaim, startPickup })();
  assert.deepEqual(events, ['claim', 'stop claim']);
});

test('demo starts both workers with the same sender and drains both', async () => {
  const events = [];
  const db = {};
  const send = () => {};
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  const starter = name => (actualDb, actualSend) => {
    assert.equal(actualDb, db);
    assert.equal(actualSend, send);
    events.push(name);
    return async () => {
      events.push('stop ' + name);
      if (name === 'pickup') await pending;
    };
  };
  const stop = startNotificationWorkers(db, send, notificationConfig({
    FCM_PROJECT_ID: 'project', APP_ENV: 'demo', PICKUP_NOTIFICATIONS_ENABLED: 'true'
  }), { startClaim: starter('claim'), startPickup: starter('pickup') });
  let finished = false;
  const stopping = stop().then(() => { finished = true; });
  await Promise.resolve();
  assert.deepEqual(events, ['claim', 'pickup', 'stop claim', 'stop pickup']);
  assert.equal(finished, false);
  release();
  await stopping;
  assert.equal(finished, true);
});

test('shutdown waits for the other worker even when one fails', async () => {
  let release;
  const pending = new Promise(resolve => { release = resolve; });
  const stop = startNotificationWorkers({}, () => {}, { projectId: 'project', pickupEnabled: true }, {
    startClaim: () => async () => { throw new Error('claim failed'); },
    startPickup: () => () => pending
  });
  let finished = false;
  const stopping = assert.rejects(stop(), /claim failed/).then(() => { finished = true; });
  await Promise.resolve();
  assert.equal(finished, false);
  release();
  await stopping;
});
