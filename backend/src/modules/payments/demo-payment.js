import { createHash, randomBytes } from 'node:crypto';
import { processPaymentToken } from './payment-store.js';

const hostname = /^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
const digest = token => createHash('sha256').update(token).digest('hex');
const conflict = (code, message) => ({ status: 409, body: { code, message } });

// No money moves here. Both switches are required and live environments never set APP_ENV=demo.
export const demoPaymentEnabled = (env = process.env) =>
  env.APP_ENV === 'demo' && env.DEMO_PAYMENT_ENABLED === 'true' && hostname.test(env.DEMO_HOST ?? '');

function usable(order, pack, now) {
  return order.status === 'PENDING_PAYMENT' && pack.status !== 'EXPIRED' &&
    order.reservationExpiresAt > now && pack.pickupEnd > now;
}

// Returns a fresh one-time page address. Reopening replaces the previous address of the same attempt.
export async function openDemoCheckout(db, { orderId, userId }, host) {
  const missing = { status: 404, body: { code: 'NOT_FOUND', message: 'Sipariş bulunamadı.' } };
  return db.$transaction(async tx => {
    const reference = await tx.order.findFirst({
      where: { id: orderId, userId, type: { in: ['PURCHASE', 'DONATION'] } }, select: { packageId: true }
    });
    if (!reference) return missing;
    // Same lock order as reservations: Package first, then Order.
    const [pack] = await tx.$queryRaw`
      SELECT "pickupEnd", status::text AS status FROM "Package"
      WHERE id = ${reference.packageId}::uuid FOR UPDATE
    `;
    const [order] = await tx.$queryRaw`
      SELECT status::text AS status, "totalPrice", "reservationExpiresAt" FROM "Order"
      WHERE id = ${orderId}::uuid FOR UPDATE
    `;
    const [{ now }] = await tx.$queryRaw`SELECT clock_timestamp() AS now`;
    if (!['PENDING_PAYMENT', 'EXPIRED'].includes(order.status)) {
      return conflict('VALIDATION_ERROR', 'Bu sipariş için ödeme başlatılamaz.');
    }
    if (!usable(order, pack, now)) return conflict('RESERVATION_EXPIRED', 'Rezervasyon süresi doldu.');

    const token = randomBytes(32).toString('hex');
    const data = { state: 'OPEN', tokenDigest: digest(token) };
    const reopened = await tx.paymentAttempt.updateMany({
      where: { orderId, state: { in: ['INITIALIZING', 'OPEN'] } }, data
    });
    if (reopened.count === 0) {
      await tx.paymentAttempt.create({ data: { ...data, orderId, amountKurus: order.totalPrice } });
    }
    return { status: 200, body: { paymentPageUrl: `https://${host}/api/v1/payments/demo/${token}` } };
  });
}

// WAITING | PAID | DECLINED | EXPIRED, or null for an unknown or replaced address.
export async function readDemoPayment(db, token) {
  const attempt = await db.paymentAttempt.findUnique({
    where: { tokenDigest: digest(token) },
    include: { order: { include: { package: { select: { pickupEnd: true, status: true } } } } }
  });
  if (!attempt) return null;
  const { order, amountKurus, state } = attempt;
  const status = state === 'APPLIED' ? 'PAID' : state === 'FAILED' ? 'DECLINED' :
    state === 'OPEN' && usable(order, order.package, new Date()) ? 'WAITING' : 'EXPIRED';
  return { status, amountKurus };
}

export async function settleDemoPayment(db, token, approved) {
  const payment = await readDemoPayment(db, token);
  if (payment?.status !== 'WAITING') return payment;
  // The regular store applies the result, so orders, donations and replays behave as with a provider.
  const provider = { verify: async ({ orderId, attemptId, amountKurus }) => approved ? {
    status: 'SUCCEEDED', paymentId: 'demo-' + attemptId,
    itemTransactions: [{ itemId: orderId, paymentTransactionId: 'demo-' + attemptId, amountKurus }]
  } : { status: 'FAILED' } };
  await processPaymentToken(db, provider, token);
  return readDemoPayment(db, token);
}
