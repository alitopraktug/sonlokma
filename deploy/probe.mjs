import { pathToFileURL } from 'node:url';

export async function probe(port, request = fetch) {
  if (!/^[1-9]\d{0,4}$/.test(port) || Number(port) > 65535) return 'configuration';
  const signal = AbortSignal.timeout(5000);
  try {
    const response = await request('http://127.0.0.1:' + port + '/health', {
      signal, cache: 'no-store', redirect: 'error'
    });
    if (response.status !== 200) return 'http';
    const body = await response.json();
    return body?.status === 'ok' ? 'ok' : 'invalid';
  } catch (error) {
    if (signal.aborted || error.name === 'TimeoutError') return 'timeout';
    return error instanceof SyntaxError ? 'invalid' : 'unreachable';
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const start = performance.now();
  const result = await probe(process.env.BACKEND_PORT ?? '3000');
  console.log(JSON.stringify({ at: new Date().toISOString(), check: 'backend-liveness',
    result, elapsedMs: Math.round(performance.now() - start) }));
  process.exitCode = result === 'ok' ? 0 : 1;
}
