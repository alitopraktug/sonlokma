import { setTimeout, clearTimeout } from 'node:timers';

// Provider adapters must resolve only after the provider accepts the message,
// respect AbortSignal, and use SmsDeliveryError('REJECTED') for definite rejections.
export class SmsDeliveryError extends Error {
  constructor(kind = 'UNKNOWN') {
    super('SMS delivery failed');
    this.name = 'SmsDeliveryError';
    this.kind = ['REJECTED', 'TIMEOUT', 'UNKNOWN'].includes(kind) ? kind : 'UNKNOWN';
  }
}

const defaultTimeoutMs = 5_000;

export function smsTimeoutMs(value) {
  if (value === undefined || value === '') return defaultTimeoutMs;
  const n = Number(value);
  return Number.isInteger(n) && n >= 100 && n <= 30_000 ? n : null;
}

// No phone, code, provider response or credentials are included in errors/logs.
export async function deliverSms(sendSms, phone, code, timeoutMs = defaultTimeoutMs) {
  const controller = new globalThis.AbortController();
  let timer;
  try {
    await Promise.race([
      Promise.resolve().then(() => sendSms(phone, code, { signal: controller.signal })),
      new Promise((_, reject) => {
        timer = setTimeout(() => {
          reject(new SmsDeliveryError('TIMEOUT'));
          controller.abort();
        }, timeoutMs);
      })
    ]);
  } catch (err) {
    // Only an explicitly classified rejection is known not to have been sent.
    throw new SmsDeliveryError(err instanceof SmsDeliveryError ? err.kind : 'UNKNOWN');
  } finally {
    clearTimeout(timer);
  }
}

export function createSmsConfig(env = process.env, providers = {}) {
  const timeoutMs = smsTimeoutMs(env.SMS_TIMEOUT_MS);
  if (timeoutMs === null) return null;
  const provider = env.SMS_PROVIDER || (env.NODE_ENV === 'development' ? 'console' : '');
  if (provider === 'console') {
    if (env.NODE_ENV !== 'development') return null;
    return { timeoutMs, sendSms: (phone, code) => console.info('[Yerel geliştirme SMS] •••' + phone.slice(-4) + ' ' + code) };
  }
  // A real adapter factory is registered only once the company selects a provider.
  if (!Object.hasOwn(providers, provider) || typeof providers[provider] !== 'function') return null;
  const sendSms = providers[provider](env);
  return typeof sendSms === 'function' ? { timeoutMs, sendSms } : null;
}
