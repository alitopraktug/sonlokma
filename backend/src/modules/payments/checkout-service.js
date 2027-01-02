import { setTimeout } from 'node:timers';
import { createHash } from 'node:crypto';
import { URL } from 'node:url';
import { createIyzicoCheckout } from './iyzico-checkout.js';
import { bindCheckoutToken, reservePaymentAttempt } from './payment-store.js';

function failure(code) {
  return Object.assign(new Error(code), { code });
}

// Single-process demo only. Losing this cache must never cause a second charge.
// A token TTL by itself does not establish provider permission to reopen a page.
const pages = new Map();
function validatePage(result) {
  const page = typeof result.paymentPageUrl === 'string' && URL.parse(result.paymentPageUrl);
  if (page?.protocol !== 'https:' || page.origin !== 'https://sandbox-cpp.iyzipay.com' || page.username || page.password ||
      page.hash || page.searchParams.getAll('token').length !== 1 ||
      page.searchParams.get('token') !== result.token) throw failure('IYZICO_UNAVAILABLE');
}

function resume({ existing, now }, userId, orderId) {
  const page = pages.get(existing.id);
  if (!page || page.userId !== userId || page.orderId !== orderId ||
      page.digest !== existing.tokenDigest || page.until <= Math.max(now, Date.now())) {
    throw failure('CHECKOUT_IN_PROGRESS');
  }
  return { paymentPageUrl: page.url };
}

// Structural guard only. The buyer contract still requires provider approval.
function hasFields(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value) &&
    Object.values(value).some(field => typeof field === 'string' && field.trim().length > 0);
}

// Internal only. The caller must supply trusted, prevalidated profile data once #49 is agreed.
export async function startCheckout(db, { orderId, userId, paymentMethod = 'CARD' }, profile, provider) {
  // A bank reservation requires an explicit adapter. The default form is card-only.
  if (provider === undefined) {
    if (paymentMethod !== 'CARD') throw failure('CHECKOUT_UNAVAILABLE');
    provider = createIyzicoCheckout();
  }
  // Snapshot only the approved internal fields. No attempt exists on local failures.
  let details;
  try {
    const { buyer, billingAddress, shippingAddress } = profile;
    details = JSON.parse(JSON.stringify({ buyer, billingAddress, shippingAddress }));
    if (!Object.values(details).every(hasFields) || Object.keys(details).length !== 3 ||
        typeof provider?.initialize !== 'function') throw failure('IYZICO_INPUT');
  } catch {
    throw failure('IYZICO_INPUT');
  }
  const bank = paymentMethod === 'BANK_TRANSFER';
  const input = { orderId, userId, paymentMethod };
  const attempt = await reservePaymentAttempt(db, input, { inspectBank: bank });
  if (attempt.existing) return resume(attempt, userId, orderId);
  let result;
  try {
    result = await provider.initialize({
      ...details, paymentMethod, title: attempt.title, orderId: attempt.orderId, attemptId: attempt.id,
      amountKurus: attempt.amountKurus
    });
    await bindCheckoutToken(db, attempt.id, result.token);
    if (bank) validatePage(result);
  } catch {
    // After handoff even an apparent input error may hide a live provider session.
    // Keep INITIALIZING until reconciliation. Never expose provider or database details.
    throw failure('IYZICO_UNAVAILABLE');
  }
  // Re-lock after network I/O. Keep the callback binding even on late responses.
  const check = await reservePaymentAttempt(db, input, { existingOnly: true });
  if (check.existing.id !== attempt.id) throw failure('CHECKOUT_UNAVAILABLE');
  if (bank) {
    // Only an adapter with explicit reuse guarantees may supply this absolute millisecond deadline.
    const expiry = result.reusableUntil;
    if (expiry !== undefined) {
      const now = Math.max(check.now, Date.now());
      if (!Number.isSafeInteger(expiry) || expiry <= now) throw failure('CHECKOUT_UNAVAILABLE');
      const until = Math.min(expiry, check.deadline, now + 3600000);
      if (until <= now) throw failure('CHECKOUT_UNAVAILABLE');
      if (pages.size < 1000) {
        pages.set(attempt.id, { userId, orderId, until, url: result.paymentPageUrl,
          digest: createHash('sha256').update(result.token).digest('hex') });
        setTimeout(() => pages.delete(attempt.id), until - now).unref();
      }
    }
  }
  return { paymentPageUrl: result.paymentPageUrl };
}
