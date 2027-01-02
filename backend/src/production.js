import { createEmailConfig } from './modules/auth/email-delivery.js';

export function validateProduction(env) {
  if (!/^postgres(?:ql)?:\/\//.test(env.DATABASE_URL ?? '')) {
    throw new Error('DATABASE_URL must be a PostgreSQL connection URL.');
  }
  if (!['', 'true', 'false'].includes(env.EMAIL_LOGIN_ENABLED ?? '')) {
    throw new Error('EMAIL_LOGIN_ENABLED must be true or false.');
  }
  if (env.EMAIL_LOGIN_ENABLED === 'true' &&
      !createEmailConfig({ ...env, NODE_ENV: 'production' })) {
    throw new Error('EMAIL_LOGIN_ENABLED requires a valid SMTP configuration.');
  }
  const used = new Set();
  for (const name of ['JWT_SECRET', 'QR_SECRET', 'OTP_SECRET']) {
    const value = env[name]?.trim() ?? '';
    if (value.length < 32 || new Set(value).size < 8 ||
        /^(change[-_ ]?me|replace[-_ ]?me|example|password)/i.test(value) ||
        used.has(value)) {
      throw new Error(name + ' must be strong, independent and at least 32 characters.');
    }
    used.add(value);
  }
}
