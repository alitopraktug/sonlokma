import { createIyzicoCheckout } from './iyzico-checkout.js';
import { bindCheckoutToken, reservePaymentAttempt } from './payment-store.js';

function failure(code) {
  return Object.assign(new Error(code), { code });
}

// Internal only. The caller must supply trusted, prevalidated profile data once #49 is agreed.
export async function startCheckout(db, { orderId, userId }, profile, provider = createIyzicoCheckout()) {
  // Snapshot only the approved internal fields. No attempt exists on local failures.
  let details;
  try {
    const { buyer, billingAddress, shippingAddress } = profile;
    details = JSON.parse(JSON.stringify({ buyer, billingAddress, shippingAddress }));
    if (!details.buyer || !details.billingAddress || !details.shippingAddress ||
        typeof provider?.initialize !== 'function') throw failure('IYZICO_INPUT');
  } catch {
    throw failure('IYZICO_INPUT');
  }
  const attempt = await reservePaymentAttempt(db, { orderId, userId });
  try {
    const result = await provider.initialize({
      ...details, title: attempt.title, orderId: attempt.orderId, attemptId: attempt.id,
      amountKurus: attempt.amountKurus
    });
    await bindCheckoutToken(db, attempt.id, result.token);
    return { paymentPageUrl: result.paymentPageUrl };
  } catch {
    // After handoff even an apparent input error may hide a live provider session.
    // Keep INITIALIZING until reconciliation. Never expose provider or database details.
    throw failure('IYZICO_UNAVAILABLE');
  }
}
