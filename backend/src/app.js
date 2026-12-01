import express from 'express';

import { docs } from './docs/routes.js';

import { createOtpRouter } from './modules/auth/otp-routes.js';

export const app = express();
app.disable('x-powered-by');

app.use('/docs', docs);
app.use('/api/v1/auth/otp', createOtpRouter());

app.get('/health', (_request, response) => {
  response.json({ status: 'ok' });
});
