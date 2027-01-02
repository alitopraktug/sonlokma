import { spawnSync } from 'node:child_process';
import { pathToFileURL } from 'node:url';
import { fileURLToPath } from 'node:url';

const project = 'sonlokma-demo';
const volume = project + '_postgres_data';
const required = ok => { if (!ok) throw new Error('Unsafe demo configuration'); };

export function checkBeforeUp(config, existing) {
  const { services: s, volumes: v } = config;
  required(config.name === project && v.postgres_data.name === volume &&
    !v.postgres_data.external && !v.postgres_data.driver_opts);
  const mounts = s.db.volumes;
  required(mounts.length === 1 && mounts[0].type === 'volume' &&
    mounts[0].source === 'postgres_data' && mounts[0].target === '/var/lib/postgresql/data');
  if (existing !== null) {
    required(existing.Name === volume && existing.Driver === 'local' &&
      !Object.keys(existing.Options ?? {}).length &&
      existing.Labels?.['com.docker.compose.project'] === project &&
      existing.Labels?.['com.docker.compose.volume'] === 'postgres_data');
  }
  for (const key of ['db', 'migrate', 'provision']) {
    required(s[key].depends_on?.preflight?.condition === 'service_completed_successfully');
  }
  required(s.db.environment.POSTGRES_DB === 'sonlokma_demo');
  const url = s.preflight.environment.DEMO_DATABASE_URL;
  required(/^postgresql:\/\/sonlokma:[a-f0-9]{32,128}@db:5432\/sonlokma_demo$/i.test(url));
  required(s.migrate.environment.DATABASE_URL === url && s.seed.environment.DATABASE_URL === url);
  required(/^postgresql:\/\/sonlokma_runtime:[a-f0-9]{32,128}@db:5432\/sonlokma_demo$/i.test(s.backend.environment.DATABASE_URL));
  required(s.provision.command.join(' ').includes('-h db -U sonlokma -d sonlokma_demo -f /runtime.sql'));
}

if (import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cwd = fileURLToPath(new URL('../', import.meta.url));
  const compose = ['compose', '--env-file', process.platform === 'win32' ? 'NUL' : '/dev/null',
    '-p', project, '-f', 'docker-compose.yml', '-f', 'docker-compose.staging.yml', '-f', 'docker-compose.demo.yml'];
  function docker(...args) {
    const result = spawnSync('docker', args, { cwd, encoding: 'utf8', timeout: 30000 });
    required(result.status === 0);
    return result.stdout;
  }
  try {
    required(!process.env.COMPOSE_PROJECT_NAME || process.env.COMPOSE_PROJECT_NAME === project);
    const config = JSON.parse(docker(...compose, '--profile', 'fixtures', 'config', '--format', 'json'));
    const env = config.services.preflight.environment;
    required(env.DEMO_PREFLIGHT === '1');
    required(spawnSync(process.execPath, ['deploy/demo-guard.mjs'], { cwd,
      env: { SystemRoot: process.env.SystemRoot, ...env } }).status === 0);
    checkBeforeUp(config, null);
    const names = docker('volume', 'ls', '--format', '{{.Name}}').split(/\r?\n/);
    if (names.includes(volume)) checkBeforeUp(config, JSON.parse(docker('volume', 'inspect', volume))[0]);
    console.log('Demo preflight passed');
  } catch {
    console.error('Demo preflight failed. Do not start Compose.');
    process.exitCode = 1;
  }
}
