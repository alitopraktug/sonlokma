import express from 'express';
import { z } from 'zod';
import { createAccessTokenMiddleware } from '../auth/access-token.js';
import { authErrorHandler } from '../auth/auth-http.js';
import { emailLoginEnabled } from '../auth/identity-policy.js';

const businessFields = { id: true, name: true, category: true, address: true, status: true };
const id = z.guid().transform(value => value.toLowerCase());
const query = z.object({
  cursor: id.optional(),
  limit: z.string().regex(/^\d{1,3}$/).transform(Number).pipe(z.number().int().min(1).max(100)).optional()
});
const choice = z.strictObject({ decision: z.enum(['APPROVED', 'REJECTED']) });
const forbidden = { status: 403, body: { code: 'FORBIDDEN', message: 'Yönetici yetkisi gerekli.' } };
const invalid = { status: 400, body: { code: 'VALIDATION_ERROR', message: 'Gönderilen bilgileri kontrol edin.' } };
const missing = { status: 404, body: { code: 'NOT_FOUND', message: 'İşletme bulunamadı.' } };
const reviewed = { status: 409, body: { code: 'BUSINESS_ALREADY_REVIEWED', message: 'İşletme daha önce incelendi.' } };

function send(response, { status, body }) {
  return response.status(status).json(body);
}

function withAdmin(db, env, operation) {
  return async (request, response) => {
    const result = await db.$transaction(async tx => {
      const [actor] = await tx.$queryRaw`
        SELECT id FROM "User"
        WHERE id = ${request.user.id}::uuid AND role = 'ADMIN'
          AND ("phoneVerified" OR (${emailLoginEnabled(env)}::boolean AND "loginEmail" IS NOT NULL)) AND "deletedAt" IS NULL
        FOR SHARE
      `;
      return actor ? operation(tx, request, actor.id) : forbidden;
    });
    return send(response, result);
  };
}

export function createAdminRouter(db, getSecret, { env = process.env } = {}) {
  const router = express.Router();
  router.use(createAccessTokenMiddleware(db, getSecret, { unverifiedStatus: 403, env }));
  router.use((request, response, next) => request.user.role === 'ADMIN' ? next() : send(response, forbidden));

  router.get('/pending', withAdmin(db, env, async (tx, request) => {
    const parsed = query.safeParse(request.query);
    if (!parsed.success) return invalid;
    const { cursor, limit = 20 } = parsed.data;
    const items = await tx.business.findMany({
      where: { status: 'PENDING', ...(cursor && { id: { gt: cursor } }) },
      orderBy: { id: 'asc' },
      take: limit + 1,
      select: businessFields
    });
    const more = items.length > limit;
    if (more) items.pop();
    return { status: 200, body: { items, nextCursor: more ? items.at(-1).id : null } };
  }));

  router.post('/:id/decision', express.json({ limit: '2kb' }), withAdmin(db, env, async (tx, request, actorId) => {
    const businessId = id.safeParse(request.params.id);
    const body = choice.safeParse(request.body);
    if (!businessId.success || !body.success) return invalid;
    const { decision } = body.data;
    const { count } = await tx.business.updateMany({
      where: { id: businessId.data, status: 'PENDING' },
      data: { status: decision }
    });
    const business = await tx.business.findUnique({ where: { id: businessId.data }, select: businessFields });
    if (!business) return missing;
    if (!count) return reviewed;

    // No RETURNING clause. The runtime role only needs permission to insert audit events.
    await tx.$executeRaw`
      INSERT INTO "AdminBusinessDecision" ("actorId", "businessId", "previousStatus", "nextStatus")
      VALUES (${actorId}::uuid, ${business.id}::uuid, 'PENDING', ${decision}::"BusinessStatus")
    `;
    return { status: 200, body: business };
  }));

  router.use((error, request, response, next) => {
    if (error.status === 413) return send(response, invalid);
    return authErrorHandler(error, request, response, next);
  });
  return router;
}
