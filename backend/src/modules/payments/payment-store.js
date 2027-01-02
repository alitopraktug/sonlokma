import { createHash } from 'node:crypto';

const minimumCheckoutMs = 120_000;
const payableTypes = ['PURCHASE', 'DONATION'];
const uuid = value => typeof value === 'string' &&
  /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(value);

function paymentError(code) {
  return Object.assign(new Error(code), { code });
}

function digestToken(token) {
  if (typeof token !== 'string' || !/^[a-z0-9_-]{1,128}$/i.test(token)) {
    throw paymentError('IYZICO_INPUT');
  }
  return createHash('sha256').update(token).digest('hex');
}

async function lockReservation(tx, orderId, packageId) {
  // The reservation code locks Package before updating Orders for that package.
  const [pack] = await tx.$queryRaw`
    SELECT id, title, "businessId", "pickupEnd", status::text AS status
    FROM "Package" WHERE id = ${packageId}::uuid FOR UPDATE
  `;
  const [order] = await tx.$queryRaw`
    SELECT * FROM "Order" WHERE id = ${orderId}::uuid FOR UPDATE
  `;
  const [{ now }] = await tx.$queryRaw`SELECT clock_timestamp() AS now`;
  return { pack, order, now };
}

function reservationIsUsable(order, pack, now, minimumMs = 0) {
  return order && pack && order.packageId === pack.id &&
    payableTypes.includes(order.type) && order.status === 'PENDING_PAYMENT' &&
    order.quantity > 0 && order.totalPrice > 0 && pack.status !== 'EXPIRED' &&
    Math.min(order.reservationExpiresAt.getTime(), pack.pickupEnd.getTime()) - now.getTime() > minimumMs;
}

export async function reservePaymentAttempt(db, { orderId, userId, paymentMethod = 'CARD' }, { inspectBank = false, existingOnly = false } = {}) {
  if (!uuid(orderId) || !uuid(userId)) throw paymentError('NOT_FOUND');
  return db.$transaction(async tx => {
    const reference = await tx.order.findFirst({
      where: { id: orderId, userId }, select: { packageId: true }
    });
    if (!reference) throw paymentError('NOT_FOUND');
    const { order, pack, now } = await lockReservation(tx, orderId, reference.packageId);
    if (order?.userId !== userId) throw paymentError('NOT_FOUND');
    const demo = process.env.APP_ENV === 'demo';
    const bank = demo && process.env.DEMO_BANK_TRANSFER_ENABLED === 'true';
    if ((order.paymentMethod ?? 'CARD') !== paymentMethod ||
        !(paymentMethod === 'CARD' || (bank && paymentMethod === 'BANK_TRANSFER'))) {
      throw paymentError('CHECKOUT_UNAVAILABLE');
    }
    const identity = [{ phoneVerified: true, phone: { not: null } }];
    if (demo) identity.push({ loginEmail: { not: '' } });
    const user = await tx.user.findFirst({
      where: { id: userId, deletedAt: null, OR: identity },
      select: { id: true }
    });
    if (!user || !pack) throw paymentError('CHECKOUT_UNAVAILABLE');
    if (order.status === 'EXPIRED' || (order.status === 'PENDING_PAYMENT' &&
        (pack.status === 'EXPIRED' || order.reservationExpiresAt <= now || pack.pickupEnd <= now))) {
      throw paymentError('RESERVATION_EXPIRED');
    }
    if (!reservationIsUsable(order, pack, now)) throw paymentError('CHECKOUT_UNAVAILABLE');
    if (!existingOnly && paymentMethod === 'CARD' && !reservationIsUsable(order, pack, now, minimumCheckoutMs)) {
      throw paymentError('RESERVATION_TOO_SHORT');
    }
    const active = await tx.paymentAttempt.findFirst({
      where: { orderId, state: { in: ['INITIALIZING', 'OPEN'] } }, select: { id: true, state: true, tokenDigest: true, amountKurus: true }
    });
    if ((existingOnly || (inspectBank && paymentMethod === 'BANK_TRANSFER')) && active?.state === 'OPEN' &&
        active.amountKurus === order.totalPrice) {
      return { existing: active, deadline: Math.min(+order.reservationExpiresAt, +pack.pickupEnd), now: +now };
    }
    if (existingOnly) throw paymentError('CHECKOUT_UNAVAILABLE');
    if (active) throw paymentError('CHECKOUT_IN_PROGRESS');
    // Validate local prerequisites under the existing package lock, before INITIALIZING.
    if (!pack.title?.trim()) throw paymentError('CHECKOUT_UNAVAILABLE');
    const attempt = await tx.paymentAttempt.create({
      data: { orderId: order.id, amountKurus: order.totalPrice }
    });
    return { ...attempt, title: pack.title };
  });
}

