import express from 'express';
import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { createOtpService } from './otp-service.js';

const phoneInput = z.object({ phone: z.string().regex(/^\+[1-9][0-9]{7,14}$/) });
const verifyInput = phoneInput.extend({ code: z.string().regex(/^[0-9]{6}$/),
  name: z.string().trim().min(1).max(120).optional(), kvkkAccepted: z.boolean().optional(),
  role: z.enum(['CUSTOMER', 'BUSINESS']).optional() });
const invalidInput = { code: 'VALIDATION_ERROR', message: 'Gönderilen bilgileri kontrol edin.' };

function developmentService() {
  const { NODE_ENV, OTP_SECRET, JWT_SECRET } = process.env;
  if (NODE_ENV !== 'development' || !OTP_SECRET || OTP_SECRET.length < 32 ||
      !JWT_SECRET || JWT_SECRET.length < 32 || JWT_SECRET === OTP_SECRET) return null;
  return createOtpService({ db: new PrismaClient(), otpSecret: OTP_SECRET, jwtSecret: JWT_SECRET,
    sendSms: (_phone, code) => console.info('[Yerel geliştirme SMS] •••' + _phone.slice(-4) + ' ' + code) });
}

export function createOtpRouter(service) {
  const router = express.Router();
  router.use((_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
  router.use(express.json({ limit: '4kb' }));
  function handle(schema, method) {
    return async (req, res) => {
      const input = schema.safeParse(req.body);
      if (!input.success) return res.status(400).json(invalidInput);
      service ??= developmentService();
      if (!service) return res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: 'SMS hizmeti hazır değil.' });
      const result = await service[method](input.data);
      if (result.retryAfter) res.set('Retry-After', String(result.retryAfter));
      if (result.status === 204) return res.status(204).end();
      res.status(result.status).json(result.body);
    };
  }
  router.post('/send', handle(phoneInput, 'send'));
  router.post('/verify', handle(verifyInput, 'verify'));
  router.use((err, _req, res, next) => {
    if (res.headersSent) return next(err);
    if (err.status >= 400 && err.status < 500) return res.status(err.status).json(invalidInput);
    res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: 'Geçici olarak hizmet verilemiyor.' });
  });
  return router;
}
