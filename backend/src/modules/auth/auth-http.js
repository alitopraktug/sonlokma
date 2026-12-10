import express from 'express';

export function createAuthRouter() {
  const router = express.Router();
  router.use((_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
  router.use(express.json({ limit: '4kb' }));
  return router;
}

export function authErrorHandler(err, _req, res, next) {
  if (res.headersSent) return next(err);
  if (err.status >= 400 && err.status < 500) {
    return res.status(err.status).json({ code: 'VALIDATION_ERROR', message: 'Gönderilen bilgileri kontrol edin.' });
  }
  return res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: 'Geçici olarak hizmet verilemiyor.' });
}
