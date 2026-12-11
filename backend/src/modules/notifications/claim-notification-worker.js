import { randomUUID } from 'node:crypto';
import { clearTimeout, setTimeout } from 'node:timers';

const maximumAttempts = 5;
const invalidTokenCodes = [
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered'
];

export async function deliverNextClaimNotification(db, send) {
  const [job] = await db.$queryRaw`
    UPDATE "ClaimNotification"
    SET "attempts" = "attempts" + 1, "leaseId" = ${randomUUID()}::uuid,
        "availableAt" = clock_timestamp() + interval '10 minutes'
    WHERE id = (
      SELECT id FROM "ClaimNotification"
      WHERE "availableAt" <= clock_timestamp() AND "attempts" < ${maximumAttempts}
      ORDER BY "availableAt", id
      LIMIT 1 FOR UPDATE SKIP LOCKED
    )
    RETURNING id, "deviceId", "recipientId", "attempts", "leaseId"
  `;
  if (!job) return false;

  const where = { id: job.id, leaseId: job.leaseId };
  const device = await db.pushDevice.findFirst({
    where: { id: job.deviceId, userId: job.recipientId, user: { deletedAt: null } },
    select: { token: true }
  });
  if (!device) {
    await db.claimNotification.deleteMany({ where });
    return true;
  }

  try {
    await send({
      token: device.token,
      notification: { title: 'SonLokma', body: 'Askıya bıraktığınız bir paket alındı.' },
      data: { type: 'DONATION_CLAIMED', eventId: job.id },
      android: { notification: { tag: job.id } },
      apns: { headers: { 'apns-collapse-id': job.id } }
    });
  } catch (error) {
    if (invalidTokenCodes.includes(error?.code)) {
      await db.pushDevice.deleteMany({ where: { id: job.deviceId, userId: job.recipientId } });
      await db.claimNotification.deleteMany({ where });
    } else if (job.attempts >= maximumAttempts) {
      await db.claimNotification.deleteMany({ where });
      console.warn('FCM claim notification reached the retry limit.');
    } else {
      await db.claimNotification.updateMany({
        where, data: { leaseId: null, availableAt: new Date(Date.now() + 30_000 * 2 ** (job.attempts - 1)) }
      });
    }
    return true;
  }

  await db.claimNotification.deleteMany({ where });
  return true;
}

export function startClaimNotificationWorker(db, send) {
  let stopped = false;
  let timer;
  let active;

  function schedule() {
    if (!stopped) active = tick();
  }

  async function tick() {
    try {
      await db.claimNotification.deleteMany({
        where: { attempts: { gte: maximumAttempts }, availableAt: { lte: new Date() } }
      });
      for (let count = 0; !stopped && count < 10; count += 1) {
        if (!await deliverNextClaimNotification(db, send)) break;
      }
    } catch {
      console.warn('FCM claim notification queue could not be processed.');
    } finally {
      if (!stopped) timer = setTimeout(schedule, 5_000).unref();
    }
  }

  schedule();
  return async () => {
    stopped = true;
    clearTimeout(timer);
    await active;
  };
}
