import { Buffer } from 'node:buffer';
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { URL } from 'node:url';

const sandbox = 'https://sandbox-api.iyzipay.com';
const initializePath = '/payment/iyzipos/checkoutform/initialize/auth/ecom';
const retrievePath = '/payment/iyzipos/checkoutform/auth/ecom/detail';
const currency = 'TRY';

function paymentError(code) {
  return Object.assign(new Error(code), { code });
}

const opaque = value => typeof value === 'string' && /^[a-z0-9_-]{1,128}$/i.test(value);
const hmac = (key, value) => createHmac('sha256', key).update(value).digest('hex');

function checkSignature(key, signature, fields) {
  if (typeof signature !== 'string' || !/^[a-f0-9]{64}$/i.test(signature) ||
      !timingSafeEqual(Buffer.from(signature, 'hex'), Buffer.from(hmac(key, fields.join(':')), 'hex'))) {
    throw paymentError('IYZICO_UNVERIFIED');
  }
}

function formatAmount(amountKurus) {
  if (!Number.isInteger(amountKurus) || amountKurus <= 0 || amountKurus > 2_147_483_647) {
    throw paymentError('IYZICO_INPUT');
  }
  const digits = String(amountKurus).padStart(3, '0');
  return digits.slice(0, -2) + '.' + digits.slice(-2);
}

function normalizedAmount(value) {
  if (typeof value !== 'string' && typeof value !== 'number') return null;
  const parts = /^(0|[1-9]\d{0,7})(?:\.(\d{1,16}))?$/.exec(String(value));
  if (!parts) return null;
  const fraction = parts[2]?.replace(/0+$/, '');
  return fraction ? parts[1] + '.' + fraction : parts[1];
}

function refundableItems(items, expectedKurus) {
  if (!Array.isArray(items) || items.length === 0) throw paymentError('IYZICO_UNVERIFIED');

  const references = new Set();
  let totalKurus = 0;
  const result = items.map(item => {
    const amount = normalizedAmount(item?.paidPrice);
    const [lira, fraction = ''] = amount?.split('.') ?? [];
    if (!opaque(item?.itemId) || !opaque(item?.paymentTransactionId) ||
        references.has(item.paymentTransactionId) || !amount || fraction.length > 2) {
      throw paymentError('IYZICO_UNVERIFIED');
    }
    const amountKurus = Number(lira + fraction.padEnd(2, '0'));
    if (amountKurus <= 0 || amountKurus > expectedKurus - totalKurus) {
      throw paymentError('IYZICO_UNVERIFIED');
    }
    references.add(item.paymentTransactionId);
    totalKurus += amountKurus;
    return { itemId: item.itemId, paymentTransactionId: item.paymentTransactionId, amountKurus };
  });
  if (totalKurus !== expectedKurus) throw paymentError('IYZICO_UNVERIFIED');
  return result;
}

function httpsUrl(value) {
  const url = typeof value === 'string' && URL.parse(value);
  return url?.protocol === 'https:' && !url.username && !url.password && !url.hash ? url : null;
}

export function createIyzicoCheckout(env = process.env, request = fetch) {
  const { IYZICO_API_KEY: apiKey, IYZICO_SECRET_KEY: secretKey, IYZICO_CALLBACK_URL: callbackUrl } = env;
  if (!apiKey?.trim() || !secretKey?.trim() || !httpsUrl(callbackUrl)) {
    throw paymentError('IYZICO_CONFIG');
  }

  async function post(path, payload) {
    const body = JSON.stringify(payload);
    const random = randomBytes(16).toString('hex');
    const signature = hmac(secretKey, random + path + body);
    const authorization = Buffer.from(`apiKey:${apiKey}&randomKey:${random}&signature:${signature}`).toString('base64');
    try {
      const response = await request(sandbox + path, {
        method: 'POST', redirect: 'error', signal: globalThis.AbortSignal.timeout(10_000), body,
        headers: {
          Authorization: 'IYZWSv2 ' + authorization,
          'Content-Type': 'application/json',
          'x-iyzi-rnd': random
        }
      });
      if (!response.ok) throw paymentError('IYZICO_UNAVAILABLE');
      return await response.json();
    } catch {
      throw paymentError('IYZICO_UNAVAILABLE');
    }
  }

  return {
    // These inputs come from an authorized order snapshot and approved buyer data.
    async initialize({ orderId, attemptId, amountKurus, title, buyer, billingAddress, shippingAddress }) {
      const price = formatAmount(amountKurus);
      if (!opaque(orderId) || !opaque(attemptId) || typeof title !== 'string' || !title.trim() ||
          !buyer || !billingAddress || !shippingAddress) throw paymentError('IYZICO_INPUT');

      const data = await post(initializePath, {
        locale: 'tr', conversationId: attemptId, basketId: orderId, price, paidPrice: price,
        currency, paymentGroup: 'PRODUCT', callbackUrl, enabledInstallments: [1],
        buyer, billingAddress, shippingAddress,
        basketItems: [{ id: orderId, name: title, category1: 'Food', itemType: 'PHYSICAL', price }]
      });
      if (data?.status !== 'success' || data.conversationId !== attemptId || !opaque(data.token)) {
        throw paymentError('IYZICO_UNVERIFIED');
      }
      checkSignature(secretKey, data.signature, [data.conversationId, data.token]);
      if (!httpsUrl(data.paymentPageUrl)) throw paymentError('IYZICO_UNVERIFIED');
      return { token: data.token, paymentPageUrl: data.paymentPageUrl };
    },

    // Load the attempt by its stored token before invoking this method.
    async verify({ orderId, attemptId, amountKurus, token }) {
      const expected = normalizedAmount(formatAmount(amountKurus));
      if (!opaque(orderId) || !opaque(attemptId) || !opaque(token)) throw paymentError('IYZICO_INPUT');
      const data = await post(retrievePath, { locale: 'tr', conversationId: attemptId, token });
      if (data?.status !== 'success' || data.token !== token || data.conversationId !== attemptId ||
          data.basketId !== orderId || data.currency !== currency ||
          normalizedAmount(data.price) !== expected || normalizedAmount(data.paidPrice) !== expected ||
          !opaque(data.paymentStatus) || !opaque(data.paymentId)) throw paymentError('IYZICO_UNVERIFIED');

      checkSignature(secretKey, data.signature, [
        data.paymentStatus, data.paymentId, data.currency, data.basketId, data.conversationId,
        normalizedAmount(data.paidPrice), normalizedAmount(data.price), data.token
      ]);
      if (data.paymentStatus === 'SUCCESS') {
        // The response signature authenticates the aggregate, not individual item fields.
        // Item references come from the same authenticated, server-to-server TLS response.
        return {
          status: 'SUCCEEDED', paymentId: data.paymentId,
          itemTransactions: refundableItems(data.itemTransactions, amountKurus)
        };
      }
      if (data.paymentStatus === 'FAILURE') return { status: 'FAILED' };
      return { status: 'PENDING' };
    }
  };
}
