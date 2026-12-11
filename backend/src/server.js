import { clearTimeout, setTimeout } from 'node:timers';
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { app, db } from './app.js';
import { startClaimNotificationWorker } from './modules/notifications/claim-notification-worker.js';

const port = Number(process.env.PORT ?? 3000);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT must be an integer between 1 and 65535.');
}

if (process.env.NODE_ENV === 'production') {
  if (!/^postgres(?:ql)?:\/\//.test(process.env.DATABASE_URL ?? '')) {
    throw new Error('DATABASE_URL must be a PostgreSQL connection URL.');
  }
  if ((process.env.JWT_SECRET?.trim().length ?? 0) < 32) {
    throw new Error('JWT_SECRET must contain at least 32 characters.');
  }
  if (process.env.QR_SECRET !== undefined &&
      (process.env.QR_SECRET.trim().length < 32 || process.env.QR_SECRET === process.env.JWT_SECRET)) {
    throw new Error('QR_SECRET must contain at least 32 characters and differ from JWT_SECRET.');
  }
}

try {
  await db.$connect();
} catch {
  console.error('Cannot connect to PostgreSQL. Check DATABASE_URL and database availability.');
  process.exit(1);
}

const projectId = process.env.FCM_PROJECT_ID?.trim();
let stopNotifications;
if (projectId) {
  const firebase = initializeApp({ projectId, credential: applicationDefault() });
  const messaging = getMessaging(firebase);
  stopNotifications = startClaimNotificationWorker(db, message => messaging.send(message));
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
      stopNotifications?.()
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