export async function bindCheckoutToken(db, attemptId, token) {
  const tokenDigest = digestToken(token);
  const changed = await db.paymentAttempt.updateMany({
    where: { id: attemptId, state: 'INITIALIZING' }, data: { state: 'OPEN', tokenDigest }
  });
  if (changed.count === 1) return;
  const attempt = await db.paymentAttempt.findUnique({ where: { id: attemptId } });
  if (attempt?.tokenDigest !== tokenDigest) throw paymentError('CHECKOUT_UNAVAILABLE');
}

export async function processPaymentToken(db, provider, token) {
  const attempt = await db.paymentAttempt.findUnique({
    where: { tokenDigest: digestToken(token) }, include: { order: { select: { packageId: true } } }
  });
  if (!attempt) throw paymentError('NOT_FOUND');
  if (attempt.state !== 'OPEN') return attempt.state;

  // Retrieve is a read-only provider operation. Never keep stock locks during network I/O.
  const result = await provider.verify({
    orderId: attempt.orderId, attemptId: attempt.id, amountKurus: attempt.amountKurus, token
  });
  if (result.status === 'FAILED') {
    // Only the authenticated retrieve adapter can produce this terminal outcome.
    await db.paymentAttempt.updateMany({
      where: { id: attempt.id, state: 'OPEN' }, data: { state: 'FAILED' }
    });
    return (await db.paymentAttempt.findUniqueOrThrow({ where: { id: attempt.id } })).state;
  }
  if (result.status !== 'SUCCEEDED') return result.status;

  return db.$transaction(async tx => {
    const { order, pack, now } = await lockReservation(tx, attempt.orderId, attempt.order.packageId);
    const current = await tx.paymentAttempt.findUniqueOrThrow({ where: { id: attempt.id } });
    if (current.state !== 'OPEN') {
      if (current.paymentId !== result.paymentId) throw paymentError('IYZICO_UNVERIFIED');
      return current.state;
    }

    // A live PENDING_PAYMENT order under the package lock still owns its reserved units.
    const canApply = reservationIsUsable(order, pack, now) && order.totalPrice === current.amountKurus;
    const state = canApply ? 'APPLIED' : 'REVERSAL_REQUIRED';
    await tx.paymentAttempt.update({
      where: { id: current.id }, data: { state, paymentId: result.paymentId }
    });

    if (canApply) {
      await tx.order.update({ where: { id: order.id }, data: { status: 'PAID' } });
      if (order.type === 'DONATION') {
        await tx.suspendedMeal.createMany({
          data: Array.from({ length: order.quantity }, () => ({
            donationOrderId: order.id, businessId: pack.businessId, createdAt: now
          }))
        });
      }
    } else {
      // Leave expiry and stock release with the reservation service.
      await tx.paymentReversal.create({ data: { attemptId: current.id } });
    }

    await tx.paymentItem.createMany({
      data: result.itemTransactions.map(item => ({
        attemptId: current.id, itemId: item.itemId, paymentTransactionId: item.paymentTransactionId,
        amountKurus: item.amountKurus
      }))
    });
    return state;
  });
}

export async function claimPaymentReversal(db, attemptId) {
  const changed = await db.paymentReversal.updateMany({
    where: { attemptId, state: 'REQUIRED' }, data: { state: 'IN_PROGRESS' }
  });
  return changed.count === 1;
}
