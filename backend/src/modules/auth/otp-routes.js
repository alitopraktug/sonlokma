import { authErrorHandler, createAuthRouter } from './auth-http.js';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { createOtpService } from './otp-service.js';
import { createSmsConfig } from './sms-delivery.js';
import { createEmailConfig } from './email-delivery.js';
import { createReviewOtpConfig } from './review-otp-config.js';

const identity = { phone: z.string().regex(/^\+[1-9][0-9]{7,14}$/).optional(),
  email: z.string().trim().toLowerCase().pipe(z.email().max(254)).optional() };
const oneIdentity = input => Boolean(input.phone) !== Boolean(input.email);
const phoneInput = z.strictObject(identity).refine(oneIdentity);
const verifyInput = z.strictObject({ ...identity, code: z.string().regex(/^[0-9]{6}$/),
  name: z.string().trim().min(1).max(120).optional(), kvkkAccepted: z.boolean().optional(),
  role: z.enum(['CUSTOMER', 'BUSINESS']).optional() }).refine(oneIdentity);
const invalidInput = { code: 'VALIDATION_ERROR', message: 'Gönderilen bilgileri kontrol edin.' };

export function createConfiguredOtpService({ db, env = process.env } = {}) {
  const { OTP_SECRET, JWT_SECRET } = env;
  if (!OTP_SECRET || OTP_SECRET.length < 32 ||
      !JWT_SECRET || JWT_SECRET.length < 32 || JWT_SECRET === OTP_SECRET) return null;
  const sms = createSmsConfig(env);
  const review = createReviewOtpConfig(env);
  const email = createEmailConfig(env);
  if (!sms && !review && !email) return null;
  return createOtpService({ db: db ?? new PrismaClient(), otpSecret: OTP_SECRET, jwtSecret: JWT_SECRET,
    sendSms: sms?.sendSms, smsTimeoutMs: sms?.timeoutMs,
    sendEmail: email?.sendEmail, emailTimeoutMs: email?.timeoutMs, review });
}

export function createOtpRouter(service) {
  const router = createAuthRouter();
  function handle(schema, method) {
    return async (req, res) => {
      const input = schema.safeParse(req.body);
      if (!input.success) return res.status(400).json(invalidInput);
      service ??= createConfiguredOtpService();
      if (!service) return res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: input.data.email ? 'E-posta hizmeti hazır değil.' : 'SMS hizmeti hazır değil.' });
      const result = await service[method](input.data);
      if (result.retryAfter) res.set('Retry-After', String(result.retryAfter));
      if (result.status === 204) return res.status(204).end();
      res.status(result.status).json(result.body);
    };
  }
  router.post('/send', handle(phoneInput, 'send'));
  router.post('/verify', handle(verifyInput, 'verify'));
  router.use(authErrorHandler);
  return router;
}
