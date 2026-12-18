// Email-only identities are valid only in the explicit demo environment.
// A previously issued token must not restore access after the demo is disabled.
export const demoEmailEnabled = (env = process.env) => env.APP_ENV === 'demo';

export function hasVerifiedIdentity(user, env = process.env) {
  return Boolean(user?.phoneVerified || (demoEmailEnabled(env) && user?.loginEmail));
}

export function verifiedIdentityFilter(env = process.env) {
  return demoEmailEnabled(env)
    ? { OR: [{ phoneVerified: true }, { loginEmail: { not: null } }] }
    : { phoneVerified: true };
}
