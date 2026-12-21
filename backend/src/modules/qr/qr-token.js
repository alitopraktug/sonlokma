import { createHash, createHmac, randomBytes, randomInt } from 'node:crypto';

const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

export function generateToken() {
  return randomBytes(32).toString('base64url');
}

export function generateShortCode() {
  return Array.from({ length: 6 }, () =>
    alphabet[randomInt(alphabet.length)]
  ).join('');
}

export function hashToken(token) {
  return createHash('sha256').update(token).digest('hex');
}

export function hashShortCode(code, secret) {
  if (typeof secret !== 'string' || secret.length < 32) {
    throw new Error('QR secret must contain at least 32 characters');
  }

  return createHmac('sha256', secret)
    .update('sonlokma:qr:short:' + code)
    .digest('hex');
}

export function isValidToken(token) {
  return typeof token === 'string' &&
    /^[A-Za-z0-9_-]{43}$/.test(token);
}

export function isValidShortCode(code) {
  return typeof code === 'string' &&
    /^[A-HJ-NP-Z2-9]{6}$/.test(code);
}
