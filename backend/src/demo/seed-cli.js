import { PrismaClient } from '@prisma/client';
import { readDemoSeedConfig, seedDemo } from './demo-seed.js';

let db;
try {
  readDemoSeedConfig(process.env);
  db = new PrismaClient();
  await seedDemo(db, process.env);
  console.log('Demo seed applied.');
} catch {
  // Never log DB credentials, test inboxes or full Prisma errors.
  console.error('Demo seed failed. Check dedicated database, migrations and demo configuration.');
  process.exitCode = 1;
} finally {
  await db?.$disconnect();
}
