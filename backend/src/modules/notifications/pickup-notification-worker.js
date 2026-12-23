import { randomUUID } from 'node:crypto';
import { clearTimeout, setTimeout } from 'node:timers';
import { emailLoginEnabled } from '../auth/identity-policy.js';

const maxAttempts = 5;
const leaseSeconds = 120;
const sendTimeoutMs = 15_000;
const invalidTokens = new Set([
  'messaging/invalid-registration-token',
  'messaging/registration-token-not-registered'
]);

async function sendWithTimeout(send, message, timeoutMs) {
  let timer;
  try {
    await Promise.race([
      Promise.resolve().then(() => send(message)),
      new Promise((_, reject) => {
        timer = setTimeout(() => reject(new Error('Pickup send timed out')), timeoutMs);
      })
    ]);
  } finally {
    clearTimeout(timer);
  }
}

export async function deliverNextPickupNotification(db, send, options = {}) {
  const { env = process.env, timeoutMs = sendTimeoutMs, orderId = null } = options;
  if (!Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs >= leaseSeconds * 1000 - 1_000) {
    throw new Error('Pickup notification timeout must be shorter than its lease');
  }
  const [job] = await db.$queryRaw`
    UPDATE "PickupNotification"
    SET "attempts" = "attempts" + 1, "leaseId" = ${randomUUID()}::uuid,
        "availableAt" = clock_timestamp() + ${leaseSeconds} * interval '1 second'
    WHERE id = (
      SELECT id FROM "PickupNotification"
      WHERE "availableAt" <= clock_timestamp() AND "attempts" < ${maxAttempts}
        AND (${orderId}::uuid IS NULL OR "orderId" = ${orderId}::uuid)
      ORDER BY "availableAt", id
      LIMIT 1 FOR UPDATE SKIP LOCKED
    )
    RETURNING id, "deviceId", "recipientId", "attempts", "leaseId"
  `;
  if (!job) return false;
  const where = { id: job.id, leaseId: job.leaseId };

  // Revalidate the lease, order, account and current token ownership in one read.
  // The loginEmail field lands with demo OTP; to_jsonb permits pre-migration use.
  const [target] = await db.$queryRaw`
    SELECT device.token,
      job."availableAt" > clock_timestamp() + ${timeoutMs + 1_000} * interval '1 millisecond' AS "canSend"
    FROM "PickupNotification" AS job
    JOIN "PushDevice" AS device ON device.id = job."deviceId"
    JOIN "User" AS recipient ON recipient.id = job."recipientId"
    JOIN "Order" AS purchase ON purchase.id = job."orderId"
    WHERE job.id = ${job.id}::uuid AND job."leaseId" = ${job.leaseId}::uuid
      AND job."availableAt" > clock_timestamp()
      AND device."userId" = recipient.id AND purchase."userId" = recipient.id
      AND recipient."deletedAt" IS NULL
      AND ((recipient."phoneVerified" AND recipient.phone IS NOT NULL)
        OR (${emailLoginEnabled(env)}::boolean
          AND NULLIF(btrim(to_jsonb(recipient)->>'loginEmail'), '') IS NOT NULL))
      AND purchase.status = 'PICKED_UP' AND purchase."pickedUpAt" IS NOT NULL
      AND purchase.type IN ('PURCHASE', 'CLAIM')
  `;
  if (!target) {
    // Do not discard an expired lease that a different consumer may retry.
    await db.pickupNotification.deleteMany({
      where: { ...where, availableAt: { gt: new Date() } }
    });
    return true;
  }

  if (!target.canSend) return true;

  try {
    // Data only: never display a notification automatically. The app must refresh
    // its own authenticated state and reject stale-session events before rendering.
    // A timeout does not cancel an already accepted FCM send; retries are at least once.
    await sendWithTimeout(send, {
      token: target.token,
      data: { type: 'ORDER_PICKED_UP', eventId: job.id },
      android: { ttl: 60_000 }
    }, timeoutMs);
  } catch (error) {
    if (invalidTokens.has(error?.code)) {
      // An old lease or changed registration must not remove a new account's device.
      await db.pushDevice.deleteMany({
        where: { id: job.deviceId, userId: job.recipientId, token: target.token,
          pickupNotifications: { some: { ...where, availableAt: { gt: new Date() } } } }
      });
      await db.pickupNotification.deleteMany({ where });
    } else if (job.attempts >= maxAttempts) {
      await db.pickupNotification.deleteMany({ where });
      console.warn('FCM pickup notification reached the retry limit.');
    } else {
      await db.pickupNotification.updateMany({
        where, data: { leaseId: null, availableAt: new Date(Date.now() + 30_000 * 2 ** (job.attempts - 1)) }
      });
    }
    return true;
  }
  await db.pickupNotification.deleteMany({ where });
  return true;
}

export async function processPickupNotifications(db, send, options = {}) {
  const { stopped = () => false, orderId = null } = options;
  // A process crash during the final lease must not leave permanent queue rows.
  await db.pickupNotification.deleteMany({
    where: { attempts: { gte: maxAttempts }, availableAt: { lte: new Date() },
      ...(orderId ? { orderId } : {}) }
  });
  for (let count = 0; !stopped() && count < 10; count += 1) {
    if (!await deliverNextPickupNotification(db, send, options)) break;
  }
}

// Deliberately not started in server.js until mobile session isolation is agreed.
export function startPickupNotificationWorker(db, send, options = {}) {
  let stopped = false;
  let timer;
  let active;
  function schedule() {
    if (!stopped) active = tick();
  }
  async function tick() {
    try {
      await processPickupNotifications(db, send, { ...options, stopped: () => stopped });
    } catch {
      console.warn('FCM pickup notification queue could not be processed.');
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
