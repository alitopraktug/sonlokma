import { startClaimNotificationWorker } from './claim-notification-worker.js';
import { startPickupNotificationWorker } from './pickup-notification-worker.js';

export function notificationConfig(env) {
  const projectId = env.FCM_PROJECT_ID?.trim() || '';
  const flag = env.PICKUP_NOTIFICATIONS_ENABLED ?? '';
  if (!['', 'false', 'true'].includes(flag)) {
    throw new Error('PICKUP_NOTIFICATIONS_ENABLED must be true or false.');
  }
  const pickupEnabled = flag === 'true';
  if (pickupEnabled && (env.APP_ENV !== 'demo' || !projectId)) {
    throw new Error('Pickup notifications require APP_ENV=demo and FCM_PROJECT_ID.');
  }
  return { projectId, pickupEnabled };
}

export function startNotificationWorkers(db, send, config, {
  startClaim = startClaimNotificationWorker,
  startPickup = startPickupNotificationWorker
} = {}) {
  const stops = [];
  if (config.projectId) {
    stops.push(startClaim(db, send));
    if (config.pickupEnabled) stops.push(startPickup(db, send));
  }
  return async () => {
    const results = await Promise.allSettled(stops.map(stop => Promise.resolve().then(stop)));
    const failed = results.find(result => result.status === 'rejected');
    if (failed) throw failed.reason;
  };
}
