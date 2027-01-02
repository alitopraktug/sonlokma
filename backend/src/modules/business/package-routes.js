import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { emailLoginEnabled, verifiedIdentityFilter } from '../auth/identity-policy.js';
import { pageLimit } from '../page-cursor.js';

const id = z.guid().transform(value => value.toLowerCase());
const int = z.number().int().min(0).max(2_147_483_647);
const instant = z.iso.datetime({ offset: true }).transform(value => new Date(value));
const input = z.object({
  title: z.string().trim().min(1),
  category: z.enum(['BAKERY', 'CAFE', 'RESTAURANT', 'MARKET']),
  originalPrice: int,
  price: int.min(1),
  quantity: int.min(1),
  pickupStart: instant,
  pickupEnd: instant,
  contentHints: z.array(z.string()).optional(),
  allergens: z.array(z.enum(['GLUTEN', 'CRUSTACEANS', 'EGGS', 'FISH', 'PEANUTS', 'SOY',
    'MILK', 'NUTS', 'CELERY', 'MUSTARD', 'SESAME', 'SULPHITES', 'LUPIN', 'MOLLUSCS'])).optional(),
  suspendable: z.boolean().optional(),
  photoUrl: z.url({ protocol: /^https?$/ }).nullable().optional()
}).refine(value => value.pickupStart < value.pickupEnd && value.price <= value.originalPrice);
const listQuery = z.object({ cursor: id.optional(), limit: pageLimit });
const businessFields = {
  id: true, name: true, category: true, lat: true, lng: true, address: true,
  _count: { select: { suspendedMeals: { where: { status: 'AVAILABLE' } } } }
};
const include = { business: { select: businessFields } };
const approvedOwner = (ownerId, env) => ({
  ownerId, status: 'APPROVED', owner: { deletedAt: null, role: 'BUSINESS', ...verifiedIdentityFilter(env) }
});
const invalid = { code: 'VALIDATION_ERROR', message: 'Paket bilgilerini kontrol edin.' };
const forbidden = { code: 'FORBIDDEN', message: 'Onaylı işletme hesabı gerekiyor.' };
const notFound = { code: 'NOT_FOUND', message: 'Paket bulunamadı.' };

function detail(row, now) {
  const { business: { address, _count, ...business }, ...pack } = row;
  return { ...pack, status: pack.pickupEnd <= now ? 'EXPIRED' : pack.status,
    address, business, distanceMeters: null, suspendedAvailable: _count.suspendedMeals };
}

export function createBusinessPackagesRouter(db, authenticate, clock = Date.now, { env = process.env } = {}) {
  const router = express.Router();
  const businessOnly = (req, res, next) => req.user.role === 'BUSINESS'
    ? next()
    : res.status(403).json(forbidden);
  const json = express.json({ limit: '16kb' });

  router.get('/packages', authenticate, businessOnly, async (req, res) => {
    const parsed = listQuery.safeParse(req.query);
    if (!parsed.success) return res.status(400).json(invalid);
    const { cursor, limit } = parsed.data;
    const business = approvedOwner(req.user.id, env);
    if (!await db.business.findFirst({ where: business, select: { id: true } })) {
      return res.status(403).json(forbidden);
    }
    const rows = await db.package.findMany({
      where: { business, ...(cursor && { id: { gt: cursor } }) },
      orderBy: { id: 'asc' }, take: limit + 1, include
    });
    const page = rows.slice(0, limit);
    const now = new Date(clock());
    return res.json({
      items: page.map(row => detail(row, now)),
      nextCursor: rows.length > limit ? page.at(-1).id : null
    });
  });

  router.post('/packages', authenticate, businessOnly, json, async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success || parsed.data.pickupEnd <= clock()) return res.status(400).json(invalid);
    const result = await db.$transaction(async tx => {
      const businesses = await tx.$queryRaw`
        SELECT b.id FROM "Business" b JOIN "User" u ON u.id = b."ownerId"
        WHERE u.id = ${req.user.id}::uuid AND u.role = 'BUSINESS'
          AND (u."phoneVerified" OR (${emailLoginEnabled(env)}::boolean AND u."loginEmail" IS NOT NULL)) AND u."deletedAt" IS NULL AND b.status = 'APPROVED'
        LIMIT 2 FOR SHARE OF b, u
      `;
      if (businesses.length !== 1) return null;
      const data = parsed.data;
      return tx.package.create({
        data: { ...data, businessId: businesses[0].id, available: data.quantity }, include
      });
    });
    if (!result) return res.status(403).json(forbidden);
    return res.status(201).json(detail(result, new Date(clock())));
  });

  async function mutate(req, res, data) {
    const parsed = id.safeParse(req.params.id);
    if (!parsed.success) return res.status(404).json(notFound);
    const packageId = parsed.data;
    const result = await db.$transaction(async tx => {
      const [pack] = await tx.$queryRaw`
        SELECT p.quantity, p.available, p.status::text AS status
        FROM "Package" p JOIN "Business" b ON b.id = p."businessId"
        JOIN "User" u ON u.id = b."ownerId"
        WHERE p.id = ${packageId}::uuid AND u.id = ${req.user.id}::uuid AND u.role = 'BUSINESS'
          AND (u."phoneVerified" OR (${emailLoginEnabled(env)}::boolean AND u."loginEmail" IS NOT NULL)) AND u."deletedAt" IS NULL AND b.status = 'APPROVED'
        FOR UPDATE OF p FOR SHARE OF b, u
      `;
      if (!pack) return { status: 404, body: notFound };
      if (!data) {
        await tx.package.update({ where: { id: packageId }, data: { status: 'EXPIRED' } });
        return { status: 204 };
      }
      const now = new Date(clock());
      const available = data.quantity - (pack.quantity - pack.available);
      if (available < 0 || data.pickupEnd <= now || pack.status === 'EXPIRED') {
        return { status: 400, body: invalid };
      }
      const updated = await tx.package.update({ where: { id: packageId },
        data: { ...data, available, status: available === 0 ? 'SOLD_OUT' : 'ACTIVE' }, include });
      return { status: 200, body: detail(updated, now) };
    });
    if (result.status === 204) return res.status(204).end();
    return res.status(result.status).json(result.body);
  }

  router.patch('/packages/:id', authenticate, businessOnly, json, async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success) return res.status(400).json(invalid);
    return mutate(req, res, parsed.data);
  });
  router.delete('/packages/:id', authenticate, businessOnly, (req, res) => mutate(req, res));
  router.use(authErrorHandler);
  return router;
}
