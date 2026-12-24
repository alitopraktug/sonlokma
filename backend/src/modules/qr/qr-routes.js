import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { issueQrTicket } from './qr-service.js';
import { verifyQrTicket } from './qr-verification.js';

const id = z.guid().transform(value => value.toLowerCase());

const verificationInput = z.strictObject({
  token: z.string().max(128).optional(),
  shortCode: z.string().max(16).optional()
}).refine(value =>
  (value.token !== undefined) !== (value.shortCode !== undefined)
);

export function createQrRouter(
  db,
  authenticate,
  getSecret = () => process.env.QR_SECRET,
  clock = Date.now,
  enqueuePickup
) {
  const router = express.Router();

  router.get('/orders/:id/qr', authenticate, async (req, res) => {
    const parsed = id.safeParse(req.params.id);

    if (!parsed.success) {
      return res.status(404).json({
        code: 'NOT_FOUND',
        message: 'Siparis bulunamadi.'
      });
    }

    const result = await issueQrTicket(db, {
      orderId: parsed.data,
      userId: req.user.id
    }, { secret: getSecret(), clock });

    return res.status(result.status).json(result.body);
  });

  router.post(
    '/business/orders/verify-qr',
    authenticate,
    express.json({ limit: '2kb' }),
    async (req, res) => {
      if (req.user.role !== 'BUSINESS') {
        return res.status(403).json({
          code: 'FORBIDDEN',
          message: 'Yetkisiz islem.'
        });
      }

      const parsed = verificationInput.safeParse(req.body);

      if (!parsed.success) {
        return res.status(400).json({
          code: 'QR_INVALID',
          message: 'QR kodu gecersiz.'
        });
      }

      const result = await verifyQrTicket(db, {
        userId: req.user.id,
        ...parsed.data
      }, { secret: getSecret(), clock, enqueuePickup });

      return res.status(result.status).json(result.body);
    }
  );

  router.use(authErrorHandler);

  return router;
}
