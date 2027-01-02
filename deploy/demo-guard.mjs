const e = process.env;
const sandbox = key => /^sandbox-[a-z0-9_-]+$/i.test(key ?? '');
const port = Number(e.DEMO_PORT);
if (e.APP_ENV !== 'demo' || e.DEMO_PROJECT !== 'sonlokma-demo' ||
    !Number.isInteger(port) || port < 1024 || port > 65535 || port === 3000 ||
    !sandbox(e.IYZICO_API_KEY) || !sandbox(e.IYZICO_SECRET_KEY) ||
    e.IYZICO_API_KEY === e.IYZICO_SECRET_KEY ||
    !/^[a-z0-9.-]+[.][a-z]{2,}$/.test(e.DEMO_HOST ?? '') ||
    !e.IYZICO_CALLBACK_URL?.startsWith('https://' + e.DEMO_HOST + '/') ||
    !/^https:\/\/[a-z0-9.-]+\/[a-zA-Z0-9_/-]+$/.test(e.IYZICO_CALLBACK_URL) ||
    !['465', '587'].includes(e.SMTP_PORT) || !/^[a-z0-9.-]+$/i.test(e.SMTP_HOST ?? '') ||
    !e.SMTP_USER?.trim() || !e.SMTP_PASSWORD?.trim() ||
    !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(e.SMTP_FROM ?? '')) {
  throw new Error('Invalid demo configuration');
}

if (e.DEMO_PREFLIGHT === '1') {
  const admin = e.DEMO_ADMIN_PASSWORD;
  const runtime = e.DEMO_RUNTIME_PASSWORD;
  if (![admin, runtime].every(value => /^[a-f0-9]{32,128}$/i.test(value ?? '')) ||
      admin === runtime ||
      e.DEMO_DATABASE_URL !== 'postgresql://sonlokma:' + admin + '@db:5432/sonlokma_demo' ||
      e.EMAIL_OTP_PROVIDER !== 'smtp') {
    throw new Error('Invalid demo database or mail configuration');
  }
}
