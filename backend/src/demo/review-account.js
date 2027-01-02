import { URL } from 'node:url';
import { z } from 'zod';
import { fixtureId } from './demo-seed.js';

const emailSchema = z.string().trim().toLowerCase().pipe(z.email().max(254));

export function readReviewProvisionConfig(env) {
  if (env.APP_ENV !== 'demo' || env.REVIEW_PROVISION_CONFIRM !== 'sonlokma_demo') {
    throw new Error('Review provisioning requires explicit demo confirmation.');
  }
  let url;
  try { url = new URL(env.DATABASE_URL); } catch { throw new Error('Invalid database configuration.'); }
  if (!['postgres:', 'postgresql:'].includes(url.protocol) || url.pathname !== '/sonlokma_demo') {
    throw new Error('Review provisioning requires a dedicated demo database.');
  }
  const email = emailSchema.parse(env.REVIEW_EMAIL);
  const demoEmail = emailSchema.parse(env.DEMO_CUSTOMER_EMAIL);
  if (email === demoEmail) throw new Error('Reviewer must have a separate login identity.');
  return { email, id: fixtureId('play-review-account-v1', email) };
}

export async function provisionReviewAccount(db, env) {
  const { email, id } = readReviewProvisionConfig(env);
  // Never attach review access to an arbitrary existing account by its email.
  const user = await db.user.upsert({
    where: { id },
    create: { id, loginEmail: email, name: 'Play Review', role: 'CUSTOMER' },
    update: {}
  });
  if (user.loginEmail !== email || user.role !== 'CUSTOMER' || user.deletedAt ||
      user.phone || user.phoneVerified) {
    throw new Error('Review account conflicts with an existing identity.');
  }
  return user.id;
}
