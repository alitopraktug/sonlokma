import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { bankTransferEnabled, reserveOrder } from '../orders/order-service.js';
import { cursorPage, pageCursor, pageLimit } from '../page-cursor.js';
import { claimMeal } from './suspended-meals-service.js';

const id = z.guid().transform(value => value.toLowerCase());
const donation = z.object({ packageId: id, quantity: z.number().int().min(1).max(10),
  paymentMethod: z.enum(['CARD', 'BANK_TRANSFER']).default('CARD') });
const claim = z.object({ businessId: id });
const pageQuery = z.object({ cursor: pageCursor, limit: pageLimit });
const invalid = { code: 'VALIDATION_ERROR', message: 'Askı bilgilerini kontrol edin.' };
const mealFields = { id: true, businessId: true, donationOrderId: true, status: true,
  createdAt: true, claimedAt: true };

export function createSuspendedMealsRouter(db, authenticate, authenticateClaim, clock = Date.now,
  { allowBankTransfer = bankTransferEnabled() } = {}) {
  const router = express.Router();
  const json = express.json({ limit: '4kb' });

  router.post('/donations', authenticate, json, async (req, res) => {
    const input = donation.safeParse(req.body);
    const key = id.safeParse(req.get('Idempotency-Key'));
    if (!input.success || !key.success) return res.status(400).json(invalid);
    const result = await reserveOrder(db, {
      ...input.data, type: 'DONATION', userId: req.user.id, idempotencyKey: key.data
    }, clock, { allowBankTransfer });
    return res.status(result.status).json(result.body);
  });

  router.get('/donations/me', authenticate, async (req, res) => {
    const input = pageQuery.safeParse(req.query);
    if (!input.success) return res.status(400).json(invalid);
    const { cursor, limit } = input.data;
    const owner = { donationOrder: { userId: req.user.id, type: 'DONATION' } };
    const [counts, meals] = await db.$transaction([
      db.suspendedMeal.groupBy({ by: ['status'], where: owner, _count: { _all: true } }),
      db.suspendedMeal.findMany({
        where: {
          ...owner,
          ...(cursor && { OR: [
            { createdAt: { lt: cursor.time } },
            { createdAt: cursor.time, id: { lt: cursor.id } }
          ] })
        },
        select: mealFields,
        orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
        take: limit + 1
      })
    ], { isolationLevel: 'RepeatableRead' });
    const claimed = counts.find(row => row.status === 'CLAIMED')?._count._all ?? 0;
    const pending = counts.find(row => row.status === 'AVAILABLE')?._count._all ?? 0;
    return res.json({ total: claimed + pending, claimed, pending, ...cursorPage(meals, limit, 'createdAt') });
  });

  router.post('/suspended/claim', authenticateClaim, json, async (req, res) => {
    const input = claim.safeParse(req.body);
    const key = id.safeParse(req.get('Idempotency-Key'));
    if (!input.success || !key.success) return res.status(400).json(invalid);
    const result = await claimMeal(db, { ...input.data, userId: req.user.id, idempotencyKey: key.data }, clock);
    return res.status(result.status).json(result.body);
  });

  router.use(authErrorHandler);
  return router;
}
