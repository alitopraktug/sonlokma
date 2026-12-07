import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';

const input = z.object({ token: z.string().min(1).max(4096).regex(/^\S+$/) });

export function createPushDevicesRouter(db, authenticate) {
  const router = express.Router();
  router.post('/device-token', authenticate, express.json({ limit: '8kb' }), async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Cihaz token bilgisi geçersiz.' });
    }

    const { token } = parsed.data;
    const { id: userId } = req.user;
    await db.pushDevice.upsert({
      where: { token }, create: { token, userId }, update: { userId }
    });
    return res.status(204).end();
  });
  router.use(authErrorHandler);
  return router;
}
