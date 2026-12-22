import { lockActiveUser } from '../users/user-lock.js';

export async function registerPushDevice(tx, userId, token) {
  if (!await lockActiveUser(tx, userId)) return false;
  const device = await tx.pushDevice.upsert({
    where: { token }, create: { token, userId }, update: { userId }, select: { id: true }
  });
  // A reused token must not carry pending pickup events from its previous account.
  await tx.pickupNotification.deleteMany({
    where: { deviceId: device.id, recipientId: { not: userId } }
  });
  return true;
}
