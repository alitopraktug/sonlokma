import { Buffer } from 'node:buffer';
import { errors, jwtVerify } from 'jose';
import { z } from 'zod';
import { hasVerifiedIdentity } from './identity-policy.js';

const unauthorized = { code: 'UNAUTHORIZED', message: 'Tekrar giriş yapın.' };

export function createAccessTokenMiddleware(db, getSecret = () => process.env.JWT_SECRET,
  { unverifiedStatus = 401, env = process.env } = {}) {
  return async (req, res, next) => {
    res.set('Cache-Control', 'no-store');
    const token = /^Bearer ([^\s]+)$/i.exec(req.get('Authorization') ?? '')?.[1];
    if (!token) return res.status(401).set('WWW-Authenticate', 'Bearer').json(unauthorized);

    const secret = getSecret();
    if (!secret || secret.length < 32) {
      return res.status(503).json({ code: 'SERVICE_UNAVAILABLE', message: 'Oturum hizmeti hazır değil.' });
    }

    let subject;
    try {
      const { payload } = await jwtVerify(token, Buffer.from(secret), {
        algorithms: ['HS256'],
        issuer: 'sonlokma',
        audience: 'sonlokma-api',
        requiredClaims: ['sub', 'exp']
      });
      subject = payload.sub;
    } catch (error) {
      if (!(error instanceof errors.JOSEError)) throw error;
      return res.status(401).set('WWW-Authenticate', 'Bearer').json(unauthorized);
    }

    const user = z.guid().safeParse(subject).success && await db.user.findFirst({
      where: { id: subject, deletedAt: null },
      select: { id: true, role: true, phoneVerified: true, loginEmail: true }
    });
    if (!user) return res.status(401).set('WWW-Authenticate', 'Bearer').json(unauthorized);
    if (!hasVerifiedIdentity(user, env)) {
      if (unverifiedStatus === 403) {
        return res.status(403).json({ code: 'FORBIDDEN', message: 'Giriş kimliğinizi doğrulayın.' });
      }
      return res.status(401).set('WWW-Authenticate', 'Bearer').json(unauthorized);
    }
    req.user = { id: user.id, role: user.role, phoneVerified: user.phoneVerified };
    return next();
  };
}
