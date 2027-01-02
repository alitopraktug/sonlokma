import { createHash } from 'node:crypto';
import { URL } from 'node:url';
import { z } from 'zod';
import { businesses, pastOrders, photoUrl } from './demo-catalog.js';

const databaseName = 'sonlokma_demo';
const roles = ['CUSTOMER', 'BUSINESS', 'ADMIN'];
const hourMs = 60 * 60_000;
const emailSchema = z.string().trim().toLowerCase().pipe(z.email().max(254));

// Optional. Without it the app shows its own category illustrations.
export function readPhotoBase(env) {
  const value = env.DEMO_IMAGE_BASE_URL?.trim();
  if (!value) return null;
  const url = URL.canParse(value) ? new URL(value) : null;
  if (url?.protocol !== 'https:' || !url.pathname.endsWith('/') || url.search || url.hash) {
    throw new Error('DEMO_IMAGE_BASE_URL must be an https folder URL ending with "/".');
  }
  return url.href;
}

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

export function fixtureId(namespace, name) {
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

// The interactive BUSINESS account must own exactly one approved business.
async function fixtureOwner(tx, id, shop, businessAccount, now) {
  if (shop.owner === 'demo') return businessAccount;
  const ownerId = id('synthetic-owner:' + shop.key);
  const owner = await tx.user.upsert({
    where: { id: ownerId }, update: {},
    create: { id: ownerId, role: 'BUSINESS', deletedAt: now }
  });
  // These catalogue-only fixture owners cannot log in; no fake verified identity.
  if (owner.role !== 'BUSINESS' || !owner.deletedAt || owner.phone || owner.loginEmail ||
      owner.email || owner.phoneVerified) throw new Error('Synthetic owner conflict.');
  return ownerId;
}

async function provisionBusiness(tx, id, shop, accounts, now) {
  const neighborhoodId = id('neighborhood:' + shop.key);
  const businessId = id('business:' + shop.key);
  const ownerId = await fixtureOwner(tx, id, shop, accounts.BUSINESS, now);
  const place = { name: shop.name, category: shop.category, address: shop.address, lat: shop.lat, lng: shop.lng };
  await tx.neighborhood.upsert({
    where: { id: neighborhoodId }, create: { id: neighborhoodId, ...shop.neighborhood }, update: {}
  });
  const business = await tx.business.upsert({
    where: { id: businessId },
    create: { id: businessId, ownerId, neighborhoodId, status: 'APPROVED', ...place },
    update: {}
  });
  if (business.ownerId !== ownerId) {
    // Repair only the known legacy seed relationship. Do not take over an unrelated owner
    // or rewrite a fixture that was moved to a different neighborhood.
    if (ownerId === accounts.BUSINESS || business.ownerId !== accounts.BUSINESS ||
        business.neighborhoodId !== neighborhoodId) throw new Error('Demo business owner conflict.');
    const changed = await tx.business.updateMany({
      where: { id: businessId, ownerId: accounts.BUSINESS, neighborhoodId }, data: { ownerId }
    });
    if (changed.count !== 1) throw new Error('Demo ownership changed concurrently.');
  }
  // Databases seeded before the realistic catalogue keep their IDs but still show placeholder names.
  await tx.neighborhood.updateMany({
    where: { id: neighborhoodId, district: 'Demo İlçe' }, data: shop.neighborhood
  });
  await tx.business.updateMany({
    where: { id: businessId, name: { in: ['Demo Fırın', 'Demo Market', 'Demo Kafe'] } }, data: place
  });
  return businessId;
}

export function pickupWindow(shop, day, now) {
  const at = hour => new Date(new Date(day + 'T00:00:00+03:00').getTime() + hour * hourMs);
  const start = shop.opens ? at(shop.opens) : new Date(now.getTime() - 15 * 60_000);
  const end = at(shop.closes ?? 24);
  // Seeding close to or after closing time must still leave something to show.
  return { pickupStart: start,
    pickupEnd: end.getTime() - now.getTime() >= hourMs ? end : new Date(Math.max(at(24), now.getTime() + hourMs)) };
}

const packageData = (shop, pack, photoBase) => ({
  title: pack.title, category: shop.category, contentHints: pack.hints, allergens: pack.allergens,
  originalPrice: pack.original, price: pack.price, quantity: pack.quantity,
  photoUrl: photoUrl(photoBase, shop, pack), photoIsRepresentative: true, suspendable: true
});

// The first seed version wrote one package per shop under a shorter ID, together with today's donation.
// Keep that row as the shop's first package: only its placeholder text changes, never stock, price or orders.
async function adoptLegacyPackage(tx, legacyId, shop, pack, photoBase) {
  const { title, contentHints, allergens, photoUrl, photoIsRepresentative } = packageData(shop, pack, photoBase);
  if (!await tx.package.findUnique({ where: { id: legacyId }, select: { id: true } })) return false;
  await tx.package.updateMany({
    where: { id: legacyId, title: { in: ['Demo Fırın Paketi', 'Demo Market Paketi', 'Demo Kafe Paketi'] } },
    data: { title, contentHints, allergens, photoUrl, photoIsRepresentative }
  });
  return true;
}

async function createDailyPackages(tx, id, shop, businessId, donorId, day, now, photoBase) {
  const window = pickupWindow(shop, day, now);
  for (const [index, pack] of shop.packages.entries()) {
    const packageId = id('package:' + shop.key + ':' + pack.key + ':' + day);
    // Daily IDs and a single transaction make seed idempotent without resetting inventory.
    if (await tx.package.findUnique({ where: { id: packageId }, select: { id: true } })) continue;
    if (index === 0 && await adoptLegacyPackage(tx, id('package:' + shop.key + ':' + day), shop, pack, photoBase)) continue;
    const donated = index === 0 ? shop.donated : 0;
    await tx.package.create({ data: { id: packageId, businessId, ...packageData(shop, pack, photoBase),
      available: pack.quantity - donated, ...window, status: 'ACTIVE' } });
    if (!donated) continue;
    // Synthetic, already-donated stock only; no provider IDs, payment calls or real money.
    const donationId = id('donation:' + shop.key + ':' + day);
    if (await tx.order.findUnique({ where: { id: donationId }, select: { id: true } })) continue;
    await tx.order.create({ data: {
      id: donationId, userId: donorId, packageId, type: 'DONATION', quantity: donated,
      totalPrice: pack.price * donated, originalUnitPrice: pack.original, status: 'PAID',
      idempotencyKey: id('key:' + donationId), reservationExpiresAt: window.pickupEnd, createdAt: now
    } });
    await tx.suspendedMeal.createMany({ data: Array.from({ length: donated }, (_, meal) => ({
      id: id('meal:' + donationId + ':' + meal), businessId, donationOrderId: donationId, createdAt: now
    })) });
  }
}

// Written once, so the demo customer's order history does not grow on every run.
async function createPastOrders(tx, id, customerId, now, photoBase) {
  for (const past of pastOrders) {
    const shop = businesses.find(item => item.key === past.business);
    const pack = shop.packages.find(item => item.key === past.package);
    const orderId = id('past-order:' + shop.key + ':' + pack.key);
    if (await tx.order.findUnique({ where: { id: orderId }, select: { id: true } })) continue;
    const packageId = id('past-package:' + shop.key + ':' + pack.key);
    const day = istanbulDay(new Date(now.getTime() - past.daysAgo * 24 * hourMs));
    const at = clock => new Date(day + 'T' + clock + ':00+03:00');
    await tx.package.create({ data: { id: packageId, businessId: id('business:' + shop.key),
      ...packageData(shop, pack, photoBase), available: 0, pickupStart: at('18:00'), pickupEnd: at('22:00'),
      status: 'EXPIRED' } });
    await tx.order.create({ data: {
      id: orderId, userId: customerId, packageId, type: 'PURCHASE', quantity: 1, totalPrice: pack.price,
      originalUnitPrice: pack.original, status: 'PICKED_UP', idempotencyKey: id('key:' + orderId),
      createdAt: at('17:42'), reservationExpiresAt: at('17:52'), pickedUpAt: at('19:26')
    } });
  }
}

// Only called from the guarded entry point or rollback-only integration test.
export async function applyDemoFixtures(tx, emails, now, namespace = 'sonlokma-demo-v1', photoBase = null) {
  const id = name => fixtureId(namespace, name);
  const accounts = await provisionAccounts(tx, emails, id);
  const day = istanbulDay(now);
  const donorId = id('synthetic-donor');
  await tx.user.upsert({
    where: { id: donorId },
    create: { id: donorId, role: 'CUSTOMER', deletedAt: now },
    update: {}
  });
  for (const shop of businesses) {
    const businessId = await provisionBusiness(tx, id, shop, accounts, now);
    await createDailyPackages(tx, id, shop, businessId, donorId, day, now, photoBase);
  }
  await createPastOrders(tx, id, accounts.CUSTOMER, now, photoBase);
}

export async function seedDemo(db, env, clock = Date.now) {
  const emails = readDemoSeedConfig(env);
  const photoBase = readPhotoBase(env);
  return db.$transaction(async tx => {
    const [{ name }] = await tx.$queryRaw`SELECT current_database() AS name`;
    if (name !== databaseName) throw new Error('Refusing to seed a non-demo database.');
    await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended('sonlokma-demo-fixtures', 0))`;
    await applyDemoFixtures(tx, emails, new Date(clock()), undefined, photoBase);
  }, { timeout: 30_000 });
}
