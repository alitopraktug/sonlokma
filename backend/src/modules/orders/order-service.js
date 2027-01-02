const reservationMs = 10 * 60_000;
const bankTransferMs = 60 * 60_000;
const maxTotalPrice = 2_147_483_647;

export const orderFields = {
  id: true, userId: true, packageId: true, type: true, quantity: true, totalPrice: true,
  paymentMethod: true, status: true, reservationExpiresAt: true, createdAt: true, pickedUpAt: true
};

const conflict = (code, message) => ({ status: 409, body: { code, message } });
const unavailable = () => conflict('OUT_OF_STOCK', 'Bu pakette yeterli stok yok.');
const expired = () => conflict('RESERVATION_EXPIRED', 'Paketin teslim süresi doldu.');

export function orderView(order, now) {
  if (order.status === 'PENDING_PAYMENT' && order.reservationExpiresAt <= now) {
    return { ...order, status: 'EXPIRED' };
  }
  return order;
}

export function lockOrderKey(tx, userId, idempotencyKey) {
  // Order keys are unique across purchases, donations and claims for this user.
  return tx.$executeRaw`
    SELECT pg_advisory_xact_lock(hashtextextended(${'order:' + userId + ':' + idempotencyKey}, 0))
  `;
}

export const bankTransferEnabled = (env = process.env) =>
  env.APP_ENV === 'demo' && env.DEMO_BANK_TRANSFER_ENABLED === 'true';

export function reservationDeadline(now, pickupEnd, paymentMethod) {
  const duration = paymentMethod === 'BANK_TRANSFER' ? bankTransferMs : reservationMs;
  return new Date(Math.min(now.getTime() + duration, pickupEnd.getTime()));
}

// Callers hold the package row lock before releasing its orders.
export async function releaseExpired(tx, packageId, now) {
  const released = await tx.order.updateManyAndReturn({
    where: { packageId, type: { in: ['PURCHASE', 'DONATION'] },
      status: 'PENDING_PAYMENT', reservationExpiresAt: { lte: now } },
    data: { status: 'EXPIRED' },
    select: { quantity: true }
  });
  return released.reduce((sum, row) => sum + row.quantity, 0);
}

export function reserveOrder(db, { userId, packageId, quantity, idempotencyKey,
  type = 'PURCHASE', paymentMethod = 'CARD' }, clock, { allowBankTransfer = false } = {}) {
  if (!['CARD', 'BANK_TRANSFER'].includes(paymentMethod)) {
    return Promise.resolve(conflict('VALIDATION_ERROR', 'Ödeme yöntemi geçersiz.'));
  }
  return db.$transaction(async tx => {
    await lockOrderKey(tx, userId, idempotencyKey);
    const existing = await tx.order.findUnique({
      where: { userId_idempotencyKey: { userId, idempotencyKey } },
      select: orderFields
    });
    if (existing) {
      if (existing.type !== type || existing.packageId !== packageId || existing.quantity !== quantity ||
        (existing.paymentMethod ?? 'CARD') !== paymentMethod) {
        return conflict('VALIDATION_ERROR', 'Bu istek anahtarı farklı bir siparişte kullanıldı.');
      }
      return { status: 201, body: orderView(existing, new Date(clock())) };
    }

    if (paymentMethod === 'BANK_TRANSFER' && !allowBankTransfer) {
      return conflict('VALIDATION_ERROR', 'Havale ile ödeme bu ortamda etkin değil.');
    }

    const [pack] = await tx.$queryRaw`
      SELECT p.id, p.available, p.price, p."originalPrice", p.status::text AS status, p."pickupEnd", p.suspendable
      FROM "Package" p JOIN "Business" b ON b.id = p."businessId"
      WHERE p.id = ${packageId}::uuid AND b.status = 'APPROVED'
      FOR UPDATE OF p FOR SHARE OF b
    `;
    if (!pack) return unavailable();
    if (type === 'DONATION' && !pack.suspendable) {
      return conflict('VALIDATION_ERROR', 'Bu paket askıya bağışlanamaz.');
    }
    const now = new Date(clock());

    const available = pack.available + await releaseExpired(tx, packageId, now);
    const canSell = pack.status !== 'EXPIRED' && pack.pickupEnd > now;
    const totalPrice = pack.price * quantity;
    const validPrice = Number.isInteger(totalPrice) && totalPrice > 0 && totalPrice <= maxTotalPrice;
    const canReserve = canSell && available >= quantity && validPrice;
    const remaining = canReserve ? available - quantity : available;
    const status = !canSell ? 'EXPIRED' : remaining === 0 ? 'SOLD_OUT' : 'ACTIVE';
    if (remaining !== pack.available || status !== pack.status) {
      await tx.package.update({ where: { id: packageId }, data: { available: remaining, status } });
    }
    if (!canSell) return expired();
    if (available < quantity) return unavailable();
    if (!canReserve) return conflict('VALIDATION_ERROR', 'Sipariş tutarı geçersiz.');

    const order = await tx.order.create({
      data: {
        userId, packageId, quantity, totalPrice, originalUnitPrice: pack.originalPrice,
        idempotencyKey, type, paymentMethod, status: 'PENDING_PAYMENT',
        createdAt: now, reservationExpiresAt: reservationDeadline(now, pack.pickupEnd, paymentMethod)
      },
      select: orderFields
    });
    return { status: 201, body: order };
  }, { isolationLevel: 'ReadCommitted' });
}
