import { z } from 'zod';
import { emailLoginEnabled } from '../auth/identity-policy.js';

const pickupEvent = z.strictObject({
  type: z.literal('ORDER_PICKED_UP'),
  eventId: z.string(),
  orderId: z.uuid(),
  recipientId: z.uuid()
}).refine(event => event.eventId === 'ORDER_PICKED_UP:' + event.orderId);

// Call only inside the transaction that changes an order to PICKED_UP.
// No external delivery here: rollback must remove the event with the order update.
export async function enqueuePickup(tx, event, { env = process.env } = {}) {
  const { orderId, recipientId } = pickupEvent.parse(event);
  const order = await tx.order.findFirst({
    where: {
      id: orderId, userId: recipientId, status: 'PICKED_UP',
      type: { in: ['PURCHASE', 'CLAIM'] }, pickedUpAt: { not: null }
    },
    select: { id: true }
  });
  if (!order) return 0;

  // Use the same user -> device lock order as device registration/account deletion.
  const users = await tx.$queryRaw`SELECT id FROM "User"
    WHERE id = ${recipientId}::uuid AND "deletedAt" IS NULL AND ("phoneVerified" = true OR (${emailLoginEnabled(env)}::boolean AND "loginEmail" IS NOT NULL))
    FOR SHARE`;
  if (!users.length) return 0;
  const devices = await tx.$queryRaw`SELECT id FROM "PushDevice"
    WHERE "userId" = ${recipientId}::uuid ORDER BY id FOR SHARE`;
  if (!devices.length) return 0;
  const result = await tx.pickupNotification.createMany({
    data: devices.map(({ id: deviceId }) => ({ orderId, deviceId, recipientId })),
    skipDuplicates: true
  });
  return result.count;
}
