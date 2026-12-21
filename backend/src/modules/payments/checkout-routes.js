import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { startCheckout } from './checkout-service.js';

// Mount under /api/v1/orders only with an approved server-side profile resolver.
export function createCheckoutRouter(db, authenticate, resolveProfile, provider) {
  const router = express.Router();
  router.post('/:id/checkout', authenticate, async (req, res) => {
    res.set('Cache-Control', 'no-store');
    const id = z.guid().safeParse(req.params.id);
    const userId = req.user.id;
    const missing = { code: 'NOT_FOUND', message: 'Sipariş bulunamadı.' };
    if (!id.success) return res.status(404).json(missing);
    const orderId = id.data.toLowerCase();
    const order = await db.order.findFirst({
      where: { id: orderId, userId }, select: { paymentMethod: true }
    });
    if (!order) return res.status(404).json(missing);
    const paymentMethod = order.paymentMethod ?? 'CARD';
    const unavailable = { code: 'CHECKOUT_UNAVAILABLE', message: 'Ödeme başlatılamadı.' };
    try {
      const profile = await resolveProfile({ orderId, userId });
      if (!profile) return res.status(409).json(unavailable);
      const result = await startCheckout(db, { orderId, userId, paymentMethod }, profile, provider);
      return res.json(result);
    } catch (error) {
      if (error.code === 'IYZICO_UNAVAILABLE') {
        return res.status(503).json({ code: 'IYZICO_UNAVAILABLE', message: 'Ödeme hizmetine ulaşılamıyor.' });
      }
      if (error.code === 'NOT_FOUND') return res.status(404).json(missing);
      if (['CHECKOUT_IN_PROGRESS', 'CHECKOUT_UNAVAILABLE', 'IYZICO_INPUT'].includes(error.code)) {
        return res.status(409).json(unavailable);
      }
      throw error;
    }
  });
  router.use(authErrorHandler);
  return router;
}
