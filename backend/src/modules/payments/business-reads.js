import { Prisma } from '@prisma/client';
import { emailLoginEnabled } from '../auth/identity-policy.js';

// Resolve ownership in the same database snapshot as each read.
export function approvedBusiness(ownerId, env) {
  return Prisma.sql`
    SELECT b.id FROM "Business" b JOIN "User" u ON u.id = b."ownerId"
    WHERE u.id = ${ownerId}::uuid AND u.role = 'BUSINESS'
      AND (u."phoneVerified" OR (${emailLoginEnabled(env)}::boolean
        AND NULLIF(btrim(u."loginEmail"), '') IS NOT NULL))
      AND u."deletedAt" IS NULL AND b.status = 'APPROVED'
  `;
}

export async function pickupOrders(db, ownerId, { cursor, limit }, env) {
  const rows = await db.$queryRaw`
    WITH owned AS (${approvedBusiness(ownerId, env)}),
      today AS (SELECT date_trunc('day', CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul') AS start)
    SELECT page.* FROM owned b CROSS JOIN today
    LEFT JOIN LATERAL (
      SELECT o.id, o."packageId", o.quantity, o.type::text, o.status::text, p."pickupEnd"
      FROM "Order" o JOIN "Package" p ON p.id = o."packageId"
      WHERE p."businessId" = b.id AND o.status = 'PAID' AND o.type IN ('PURCHASE', 'CLAIM')
        AND p."pickupStart" < ((today.start + interval '1 day') AT TIME ZONE 'Europe/Istanbul')
        AND p."pickupEnd" > (today.start AT TIME ZONE 'Europe/Istanbul')
        AND (${cursor ?? null}::uuid IS NULL OR o.id > ${cursor ?? null}::uuid)
      ORDER BY o.id LIMIT ${limit + 1}
    ) page ON true
    WHERE (SELECT count(*) FROM owned) = 1 ORDER BY page.id
  `;
  if (!rows.length) return null;
  const items = rows[0].id ? rows.slice(0, limit) : [];
  return { items, nextCursor: rows.length > limit ? items.at(-1).id : null };
}

export async function suspendedPool(db, ownerId, env) {
  const [pool] = await db.$queryRaw`
    WITH owned AS (${approvedBusiness(ownerId, env)})
    SELECT count(m.id)::int AS total,
      (count(*) FILTER (WHERE m.status = 'AVAILABLE'))::int AS available,
      (count(*) FILTER (WHERE m.status = 'CLAIMED'))::int AS claimed
    FROM owned b LEFT JOIN "SuspendedMeal" m ON m."businessId" = b.id
    WHERE (SELECT count(*) FROM owned) = 1 GROUP BY b.id
  `;
  return pool ?? null;
}
