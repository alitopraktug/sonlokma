import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { dailySummary } from './daily-summary.js';

const query = z.strictObject({ date: z.iso.date() });
const denied = { code: 'FORBIDDEN', message: 'Onaylı işletme hesabı gerekiyor.' };

export function createSummaryRouter(db, authenticate, env = process.env) {
  const router = express.Router();
  router.get('/daily-summary', authenticate, async (req, res) => {
    res.set('Cache-Control', 'no-store');
    if (req.user.role !== 'BUSINESS') return res.status(403).json(denied);
    const input = query.safeParse(req.query);
    if (!input.success) {
      return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Geçerli bir gün seçin.' });
    }
    const summary = await dailySummary(db, req.user.id, input.data.date, env);
    if (!summary) return res.status(403).json(denied);
    res.json(summary);
  });
  router.use(authErrorHandler);
  return router;
}
