import { z } from 'zod';
import { demoEmailEnabled } from '../auth/identity-policy.js';

const input = z.object({ ownerId: z.guid(), date: z.iso.date() });

// Internal only, no public route. ownerId must come from the authenticated subject.
// KARAR BEKLİYOR: sales use paid purchase units by order creation day, not settlement time.
export async function dailySummary(db, subject, day, env = process.env) {
  const { ownerId, date } = input.parse({ ownerId: subject, date: day });
  // One snapshot, no joins between order units and donation rows.
  const [row] = await db.$queryRaw`
    WITH bounds AS (
      SELECT ${date}::date::timestamp AT TIME ZONE 'Europe/Istanbul' AS lo,
        (${date}::date + 1)::timestamp AT TIME ZONE 'Europe/Istanbul' AS hi
    ), owned AS (
      SELECT b.id FROM "Business" b JOIN "User" u ON u.id = b."ownerId"
      WHERE u.id = ${ownerId}::uuid AND u.role = 'BUSINESS'
        AND (u."phoneVerified" OR (${demoEmailEnabled(env)}::boolean AND u."loginEmail" IS NOT NULL))
        AND u."deletedAt" IS NULL AND b.status = 'APPROVED'
    )
    SELECT hi > CURRENT_TIMESTAMP AS "notClosed",
      (SELECT COALESCE(SUM(o.quantity),0) FROM "Order" o JOIN "Package" p ON p.id=o."packageId"
       WHERE p."businessId"=b.id AND o.type='PURCHASE' AND o.status IN ('PAID','PICKED_UP')
         AND o."createdAt" >= lo AND o."createdAt" < hi) AS sold,
      (SELECT COALESCE(SUM(o.quantity),0) FROM "Order" o JOIN "Package" p ON p.id=o."packageId"
       WHERE p."businessId"=b.id AND o.type IN ('PURCHASE','CLAIM') AND o.status='PICKED_UP'
         AND o."pickedUpAt" >= lo AND o."pickedUpAt" < hi) AS delivered,
      (SELECT COUNT(*) FROM "SuspendedMeal" m
       WHERE m."businessId"=b.id AND m.status='CLAIMED'
         AND m."claimedAt" >= lo AND m."claimedAt" < hi) AS claimed,
      (SELECT COUNT(*) FROM "SuspendedMeal" m
       WHERE m."businessId"=b.id AND m."createdAt" < hi
         AND (m."claimedAt" IS NULL OR m."claimedAt" >= hi)) AS "carriedForward"
    FROM owned b CROSS JOIN bounds
    WHERE (SELECT COUNT(*) FROM owned)=1
  `;
  if (!row) return null;
  if (row.notClosed) {
    throw Object.assign(new RangeError('Expected a closed Istanbul day'), {
      status: 400, code: 'VALIDATION_ERROR'
    });
  }
  const counts = { date };
  for (const key of ['sold', 'delivered', 'claimed', 'carriedForward']) {
    const value = Number(row[key]);
    if (!Number.isSafeInteger(value) || value < 0) throw new RangeError('Invalid summary count');
    counts[key] = value;
  }
  return counts;
}
