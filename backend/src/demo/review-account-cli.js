import { PrismaClient } from '@prisma/client';
import { provisionReviewAccount, readReviewProvisionConfig } from './review-account.js';

let db;
try {
  readReviewProvisionConfig(process.env);
  db = new PrismaClient();
  const id = await provisionReviewAccount(db, process.env);
  console.log('REVIEW_USER_ID=' + id);
} catch {
  // Do not expose login details, passwords, connection strings or Prisma errors.
  console.error('Review account provisioning failed. Check isolated demo settings, migrations and identity conflicts.');
  process.exitCode = 1;
} finally {
  await db?.$disconnect();
}
