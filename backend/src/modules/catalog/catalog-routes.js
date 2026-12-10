import { Prisma } from '@prisma/client';
import { Router } from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { cursorPage, pageCursor, pageLimit } from '../page-cursor.js';

const textFilter = z.string().trim().max(100).optional();
const neighborhoodQuery = z.object({ q: textFilter, city: textFilter });
const decimal = z.string().regex(/^-?\d+(?:\.\d+)?$/).transform(Number);
const positiveInt = z.string().regex(/^\d{1,10}$/).transform(Number);
const nearbyQuery = z.object({
  lat: decimal.pipe(z.number().min(-90).max(90)).optional(),
  lng: decimal.pipe(z.number().min(-180).max(180)).optional(),
  neighborhoodId: z.guid().optional(),
  radius: positiveInt.pipe(z.number().int().min(1).max(20_016_000)).default(2000),
  category: z.enum(['BAKERY', 'CAFE', 'RESTAURANT', 'MARKET']).optional(),
  maxPrice: positiveInt.pipe(z.number().int().max(2_147_483_647)).optional(),
  suspendedOnly: z.stringbool({ truthy: ['true'], falsy: ['false'] }).default(false),
  pickupAfter: z.iso.datetime({ offset: true }).transform(value => new Date(value)).optional(),
  cursor: pageCursor,
  limit: pageLimit
}).refine(({ lat, lng, neighborhoodId }) =>
  (lat === undefined) === (lng === undefined) && (lat !== undefined || Boolean(neighborhoodId)));

const invalid = { code: 'VALIDATION_ERROR', message: 'Arama bilgilerini kontrol edin.' };
const notFound = { code: 'NOT_FOUND', message: 'Paket bulunamadı.' };

// Reservations that have timed out are immediately visible as available stock.
// Their status and the physical stock counter are reconciled together on the next reservation.
const catalogFrom = now => Prisma.sql`
  FROM "Package" p
  JOIN "Business" b ON b.id = p."businessId" AND b.status = 'APPROVED'
  CROSS JOIN LATERAL (
    SELECT (p.available + COALESCE(SUM(o.quantity), 0))::integer AS available
    FROM "Order" o
    WHERE o."packageId" = p.id AND o.type IN ('PURCHASE', 'DONATION')
      AND o.status = 'PENDING_PAYMENT' AND o."reservationExpiresAt" <= ${now}
  ) stock
`;

const summaryColumns = Prisma.sql`
  p.id, p."businessId", p.title, p.category::text AS category, p."originalPrice", p.price, stock.available,
  p."pickupStart", p."pickupEnd", p."photoUrl", p."photoIsRepresentative",
  (SELECT COUNT(*)::integer FROM "SuspendedMeal" s
    WHERE s."businessId" = b.id AND s.status = 'AVAILABLE') AS "suspendedAvailable",
  json_build_object('id', b.id, 'name', b.name, 'category', b.category,
                    'lat', b.lat, 'lng', b.lng) AS business
`;

function findNearby(db, query, now) {
  const { lat, lng, neighborhoodId, radius, category, maxPrice, suspendedOnly, pickupAfter, cursor, limit } = query;
  const distance = neighborhoodId ? Prisma.sql`NULL::double precision` : Prisma.sql`
    12742000 * asin(sqrt(LEAST(1.0, GREATEST(0.0,
      power(sin(radians(b.lat - ${lat}) / 2), 2) +
      cos(radians(${lat})) * cos(radians(b.lat)) *
      power(sin(radians(b.lng - ${lng}) / 2), 2)
    ))))
  `;

  return db.$queryRaw`
    SELECT ${summaryColumns}, ROUND(distance.meters)::integer AS "distanceMeters"
    ${catalogFrom(now)}
    CROSS JOIN LATERAL (SELECT ${distance} AS meters) distance
    WHERE p.status IN ('ACTIVE', 'SOLD_OUT') AND p."pickupEnd" > ${now}
      AND stock.available > 0
      ${neighborhoodId ? Prisma.sql`AND b."neighborhoodId" = ${neighborhoodId}::uuid`
        : Prisma.sql`AND distance.meters <= ${radius}`}
      ${category ? Prisma.sql`AND p.category = ${category}::"Category"` : Prisma.empty}
      ${maxPrice !== undefined ? Prisma.sql`AND p.price <= ${maxPrice}` : Prisma.empty}
      ${pickupAfter ? Prisma.sql`AND p."pickupStart" >= ${pickupAfter}` : Prisma.empty}
      ${suspendedOnly ? Prisma.sql`AND EXISTS (
        SELECT 1 FROM "SuspendedMeal" s WHERE s."businessId" = b.id AND s.status = 'AVAILABLE'
      )` : Prisma.empty}
      ${cursor ? Prisma.sql`AND (p."pickupStart", p.id) > (${cursor.time}, ${cursor.id}::uuid)`
        : Prisma.empty}
    ORDER BY p."pickupStart", p.id
    LIMIT ${limit + 1}
  `;
}

export function createCatalogRouter(db, authenticate, clock = Date.now) {
  const router = Router();

  router.get('/neighborhoods', authenticate, async (req, res) => {
    const parsed = neighborhoodQuery.safeParse(req.query);
    if (!parsed.success) return res.status(400).json(invalid);
    const { q, city } = parsed.data;
    const neighborhoods = await db.neighborhood.findMany({
      where: {
        ...(q && { name: { contains: q.replace(/[\\%_]/g, '\\$&'), mode: 'insensitive' } }),
        ...(city && { city: { equals: city, mode: 'insensitive' } })
      },
      orderBy: [{ city: 'asc' }, { district: 'asc' }, { name: 'asc' }, { id: 'asc' }],
      select: { id: true, name: true, city: true, district: true, lat: true, lng: true }
    });
    return res.json(neighborhoods.map(({ lat, lng, ...row }) => ({ ...row, center: { lat, lng } })));
  });

  router.get('/packages/nearby', authenticate, async (req, res) => {
    const parsed = nearbyQuery.safeParse(req.query);
    if (!parsed.success) return res.status(400).json(invalid);
    const rows = await findNearby(db, parsed.data, new Date(clock()));
    return res.json(cursorPage(rows, parsed.data.limit, 'pickupStart'));
  });

  router.get('/packages/:id', authenticate, async (req, res) => {
    if (!z.guid().safeParse(req.params.id).success) return res.status(404).json(notFound);
    const now = new Date(clock());
    const [item] = await db.$queryRaw`
      SELECT ${summaryColumns}, NULL::integer AS "distanceMeters", b.address,
        p."contentHints", p.allergens::text[] AS allergens, p.quantity, p.suspendable,
        CASE WHEN p."pickupEnd" <= ${now} OR p.status = 'EXPIRED' THEN 'EXPIRED'
             WHEN stock.available = 0 THEN 'SOLD_OUT' ELSE 'ACTIVE' END AS status
      ${catalogFrom(now)}
      WHERE p.id = ${req.params.id}::uuid
    `;
    if (!item) return res.status(404).json(notFound);
    return res.json(item);
  });

  router.use(authErrorHandler);
  return router;
}
