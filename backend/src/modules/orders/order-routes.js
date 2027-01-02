import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { cursorPage, pageCursor, pageLimit } from '../page-cursor.js';
import { bankTransferEnabled, orderFields, orderView, reserveOrder } from './order-service.js';

const id = z.guid().transform(value => value.toLowerCase());
const reservation = z.object({ packageId: id, quantity: z.number().int().min(1).max(2_147_483_647),
  paymentMethod: z.enum(['CARD', 'BANK_TRANSFER']).default('CARD') });
const listQuery = z.object({
  type: z.enum(['PURCHASE', 'DONATION', 'CLAIM']).optional(),
  cursor: pageCursor,
  limit: pageLimit
});
const invalid = { code: 'VALIDATION_ERROR', message: 'Sipariş bilgilerini kontrol edin.' };
const notFound = { code: 'NOT_FOUND', message: 'Sipariş bulunamadı.' };

export function createOrdersRouter(db, authenticate, clock = Date.now, { allowBankTransfer = bankTransferEnabled() } = {}) {
  const router = express.Router();

  router.post('/', authenticate, express.json({ limit: '4kb' }), async (req, res) => {
    const input = reservation.safeParse(req.body);
    const key = id.safeParse(req.get('Idempotency-Key'));
    if (!input.success || !key.success) return res.status(400).json(invalid);
    const result = await reserveOrder(db, { ...input.data, userId: req.user.id, idempotencyKey: key.data }, clock, { allowBankTransfer });
    return res.status(result.status).json(result.body);
  });

  router.get('/me', authenticate, async (req, res) => {
    const parsed = listQuery.safeParse(req.query);
    if (!parsed.success) return res.status(400).json(invalid);
    const { type, cursor, limit } = parsed.data;
    const rows = await db.order.findMany({
      where: {
        userId: req.user.id,
        type,
        ...(cursor && { OR: [
          { createdAt: { lt: cursor.time } },
          { createdAt: cursor.time, id: { lt: cursor.id } }
        ] })
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
      select: orderFields
    });
    const page = cursorPage(rows, limit, 'createdAt');
    const now = new Date(clock());
    return res.json({ ...page, items: page.items.map(order => orderView(order, now)) });
  });

  router.get('/:id', authenticate, async (req, res) => {
    const parsed = id.safeParse(req.params.id);
    if (!parsed.success) return res.status(404).json(notFound);
    const order = await db.order.findFirst({
      where: { id: parsed.data, userId: req.user.id },
      select: orderFields
    });
    if (!order) return res.status(404).json(notFound);
    return res.json(orderView(order, new Date(clock())));
  });

  router.use(authErrorHandler);
  return router;
}
