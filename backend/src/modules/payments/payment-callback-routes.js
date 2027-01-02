import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { createIyzicoCheckout } from './iyzico-checkout.js';
import { processPaymentToken } from './payment-store.js';

const callback = z.object({ token: z.string().regex(/^[a-z0-9_-]{1,128}$/i) });
const invalid = { code: 'VALIDATION_ERROR', message: 'Ödeme bildirimi geçersiz.' };
const unavailable = { code: 'SERVICE_UNAVAILABLE', message: 'Ödeme bildirimi şu an doğrulanamıyor.' };

export function createPaymentCallbackRouter(db, getProvider = createIyzicoCheckout) {
  const router = express.Router();

  router.post('/callback', (_req, res, next) => {
    res.set('Cache-Control', 'no-store');
    next();
  }, express.urlencoded({ extended: false, limit: '4kb', parameterLimit: 16 }), async (req, res) => {
    const input = callback.safeParse(req.body);
    if (!input.success) return res.status(400).json(invalid);

    try {
      // Trust the signed server-to-server retrieve result, not fields in the callback form.
      const outcome = await processPaymentToken(db, getProvider(), input.data.token);
      if (['APPLIED', 'FAILED', 'REVERSAL_REQUIRED'].includes(outcome)) return res.status(200).end();
      return res.status(503).json(unavailable);
    } catch (error) {
      if (['NOT_FOUND', 'IYZICO_INPUT', 'IYZICO_UNVERIFIED'].includes(error.code)) {
        return res.status(400).json(invalid);
      }
      if (['IYZICO_CONFIG', 'IYZICO_UNAVAILABLE'].includes(error.code)) {
        return res.status(503).json(unavailable);
      }
      throw error;
    }
  });

  router.use(authErrorHandler);
  return router;
}
