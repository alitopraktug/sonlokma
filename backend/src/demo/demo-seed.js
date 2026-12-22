import { createHash } from 'node:crypto';
import { URL } from 'node:url';
import { z } from 'zod';

const databaseName = 'sonlokma_demo';
const roles = ['CUSTOMER', 'BUSINESS', 'ADMIN'];
const emailSchema = z.string().trim().toLowerCase().pipe(z.email().max(254));

export function readDemoSeedConfig(env) {
  if (env.APP_ENV !== 'demo' || env.DEMO_SEED_CONFIRM !== databaseName) {
    throw new Error('Demo seed requires APP_ENV=demo and explicit confirmation.');
  }
  let url;
  try { url = new URL(env.DATABASE_URL); } catch { throw new Error('Invalid demo database URL.'); }
  if (!['postgres:', 'postgresql:'].includes(url.protocol) || url.pathname !== '/' + databaseName) {
    throw new Error('Demo seed requires a dedicated sonlokma_demo database.');
  }
  const emails = roles.map(role => emailSchema.safeParse(env['DEMO_' + role + '_EMAIL']));
  if (emails.some(email => !email.success) || new Set(emails.map(email => email.data)).size !== roles.length) {
    throw new Error('Three distinct demo account emails are required.');
  }
  return Object.fromEntries(roles.map((role, i) => [role, emails[i].data]));
}

function fixtureId(namespace, name) {
  const hash = createHash('sha256').update(namespace + ':' + name).digest('hex');
  return hash.slice(0, 8) + '-' + hash.slice(8, 12) + '-4' + hash.slice(13, 16) +
    '-8' + hash.slice(17, 20) + '-' + hash.slice(20, 32);
}

function istanbulDay(now) {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Istanbul',
    year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(now);
  const part = type => parts.find(p => p.type === type).value;
  return part('year') + '-' + part('month') + '-' + part('day');
}

async function provisionAccounts(tx, emails, id) {
  const names = { CUSTOMER: 'Demo Müşteri', BUSINESS: 'Demo İşletme', ADMIN: 'Demo Admin' };
  const accounts = {};
  for (const role of roles) {
    const userId = id('account:' + role);
    // Never promote or reassign an existing account by email. New credentials are not created.
    const user = await tx.user.upsert({
      where: { id: userId },
      create: { id: userId, loginEmail: emails[role], name: names[role], role: role },
      update: {}
    });
    if (user.loginEmail !== emails[role] || user.role !== role || user.deletedAt || user.phone) {
      throw new Error('Demo account conflict; no account was modified.');
    }
    accounts[role] = user.id;
  }
  return accounts;
}

const samples = [
  { key: 'bakery', neighborhood: 'Demo Mahalle A', name: 'Demo Fırın', category: 'BAKERY',
    title: 'Demo Fırın Paketi', hints: ['Ekmek', 'Simit'], allergens: ['GLUTEN'], lat: 41.01, lng: 29.02 },
  { key: 'market', neighborhood: 'Demo Mahalle B', name: 'Demo Market', category: 'MARKET',
    title: 'Demo Market Paketi', hints: ['Sebze', 'Meyve'], allergens: [], lat: 41.02, lng: 29.03 },
  { key: 'cafe', neighborhood: 'Demo Mahalle C', name: 'Demo Kafe', category: 'CAFE',
    title: 'Demo Kafe Paketi', hints: ['Kek', 'Poğaça'], allergens: ['GLUTEN', 'EGGS'], lat: 41.03, lng: 29.04 }
];

// The interactive BUSINESS account must own exactly one approved business.
async function fixtureOwner(tx, id, sample, businessAccount, now) {
  if (sample.key === 'bakery') return businessAccount;
  const ownerId = id('synthetic-owner:' + sample.key);
  const owner = await tx.user.upsert({
    where: { id: ownerId }, update: {},
    create: { id: ownerId, role: 'BUSINESS', deletedAt: now }
  });
  // These catalogue-only fixture owners cannot log in; no fake verified identity.
  if (owner.role !== 'BUSINESS' || !owner.deletedAt || owner.phone || owner.loginEmail ||
      owner.email || owner.phoneVerified) throw new Error('Synthetic owner conflict.');
  return ownerId;
}

