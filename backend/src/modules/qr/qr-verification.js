import { emailLoginEnabled } from '../auth/identity-policy.js';
import { enqueuePickup as persistPickup } from '../notifications/pickup-notification-store.js';
import {
  hashToken,
  hashShortCode,
  isValidToken,
  isValidShortCode
} from './qr-token.js';

import { checkQrEligibility, qrError } from './qr-service.js';
import { orderFields } from '../orders/order-service.js';

const MAX_ATTEMPTS = 10;
const WINDOW_MS = 60_000;

const invalid = () =>
  qrError(400, 'QR_INVALID', 'QR kodu gecersiz.');

export async function verifyQrTicket(
  db,
  { userId, token, shortCode },
  { secret, clock = Date.now, enqueuePickup = persistPickup } = {}
) {
  if (typeof secret !== 'string' || secret.length < 32) {
    return qrError(503, 'SERVICE_UNAVAILABLE', 'QR service unavailable.');
  }

  const hasToken = token !== undefined;
  const hasCode = shortCode !== undefined;

  if (hasToken === hasCode) return invalid();

  return db.$transaction(async tx => {
    const [user] = await tx.$queryRaw`
      SELECT id FROM "User" AS account
      WHERE id = ${userId}::uuid
        AND role = 'BUSINESS'
        AND (("phoneVerified" AND "phone" IS NOT NULL)
          OR (${emailLoginEnabled()} AND
            NULLIF(btrim(to_jsonb(account)->>'loginEmail'), '') IS NOT NULL))
        AND "deletedAt" IS NULL
      FOR SHARE
    `;

    if (!user) {
      return qrError(403, 'FORBIDDEN', 'Yetkisiz islem.');
    }

    const approved = await tx.business.count({
      where: { ownerId: userId, status: 'APPROVED' }
    });

    if (!approved) {
      return qrError(403, 'FORBIDDEN', 'Yetkisiz islem.');
    }

    await tx.$executeRaw`
      SELECT pg_advisory_xact_lock(
        hashtextextended(${'qr-limit:' + userId}, 0)
      )
    `;

    const now = new Date(clock());

    const limit = await tx.qrVerificationLimit.findUnique({
      where: { userId }
    });

    const reset = !limit ||
      now.getTime() - limit.windowStart.getTime() >= WINDOW_MS;

    if (!reset && limit.attempts >= MAX_ATTEMPTS) {
      return qrError(429, 'RATE_LIMITED', 'Cok fazla deneme.');
    }

    await tx.qrVerificationLimit.upsert({
      where: { userId },
      create: { userId, windowStart: now, attempts: 1 },
      update: reset
        ? { windowStart: now, attempts: 1 }
        : { attempts: { increment: 1 } }
    });

    if (hasToken && !isValidToken(token)) return invalid();
    if (hasCode && !isValidShortCode(shortCode)) return invalid();

    const where = hasToken
      ? { tokenDigest: hashToken(token) }
      : { shortCodeDigest: hashShortCode(shortCode, secret) };

    const candidate = await tx.qrTicket.findUnique({
      where,
      select: { id: true, orderId: true, order: { select: { packageId: true } } }
    });

    if (!candidate) return invalid();

    // Checkout and reservation updates lock Package before Order.
    // A joined row-lock query can lock Order while it is waiting on Package.
    const [pack] = await tx.$queryRaw`
      SELECT p."businessId"
      FROM "Package" p
      JOIN "Business" b ON b.id = p."businessId"
      WHERE p.id = ${candidate.order.packageId}::uuid
        AND b."ownerId" = ${userId}::uuid
        AND b.status = 'APPROVED'
      FOR SHARE OF p
    `;
    if (!pack) return invalid();

    const [business] = await tx.$queryRaw`
      SELECT id FROM "Business"
      WHERE id = ${pack.businessId}::uuid
        AND "ownerId" = ${userId}::uuid
        AND status = 'APPROVED'
      FOR SHARE
    `;
    if (!business) return invalid();

    const [locked] = await tx.$queryRaw`
      SELECT id FROM "Order"
      WHERE id = ${candidate.orderId}::uuid
        AND "packageId" = ${candidate.order.packageId}::uuid
      FOR UPDATE
    `;
    if (!locked) return invalid();

    const ticket = await tx.qrTicket.findUnique({
      where: { id: candidate.id }
    });

    const order = await tx.order.findUnique({
      where: { id: candidate.orderId },
      include: {
        package: {
          include: { business: true }
        }
      }
    });

    const checkedAt = new Date(clock());

    if (!ticket || !order) return invalid();

    if (ticket.usedAt || order.status === 'PICKED_UP') {
      return qrError(409, 'QR_ALREADY_USED', 'Kod daha once kullanildi.');
    }

    if (ticket.revokedAt || ticket.expiresAt <= checkedAt) {
      return qrError(409, 'QR_EXPIRED', 'QR kodunun suresi doldu.');
    }

    const error = checkQrEligibility(order, checkedAt);
    if (error) return error;

    if (order.package.pickupStart > checkedAt) {
      return invalid();
    }

    await tx.qrTicket.update({
      where: { id: ticket.id },
      data: { usedAt: checkedAt }
    });

    await tx.qrTicket.updateMany({
      where: {
        orderId: order.id,
        usedAt: null,
        revokedAt: null
      },
      data: { revokedAt: checkedAt }
    });

    const delivered = await tx.order.update({
      where: { id: order.id },
      data: {
        status: 'PICKED_UP',
        pickedUpAt: checkedAt
      },
      select: orderFields
    });

    // Only persist via this transaction. Dispatch belongs to a post-commit worker.
    // The store locks the active, verified recipient and their devices before writing.
    await enqueuePickup(tx, {
      type: 'ORDER_PICKED_UP',
      eventId: 'ORDER_PICKED_UP:' + delivered.id,
      orderId: delivered.id,
      recipientId: delivered.userId
    });
    return { status: 200, body: delivered };
  }, { isolationLevel: 'ReadCommitted' });
}
