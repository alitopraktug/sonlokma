export function validateProduction(env) {
  if (!/^postgres(?:ql)?:\/\//.test(env.DATABASE_URL ?? '')) {
    throw new Error('DATABASE_URL must be a PostgreSQL connection URL.');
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
