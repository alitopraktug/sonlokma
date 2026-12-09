import { lockOrderKey, orderFields } from '../orders/order-service.js';

const conflict = (code, message) => ({ status: 409, body: { code, message } });
const empty = () => conflict('NO_SUSPENDED_AVAILABLE', 'Bu işletmede alınabilecek askı paketi yok.');

export function claimMeal(db, { userId, businessId, idempotencyKey }, clock) {
  return db.$transaction(async tx => {
    await lockOrderKey(tx, userId, idempotencyKey);
    const existing = await tx.order.findUnique({
      where: { userId_idempotencyKey: { userId, idempotencyKey } },
      select: { ...orderFields, claimedMeal: { select: { businessId: true } } }
    });
    if (existing) {
      const { claimedMeal, ...order } = existing;
      if (order.type !== 'CLAIM' || claimedMeal?.businessId !== businessId) {
        return conflict('VALIDATION_ERROR', 'Bu istek anahtarı farklı bir siparişte kullanıldı.');
      }
      return { status: 201, body: order };
    }

    // Different keys and different businesses still share the same daily limit.
    await tx.$executeRaw`
      SELECT pg_advisory_xact_lock(hashtextextended(${'claim-user:' + userId}, 0))
    `;
    const now = new Date(clock());
    const [previousClaim] = await tx.$queryRaw`
      SELECT id FROM "Order"
      WHERE "userId" = ${userId}::uuid AND type = 'CLAIM'
        AND ("createdAt" AT TIME ZONE 'Europe/Istanbul')::date =
          (${now}::timestamptz AT TIME ZONE 'Europe/Istanbul')::date
      LIMIT 1
    `;
    if (previousClaim) {
      return conflict('CLAIM_LIMIT_REACHED', 'Bugünkü askıdan alma hakkınızı kullandınız.');
    }

    // Askı hakkı işletmeye ait. Teslim günü değişse de AVAILABLE kayıtlar havuzda kalır.
    const [pack] = await tx.$queryRaw`
      SELECT p.id, p."pickupEnd"
      FROM "Package" p JOIN "Business" b ON b.id = p."businessId"
      WHERE b.id = ${businessId}::uuid AND b.status = 'APPROVED'
        AND p.suspendable AND p.status IN ('ACTIVE', 'SOLD_OUT') AND p."pickupEnd" > ${now}
      ORDER BY p."pickupStart", p.id
      LIMIT 1
      FOR SHARE OF p, b
    `;
    if (!pack) return empty();

    const [meal] = await tx.$queryRaw`
      SELECT id, "donationOrderId" FROM "SuspendedMeal"
      WHERE "businessId" = ${businessId}::uuid AND status = 'AVAILABLE'
      ORDER BY "createdAt", id
      LIMIT 1
      FOR UPDATE
    `;
    if (!meal) return empty();

    // Bağış stoktan zaten ayrıldı. Hak kullanılırken aynı stoğu ikinci kez düşürme.
    const order = await tx.order.create({
      data: { userId, packageId: pack.id, idempotencyKey, type: 'CLAIM', status: 'PAID',
        quantity: 1, totalPrice: 0, createdAt: now, reservationExpiresAt: pack.pickupEnd },
      select: orderFields
    });
    await tx.suspendedMeal.update({
      where: { id: meal.id },
      data: { status: 'CLAIMED', claimOrderId: order.id, claimedAt: now }
    });
    // Keep device rows alive until the notification foreign keys have been inserted.
    const devices = await tx.$queryRaw`
      SELECT device.id, device."userId"
      FROM "PushDevice" AS device
      JOIN "User" AS donor ON donor.id = device."userId"
      JOIN "Order" AS donation ON donation."userId" = donor.id
      WHERE donation.id = ${meal.donationOrderId}::uuid AND donor."deletedAt" IS NULL
      FOR KEY SHARE OF device
    `;
    if (devices.length > 0) {
      await tx.claimNotification.createMany({
        data: devices.map(device => ({
          claimOrderId: order.id, deviceId: device.id, recipientId: device.userId
        }))
      });
    }
    return { status: 201, body: order };
  }, { isolationLevel: 'ReadCommitted' });
}
