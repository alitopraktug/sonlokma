import assert from 'node:assert/strict';
import { test } from 'node:test';
import { probe } from './probe.mjs';

test('only the configured loopback health endpoint can be probed', async () => {
  for (const port of ['0', '65536', '3000@example.com', '443/redirect']) {
    assert.equal(await probe(port, assert.fail), 'configuration');
  }
  assert.equal(await probe('3010', async (url, options) => {
    assert.equal(url, 'http://127.0.0.1:3010/health');
    assert.equal(options.redirect, 'error');
    assert.ok(options.signal);
    return Response.json({ status: 'ok' });
  }), 'ok');
});

test('failure classes never return response data or exception details', async () => {
  assert.equal(await probe('3000', async () => new Response('private', { status: 503 })), 'http');
  assert.equal(await probe('3000', async () => new Response('private')), 'invalid');
  assert.equal(await probe('3000', async () => Response.json({ status: 'down' })), 'invalid');
  assert.equal(await probe('3000', async () => { throw new Error('private'); }), 'unreachable');
  assert.equal(await probe('3000', async () => { throw new DOMException('', 'TimeoutError'); }), 'timeout');
});
