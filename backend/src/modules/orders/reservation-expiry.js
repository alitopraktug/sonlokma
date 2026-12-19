import { clearTimeout, setTimeout } from 'node:timers';
import { releaseExpired } from './order-service.js';

export function expirePackageReservations(db, packageId, clock = Date.now) {
  return db.$transaction(async tx => {
    const [pack] = await tx.$queryRaw`
      SELECT id, available, status::text AS status, "pickupEnd"
      FROM "Package" WHERE id = ${packageId}::uuid FOR UPDATE SKIP LOCKED
    `;
    if (!pack) return 0;
    const now = new Date(clock());
    const released = await releaseExpired(tx, packageId, now);
    if (released) {
      const available = pack.available + released;
      const status = pack.status === 'EXPIRED' || pack.pickupEnd <= now
        ? 'EXPIRED' : available === 0 ? 'SOLD_OUT' : 'ACTIVE';
      await tx.package.update({ where: { id: packageId }, data: { available, status } });
    }
    return released;
  }, { isolationLevel: 'ReadCommitted' });
}

export async function reclaimDueReservations(db, clock = Date.now) {
  const now = new Date(clock());
  const packages = await db.$queryRaw`
    SELECT DISTINCT "packageId" FROM "Order"
    WHERE status = 'PENDING_PAYMENT' AND type IN ('PURCHASE','DONATION')
      AND "reservationExpiresAt" <= ${now}
    ORDER BY "packageId" LIMIT 50
  `;
  for (const { packageId } of packages) await expirePackageReservations(db, packageId, clock);
}

export function startReservationExpiryWorker(db, { intervalMs = 30_000, clock = Date.now } = {}) {
  let timer;
  let active;
  let stopped = false;

  async function tick() {
    try {
      await reclaimDueReservations(db, clock);
    } catch {
      console.warn('Reservation expiry queue could not be processed.');
    } finally {
      if (!stopped) timer = setTimeout(schedule, intervalMs).unref();
    }
  }

  function schedule() {
    if (!stopped) active = tick();
  }

  schedule();
  return async () => {
    stopped = true;
    clearTimeout(timer);
    await active;
  };
}
