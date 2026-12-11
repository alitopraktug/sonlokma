import express from 'express';
import { z } from 'zod';
import { authErrorHandler } from '../auth/auth-http.js';
import { lockActiveUser } from '../users/user-lock.js';

const input = z.object({ token: z.string().min(1).max(4096).regex(/^\S+$/) });

export function createPushDevicesRouter(db, authenticate) {
  const router = express.Router();
  const parseJson = express.json({ limit: '8kb' });
  router.post('/device-token', authenticate, parseJson, async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Cihaz token bilgisi geçersiz.' });
    }

    const { token } = parsed.data;
    const { id: userId } = req.user;
    const saved = await db.$transaction(async tx => {
      if (!await lockActiveUser(tx, userId)) return false;
      await tx.pushDevice.upsert({ where: { token }, create: { token, userId }, update: { userId } });
      return true;
    });
    if (!saved) return res.status(401).json({ code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' });
    return res.status(204).end();
  });
  router.delete('/device-token', authenticate, parseJson, async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ code: 'VALIDATION_ERROR', message: 'Cihaz token bilgisi geçersiz.' });
    }

    await db.pushDevice.deleteMany({ where: { token: parsed.data.token, userId: req.user.id } });
    return res.status(204).end();
  });
  router.use(authErrorHandler);
  return router;
}
