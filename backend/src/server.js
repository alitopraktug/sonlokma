import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import { app, db } from './app.js';
import { startClaimNotificationWorker } from './modules/notifications/claim-notification-worker.js';

const port = Number(process.env.PORT ?? 3000);
if (!Number.isInteger(port) || port < 1 || port > 65535) {
  throw new Error('PORT must be an integer between 1 and 65535.');
}

const projectId = process.env.FCM_PROJECT_ID?.trim();
if (projectId) {
  const firebase = initializeApp({ projectId, credential: applicationDefault() });
  const messaging = getMessaging(firebase);
  startClaimNotificationWorker(db, message => messaging.send(message));
}

app.listen(port, () => {
  console.log(`SonLokma backend listening on port ${port}`);
});
