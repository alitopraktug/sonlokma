import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { openDemoCheckout, readDemoPayment, settleDemoPayment } from './demo-payment.js';
import { demoPaymentPage } from './demo-payment-page.js';

const tokenPattern = /^[a-f0-9]{64}$/;
const pageHeaders = {
  'Cache-Control': 'no-store',
  'Content-Security-Policy':
    "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
  'Referrer-Policy': 'no-referrer',
  'X-Content-Type-Options': 'nosniff'
};

// Mount under /api/v1 only while demoPaymentEnabled() is true.
export function createDemoPaymentRouter(db, authenticate, host) {
  const router = express.Router();

  router.post('/orders/:id/checkout', authenticate, async (req, res) => {
    res.set('Cache-Control', 'no-store');
    const id = z.guid().safeParse(req.params.id);
    if (!id.success) return res.status(404).json({ code: 'NOT_FOUND', message: 'Sipariş bulunamadı.' });
    const result = await openDemoCheckout(db, { orderId: id.data.toLowerCase(), userId: req.user.id }, host);
    return res.status(result.status).json(result.body);
  });

  const show = (res, payment) =>
    res.status(payment ? 200 : 404).set(pageHeaders).type('html').send(demoPaymentPage(payment));

  router.get('/payments/demo/:token', async (req, res) => {
    const { token } = req.params;
    show(res, tokenPattern.test(token) ? await readDemoPayment(db, token) : null);
  });

  router.post('/payments/demo/:token',
    express.urlencoded({ extended: false, limit: '1kb', parameterLimit: 4 }), async (req, res) => {
      const { token } = req.params;
      if (!tokenPattern.test(token)) return show(res, null);
      const choice = req.body?.sonuc;
      // Anything except the two buttons leaves the payment untouched.
      const payment = ['onay', 'ret'].includes(choice)
        ? await settleDemoPayment(db, token, choice === 'onay') : await readDemoPayment(db, token);
      return show(res, payment);
    });

  router.use(authErrorHandler);
  return router;
}