// Only called from the guarded entry point or rollback-only integration test.
export async function applyDemoFixtures(tx, emails, now, namespace = 'sonlokma-demo-v1') {
  const id = name => fixtureId(namespace, name);
  const accounts = await provisionAccounts(tx, emails, id);
  const day = istanbulDay(now);
  const midnight = new Date(day + 'T00:00:00+03:00').getTime() + 24 * 60 * 60_000;
  const pickupEnd = new Date(Math.max(midnight, now.getTime() + 60 * 60_000));
  const donorId = id('synthetic-donor');
  await tx.user.upsert({
    where: { id: donorId },
    create: { id: donorId, role: 'CUSTOMER', deletedAt: now },
    update: {}
  });

  for (const sample of samples) {
    const neighborhoodId = id('neighborhood:' + sample.key);
    const businessId = id('business:' + sample.key);
    const ownerId = await fixtureOwner(tx, id, sample, accounts.BUSINESS, now);
    const packageId = id('package:' + sample.key + ':' + day);
    const donationId = id('donation:' + sample.key + ':' + day);
    const coords = { lat: sample.lat, lng: sample.lng };
    await tx.neighborhood.upsert({
      where: { id: neighborhoodId },
      create: { id: neighborhoodId, name: sample.neighborhood, district: 'Demo İlçe',
        city: 'İstanbul', ...coords },
      update: {}
    });
    const business = await tx.business.upsert({
      where: { id: businessId },
      create: { id: businessId, ownerId, neighborhoodId, name: sample.name,
        category: sample.category, address: 'Örnek adres (gerçek işletme değil)', status: 'APPROVED', ...coords },
      update: {}
    });
    if (business.ownerId !== ownerId) {
      // Repair only the known legacy seed relationship. Do not take over an unrelated owner
      // or rewrite a fixture that was moved to a different neighborhood.
      if (ownerId === accounts.BUSINESS || business.ownerId !== accounts.BUSINESS ||
          business.neighborhoodId !== neighborhoodId) throw new Error('Demo business owner conflict.');
      const changed = await tx.business.updateMany({
        where: { id: businessId, ownerId: accounts.BUSINESS, neighborhoodId },
        data: { ownerId }
      });
      if (changed.count !== 1) throw new Error('Demo ownership changed concurrently.');
    }
    // Daily IDs and a single transaction make seed idempotent without resetting inventory.
    if (await tx.package.findUnique({ where: { id: packageId }, select: { id: true } })) continue;
    const price = 7500;
    await tx.package.create({ data: {
      id: packageId, businessId, title: sample.title, category: sample.category,
      contentHints: sample.hints, allergens: sample.allergens,
      originalPrice: 20000, price, quantity: 8, available: 7, suspendable: true,
      pickupStart: new Date(now.getTime() - 15 * 60_000), pickupEnd, status: 'ACTIVE'
    } });
    // Synthetic, already-donated stock only; no provider IDs, payment calls or real money.
    await tx.order.create({ data: {
      id: donationId, userId: donorId, packageId, type: 'DONATION', quantity: 1,
      totalPrice: price, originalUnitPrice: 20000, status: 'PAID',
      idempotencyKey: id('key:' + donationId), reservationExpiresAt: pickupEnd, createdAt: now
    } });
    await tx.suspendedMeal.create({ data: {
      id: id('meal:' + donationId), businessId, donationOrderId: donationId, createdAt: now
    } });
  }
}

export async function seedDemo(db, env, clock = Date.now) {
  const emails = readDemoSeedConfig(env);
  return db.$transaction(async tx => {
    const [{ name }] = await tx.$queryRaw`SELECT current_database() AS name`;
    if (name !== databaseName) throw new Error('Refusing to seed a non-demo database.');
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended('sonlokma-demo-fixtures', 0))`;
    await applyDemoFixtures(tx, emails, new Date(clock()));
  }, { timeout: 30_000 });
}
