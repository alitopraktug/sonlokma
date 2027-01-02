// Email identities are allowed in demo, or behind an explicit production flag.
// Disabling the flag rejects previously issued email-only access and refresh tokens.
export const demoEmailEnabled = (env = process.env) => env.APP_ENV === 'demo';

export const emailLoginEnabled = (env = process.env) =>
  demoEmailEnabled(env) || (env.NODE_ENV === 'production' && env.EMAIL_LOGIN_ENABLED === 'true');

export function hasVerifiedIdentity(user, env = process.env) {
  return Boolean(user?.phoneVerified || (emailLoginEnabled(env) && user?.loginEmail));
}

export function verifiedIdentityFilter(env = process.env) {
  return emailLoginEnabled(env)
    ? { OR: [{ phoneVerified: true }, { loginEmail: { not: null } }] }
    : { phoneVerified: true };
}
