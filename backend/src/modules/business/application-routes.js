import { hasVerifiedIdentity } from '../auth/identity-policy.js';
import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';

const text = z.string().trim().min(1).refine(value => !value.includes('\0'));
const application = z.strictObject({
  name: text, address: text,
  category: z.enum(['BAKERY', 'CAFE', 'RESTAURANT', 'MARKET']),
  neighborhoodId: z.guid(), lat: z.number().min(-90).max(90), lng: z.number().min(-180).max(180)
});
const invalid = { code: 'VALIDATION_ERROR', message: 'Başvuru bilgilerini kontrol edin.' };
const denied = { code: 'FORBIDDEN', message: 'Doğrulanmış işletme hesabı gerekiyor.' };

export function createApplicationRouter(db, authenticate, env = process.env) {
  const router = express.Router();
  router.post('/apply', authenticate, express.json({ limit: '4kb' }), async (req, res) => {
    const ownerId = req.user.id;
    if (req.user.role !== 'BUSINESS') return res.status(403).json(denied);
    const input = application.safeParse(req.body);
    if (!input.success) return res.status(400).json(invalid);

    const status = await db.$transaction(async tx => {
      // Serialize submissions even before the first Business row exists.
      const [owner] = await tx.$queryRaw`
        SELECT id, "phoneVerified", "loginEmail" FROM "User" WHERE id = ${ownerId}::uuid AND role = 'BUSINESS'
          AND "deletedAt" IS NULL FOR UPDATE`;
      if (!hasVerifiedIdentity(owner, env)) return 403;
      const current = await tx.business.findFirst({
        where: { ownerId, status: { in: ['PENDING', 'APPROVED'] } }, select: { id: true }
      });
      if (current) return 409;
      // The staging role has SELECT only on Neighborhood. The FK protects the insert.
    const [area] = await tx.$queryRaw`
        SELECT id FROM "Neighborhood" WHERE id = ${input.data.neighborhoodId}::uuid`;
      if (!area) return 400;
      await tx.business.create({ data: { ...input.data, ownerId, status: 'PENDING' } });
      return 202;
    });
    if (status === 202) return res.status(status).end();
    if (status === 409) return res.status(status).json({
      code: 'BUSINESS_APPLICATION_EXISTS', message: 'Bekleyen başvurunuz veya onaylı işletmeniz var.'
    });
    return res.status(status).json(status === 403 ? denied : invalid);
  });
  router.use(authErrorHandler);
  return router;
}
