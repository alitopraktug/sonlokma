import { validateProduction } from './production.js';
import { clearTimeout, setTimeout } from 'node:timers';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { app, db } from './app.js';
import { notificationConfig, startNotificationWorkers } from './modules/notifications/notification-workers.js';

import { startReservationExpiryWorker } from './modules/orders/reservation-expiry.js';

const port = Number(process.env.PORT ?? 3000);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT must be an integer between 1 and 65535.');
}

if (process.env.NODE_ENV === 'production') {
  validateProduction(process.env);
}

const config = notificationConfig(process.env);

try {
  await db.$connect();
} catch {
  console.error('Cannot connect to PostgreSQL. Check DATABASE_URL and database availability.');
  process.exit(1);
}

const stopExpiry = process.env.APP_ENV === 'demo' ? startReservationExpiryWorker(db) : undefined;
const { projectId } = config;
let stopNotifications;
if (projectId) {
  const firebase = initializeApp({ projectId, credential: applicationDefault() });
  const messaging = getMessaging(firebase);
  stopNotifications = startNotificationWorkers(db, message => messaging.send(message), config);
}

const server = app.listen(port, () => {
  console.log(`SonLokma backend listening on port ${port}`);
});

let stopping = false;
async function shutdown() {
  if (stopping) return;
  stopping = true;
  const timeout = setTimeout(() => process.exit(1), 25_000).unref();
  try {
    await Promise.all([
      new Promise((resolve, reject) => {
        server.close(error => error ? reject(error) : resolve());
      }),
      stopNotifications?.(),
      stopExpiry?.()
    ]);
    await db.$disconnect();
    clearTimeout(timeout);
  } catch {
    console.error('Backend shutdown failed.');
    process.exit(1);
  }
}

process.on('SIGTERM', shutdown);
process.on('SIGINT', shutdown);
