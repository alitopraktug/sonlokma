import { PrismaClient } from '@prisma/client';
import { z } from 'zod';
import { authErrorHandler, createAuthRouter } from './auth-http.js';
import { createRefreshService } from './session-service.js';

const input = z.object({ refreshToken: z.string().regex(/^[A-Za-z0-9_-]{43}$/) });
const unauthorized = { code: 'UNAUTHORIZED', message: 'Oturum yenilenemedi. Tekrar giriş yapın.' };

export function createRefreshRouter(refresh) {
  const router = createAuthRouter();
  router.post('/refresh', async (req, res) => {
    const parsed = input.safeParse(req.body);
    if (!parsed.success) return res.status(401).json(unauthorized);
    if (!refresh) {
      const { JWT_SECRET } = process.env;
      if (!JWT_SECRET || JWT_SECRET.length < 32) {
        return res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: 'Oturum hizmeti hazır değil.' });
      }
      refresh = createRefreshService({ db: new PrismaClient(), jwtSecret: JWT_SECRET });
    }
    const tokens = await refresh(parsed.data);
    if (!tokens) return res.status(401).json(unauthorized);
    return res.json(tokens);
  });
  router.use(authErrorHandler);
  return router;
}
