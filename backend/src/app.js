import { createApplicationRouter } from './modules/business/application-routes.js';
import { createQrRouter } from './modules/qr/qr-routes.js';
import express from 'express';
import { PrismaClient } from '@prisma/client';

import { docs } from './docs/routes.js';

import { createRefreshRouter } from './modules/auth/refresh-routes.js';
import { createOtpRouter } from './modules/auth/otp-routes.js';
import { createAccessTokenMiddleware } from './modules/auth/access-token.js';
import { createCatalogRouter } from './modules/catalog/catalog-routes.js';
import { createPaymentCallbackRouter } from './modules/payments/payment-callback-routes.js';
import { demoPaymentEnabled } from './modules/payments/demo-payment.js';
import { createDemoPaymentRouter } from './modules/payments/demo-payment-routes.js';
import { createOrdersRouter } from './modules/orders/order-routes.js';
import { createSuspendedMealsRouter } from './modules/suspended-meals/suspended-meals-routes.js';
import { createUsersRouter } from './modules/users/users-routes.js';
import { createPushDevicesRouter } from './modules/notifications/push-devices-routes.js';
import { createSummaryRouter } from './modules/payments/summary-routes.js';
import { createBusinessPackagesRouter } from './modules/business/package-routes.js';
import { createAdminRouter } from './modules/admin/admin-review-routes.js';

export const app = express();
app.disable('x-powered-by');

app.use('/docs', docs);
app.use('/api/v1/auth/otp', createOtpRouter());
app.use('/api/v1/auth', createRefreshRouter());

export const db = new PrismaClient();
const authenticate = createAccessTokenMiddleware(db);
app.use('/api/v1/business', createSummaryRouter(db, authenticate));
app.use('/api/v1/business', createBusinessPackagesRouter(db, authenticate));
app.use('/api/v1/admin/businesses', createAdminRouter(db));
app.use('/api/v1/business', createApplicationRouter(db, authenticate));
app.use('/api/v1', createQrRouter(db, authenticate));
app.use('/api/v1', createCatalogRouter(db, authenticate));
app.use('/api/v1/payments', createPaymentCallbackRouter(db));
if (demoPaymentEnabled()) app.use('/api/v1', createDemoPaymentRouter(db, authenticate, process.env.DEMO_HOST));
app.use('/api/v1/orders', createOrdersRouter(db, authenticate));
app.use('/api/v1/users/me', createPushDevicesRouter(db, authenticate));
app.use('/api/v1/users/me', createUsersRouter(db, authenticate));
app.use('/api/v1', createSuspendedMealsRouter(db, authenticate,
  createAccessTokenMiddleware(db, undefined, { unverifiedStatus: 403 })));

app.get('/health', (_request, response) => {
  response.json({ status: 'ok' });
});
