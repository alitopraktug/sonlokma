import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';

export function validate(env) {
  const keys = ['POSTGRES_PASSWORD', 'RUNTIME_DB_PASSWORD', 'JWT_SECRET', 'OTP_SECRET', 'QR_SECRET'];
  const values = keys.map(k => env[k]);
  if (values.some(v => !/^[a-f0-9]{64}$/.test(v ?? '') || new Set(v).size < 8)
      || new Set(values).size !== values.length) return false;
  const host = env.PRODUCTION_HOST ?? '';
  if (host.length > 253 || !/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/.test(host)
      || /\.(localhost|local|test|invalid|example)$/.test(host)
      || host === env.STAGING_HOST) return false;
  if (!/^[1-9]\d{3,4}$/.test(env.BACKEND_PORT) || Number(env.BACKEND_PORT) < 1024
      || Number(env.BACKEND_PORT) > 65535) return false;
  return env.APP_ENV !== 'demo' && !Object.keys(env).some(k => /^(REVIEW_|IYZICO_|DEMO_|EMAIL_OTP_|SMTP_)/.test(k) && env[k]);
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const env = { ...process.env };
  // Compose interpolates the staging layer even when production overrides its URL.
  env.DATABASE_URL = 'postgresql://unused';
  const ok = validate(env) && spawnSync('docker', [
    'compose', '--env-file', process.platform === 'win32' ? 'NUL' : '/dev/null',
    '-p', 'sonlokma-production', '-f', 'docker-compose.yml',
    '-f', 'docker-compose.staging.yml', '-f', 'docker-compose.production.yml',
    'config', '--quiet',
  ], { env, stdio: 'ignore' }).status === 0;
  console.log(ok ? 'Production configuration valid. Release approval pending.' : 'Production configuration rejected.');
  process.exitCode = ok ? 0 : 1;
}
