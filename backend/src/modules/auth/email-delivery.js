import nodemailer from 'nodemailer';
import { z } from 'zod';
import { smsTimeoutMs, SmsDeliveryError } from './sms-delivery.js';
import { emailLoginEnabled } from './identity-policy.js';

export function createEmailConfig(env = process.env, createTransport = nodemailer.createTransport) {
  // Enabling the production channel never enables local console delivery.
  if (!emailLoginEnabled(env)) return null;
  const timeoutMs = smsTimeoutMs(env.EMAIL_OTP_TIMEOUT_MS);
  if (timeoutMs === null) return null;
  if (env.EMAIL_OTP_PROVIDER === 'console' && env.NODE_ENV === 'development') {
    return { timeoutMs, sendEmail: (_email, code) => console.info('[Yerel geliştirme OTP] ' + code) };
  }
  if (env.EMAIL_OTP_PROVIDER !== 'smtp') return null;
  const port = Number(env.SMTP_PORT);
  if (![465, 587].includes(port) || !/^[a-z0-9.-]+$/i.test(env.SMTP_HOST ?? '') ||
      !env.SMTP_USER || !env.SMTP_PASSWORD || !z.email().safeParse(env.SMTP_FROM).success) return null;

  return { timeoutMs, async sendEmail(email, code, { signal } = {}) {
    const transport = createTransport({
      host: env.SMTP_HOST, port, secure: port === 465, requireTLS: port === 587,
      auth: { user: env.SMTP_USER, pass: env.SMTP_PASSWORD },
      connectionTimeout: timeoutMs, greetingTimeout: timeoutMs, socketTimeout: timeoutMs,
      logger: false, debug: false, tls: { rejectUnauthorized: true }
    });
    const close = () => transport.close();
    try {
      if (signal?.aborted) throw new SmsDeliveryError('TIMEOUT');
      signal?.addEventListener('abort', close, { once: true });
      const info = await transport.sendMail({
        from: env.SMTP_FROM, to: email, subject: 'SonLokma giriş kodu',
        text: 'SonLokma doğrulama kodunuz: ' + code + '. Kod 3 dakika geçerlidir.'
      });
      if (signal?.aborted) throw new SmsDeliveryError('TIMEOUT');
      if (!info.accepted?.length) throw new SmsDeliveryError('REJECTED');
    } catch (err) {
      // Only a definitive all-recipient rejection releases the cooldown.
      // Unknown SMTP outcomes may already have delivered, so retain cooldown.
      throw new SmsDeliveryError(err instanceof SmsDeliveryError ? err.kind : 'UNKNOWN');
    } finally {
      signal?.removeEventListener('abort', close);
      transport.close();
    }
  } };
}
