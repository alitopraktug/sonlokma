import { z } from 'zod';

const businessIdSchema = z.guid();
const decisionSchema = z.enum(['APPROVED', 'REJECTED']);

const businessFields = {
  id: true,
  name: true,
  category: true,
  address: true,
  status: true
};

function failure(status, code, message) {
  return { status, body: { code, message } };
}

async function isAdmin(db, userId) {
  if (!businessIdSchema.safeParse(userId).success) {
    return false;
  }

  const user = await db.user.findFirst({
    where: {
      id: userId,
      role: 'ADMIN',
      deletedAt: null,
      phoneVerified: true
    },
    select: { id: true }
  });

  return user !== null;
}

export async function listPendingBusinesses(
  db,
  { userId, cursor, limit = 20 }
) {
  if (!await isAdmin(db, userId)) {
    return failure(403, 'FORBIDDEN', 'Yetkisiz islem.');
  }

  if (
    !Number.isInteger(limit) ||
    limit < 1 ||
    limit > 100 ||
    (cursor !== undefined &&
      !businessIdSchema.safeParse(cursor).success)
  ) {
    return failure(400, 'VALIDATION_ERROR', 'Gecersiz liste parametresi.');
  }

  const rows = await db.business.findMany({
    where: {
      status: 'PENDING',
      ...(cursor ? { id: { gt: cursor } } : {})
    },
    orderBy: { id: 'asc' },
    take: limit + 1,
    select: businessFields
  });

  const hasMore = rows.length > limit;
  const items = rows.slice(0, limit);

  return {
    status: 200,
    body: {
      items,
      nextCursor: hasMore ? items.at(-1).id : null
    }
  };
}

export async function decideBusiness(
  db,
  { userId, businessId, decision }
) {
  return db.$transaction(async tx => {
    if (!await isAdmin(tx, userId)) {
      return failure(403, 'FORBIDDEN', 'Yetkisiz islem.');
    }

    if (
      !businessIdSchema.safeParse(businessId).success ||
      !decisionSchema.safeParse(decision).success
    ) {
      return failure(
        400,
        'VALIDATION_ERROR',
        'Gecersiz basvuru karari.'
      );
    }

    const changed = await tx.business.updateMany({
      where: {
        id: businessId,
        status: 'PENDING'
      },
      data: { status: decision }
    });

    const business = await tx.business.findUnique({
      where: { id: businessId },
      select: businessFields
    });

    if (!business) {
      return failure(
        404,
        'NOT_FOUND',
        'Isletme bulunamadi.'
      );
    }

    if (changed.count !== 1) {
      return failure(
        409,
        'BUSINESS_ALREADY_REVIEWED',
        'Bu basvuru daha once degerlendirildi.'
      );
    }

    return {
      status: 200,
      body: business
    };
  });
}