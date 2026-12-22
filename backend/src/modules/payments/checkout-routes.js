import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { startCheckout } from './checkout-service.js';

const conflicts = new Map([
  ['RESERVATION_EXPIRED', 'Rezervasyon süresi doldu.'],
  ['RESERVATION_TOO_SHORT', 'Ödeme başlatmak için yeterli süre kalmadı.'],
  ['CHECKOUT_IN_PROGRESS', 'Bu sipariş için ödeme işlemi devam ediyor.'],
  ['CHECKOUT_UNAVAILABLE', 'Ödeme başlatılamadı.']
]);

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

    try {
      const profile = await resolveProfile({ orderId, userId });
      const missingFields = ['buyer', 'billingAddress', 'shippingAddress'].filter(key =>
        !profile?.[key] || typeof profile[key] !== 'object' || Array.isArray(profile[key]) ||
        !Object.values(profile[key]).some(value => typeof value === 'string' && value.trim()));
      if (missingFields.length) return res.status(400).json({
        code: 'BUYER_INFO_REQUIRED', message: 'Eksik alıcı bilgileri bulunmaktadır.', missing: missingFields
      });
      const result = await startCheckout(db, { orderId, userId, paymentMethod }, profile, provider);
      return res.json(result);
    } catch (error) {
      if (error.code === 'IYZICO_UNAVAILABLE') {
        return res.status(503).json({ code: 'IYZICO_UNAVAILABLE', message: 'Ödeme hizmetine ulaşılamıyor.' });
      }
      if (error.code === 'NOT_FOUND') return res.status(404).json(missing);
      const code = error.code === 'IYZICO_INPUT' ? 'CHECKOUT_UNAVAILABLE' : error.code;
      if (conflicts.has(code)) return res.status(409).json({ code, message: conflicts.get(code) });
      throw error;
    }
  });
  router.use(authErrorHandler);
  return router;
}
