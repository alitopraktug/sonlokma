import { createIyzicoCheckout } from './iyzico-checkout.js';
import { bindCheckoutToken, reservePaymentAttempt } from './payment-store.js';

function failure(code) {
  return Object.assign(new Error(code), { code });
}

// Internal only. The caller must supply trusted, prevalidated profile data once #49 is agreed.
export async function startCheckout(db, { orderId, userId }, profile, provider = createIyzicoCheckout()) {
  if (!profile?.buyer || !profile.billingAddress || !profile.shippingAddress) {
    throw failure('IYZICO_INPUT');
  }
  const attempt = await reservePaymentAttempt(db, { orderId, userId });
  let result;
  try {
    const order = await db.order.findUniqueOrThrow({
      where: { id: attempt.orderId }, select: { package: { select: { title: true } } }
    });
    result = await provider.initialize({
      buyer: profile.buyer, billingAddress: profile.billingAddress, shippingAddress: profile.shippingAddress,
      title: order.package.title, orderId: attempt.orderId, attemptId: attempt.id,
      amountKurus: attempt.amountKurus
    });
    await bindCheckoutToken(db, attempt.id, result.token);
  } catch {
    // A timeout can hide an accepted payment session. Keep the active lock for reconciliation.
    // Never propagate the provider payload, buyer data or a token-bearing database error.
    throw failure('IYZICO_UNAVAILABLE');
  }
  return { paymentPageUrl: result.paymentPageUrl };
}
