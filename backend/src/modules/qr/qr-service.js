import {
  generateToken,
  generateShortCode,
  hashToken,
  hashShortCode
} from './qr-token.js';

export const QR_TTL_MS = 2 * 60_000;

export const qrError = (status, code, message) => ({
  status,
  body: { code, message }
});

export function checkQrEligibility(order, now) {
  if (!order) {
    return qrError(404, 'NOT_FOUND', 'Order not found.');
  }

  if (order.status === 'PICKED_UP') {
    return qrError(409, 'QR_ALREADY_USED', 'Order already delivered.');
  }

  if (order.status !== 'PAID' ||
      !['PURCHASE', 'CLAIM'].includes(order.type)) {
    return qrError(409, 'QR_INVALID', 'Order is not eligible for pickup.');
  }

  if (order.package.business.status !== 'APPROVED') {
    return qrError(409, 'QR_INVALID', 'Business is not available.');
  }

  if (order.package.pickupEnd <= now) {
    return qrError(409, 'QR_EXPIRED', 'Pickup period has expired.');
  }

  return null;
}

export async function issueQrTicket(
  db,
  { orderId, userId },
  { secret, clock = Date.now } = {}
) {
  if (typeof secret !== 'string' || secret.length < 32) {
    return qrError(503, 'SERVICE_UNAVAILABLE', 'QR service unavailable.');
  }

  for (let attempt = 0; attempt < 5; attempt++) {
    try {
      return await db.$transaction(async tx => {
        const [locked] = await tx.$queryRaw`
          SELECT id FROM "Order"
          WHERE id = ${orderId}::uuid
            AND "userId" = ${userId}::uuid
          FOR UPDATE
        `;

        if (!locked) {
          return qrError(404, 'NOT_FOUND', 'Order not found.');
        }

        const order = await tx.order.findUnique({
          where: { id: orderId },
          include: {
            package: {
              include: { business: true }
            }
          }
        });

        const now = new Date(clock());
        const error = checkQrEligibility(order, now);
        if (error) return error;

        const expiresAt = new Date(Math.min(
          now.getTime() + QR_TTL_MS,
          order.package.pickupEnd.getTime()
        ));

        const token = generateToken();
        const shortCode = generateShortCode();

        await tx.qrTicket.updateMany({
          where: {
            orderId,
            usedAt: null,
            revokedAt: null
          },
          data: { revokedAt: now }
        });

        await tx.qrTicket.create({
          data: {
            orderId,
            tokenDigest: hashToken(token),
            shortCodeDigest: hashShortCode(shortCode, secret),
            createdAt: now,
            expiresAt
          }
        });

        return {
          status: 200,
          body: {
            token,
            shortCode,
            expiresAt: expiresAt.toISOString()
          }
        };
      }, { isolationLevel: 'ReadCommitted' });
    } catch (error) {
      if (error.code !== 'P2002') throw error;
    }
  }

  return qrError(503, 'SERVICE_UNAVAILABLE', 'QR service unavailable.');
}
