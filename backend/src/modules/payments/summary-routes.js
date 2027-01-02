import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { dailySummary } from './daily-summary.js';

import { pickupOrders, suspendedPool } from './business-reads.js';

const page = z.strictObject({
  cursor: z.guid().optional(),
  limit: z.string().regex(/^(?:[1-9][0-9]?|100)$/).transform(Number).default(20)
});
const query = z.strictObject({ date: z.iso.date() });
const denied = { code: 'FORBIDDEN', message: 'Onaylı işletme hesabı gerekiyor.' };

export function createSummaryRouter(db, authenticate, env = process.env) {
  const router = express.Router();
  function read(path, schema, load) {
    router.get(path, authenticate, async (req, res) => {
      res.set('Cache-Control', 'no-store');
      if (req.user.role !== 'BUSINESS') return res.status(403).json(denied);
      const input = schema.safeParse(req.query);
      if (!input.success) {
        return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Sorgu bilgilerini kontrol edin.' });
      }
      const result = await load(req.user.id, input.data);
      if (!result) return res.status(403).json(denied);
      res.json(result);
    });
  }
  read('/daily-summary', query, (id, { date }) => dailySummary(db, id, date, env));
  read('/orders', page, (id, params) => pickupOrders(db, id, params, env));
  read('/suspended', z.strictObject({}), id => suspendedPool(db, id, env));
  router.use(authErrorHandler);
  return router;
}
