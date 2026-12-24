import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { Buffer } from 'node:buffer';
import { SignJWT } from 'jose';
import { lockActiveUser } from '../users/user-lock.js';
import { hasVerifiedIdentity } from './identity-policy.js';

const refreshLifetime = 30 * 24 * 60 * 60_000;
const digestOf = token => createHash('sha256').update(token).digest('hex');

export async function issueTokens(tx, user, jwtSecret, now, expiresAt = new Date(now + refreshLifetime)) {
  const issuedAt = Math.floor(now / 1000);
  const accessToken = await new SignJWT({ role: user.role })
    .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
    .setSubject(user.id).setJti(randomUUID()).setIssuedAt(issuedAt).setExpirationTime(issuedAt + 15 * 60)
    .setIssuer('sonlokma').setAudience('sonlokma-api').sign(Buffer.from(jwtSecret));
  const refreshToken = randomBytes(32).toString('base64url');
  await tx.refreshSession.create({ data: { userId: user.id, digest: digestOf(refreshToken), expiresAt } });
  return { accessToken, refreshToken };
}

export function createRefreshService({ db, jwtSecret, clock = Date.now, env = process.env }) {
  return ({ refreshToken }) => db.$transaction(async tx => {
    const digest = digestOf(refreshToken);
    const session = await tx.refreshSession.findUnique({
      where: { digest },
      include: { user: { select: { id: true, role: true, deletedAt: true, phoneVerified: true, loginEmail: true } } }
    });
    if (!session || session.user.deletedAt || !hasVerifiedIdentity(session.user, env)) return null;
    // Hesap silme ile yarışmasın: silme bitene kadar bekler, silindiyse token vermez.
    if (!await lockActiveUser(tx, session.user.id)) return null;

    // A concurrent request can read the same row, but only one transaction can delete it.
    const consumed = await tx.refreshSession.deleteMany({ where: { digest } });
    const now = clock();
    if (consumed.count !== 1 || session.expiresAt.getTime() <= now) return null;
    return issueTokens(tx, session.user, jwtSecret, now, session.expiresAt);
  }, { isolationLevel: 'ReadCommitted' });
}
