const test = require('node:test');
const assert = require('node:assert');
const { check } = require('./check-api-url.js');

const HOST = 'api.example.com';

test('onaylı host ve /api/v1 kabul edilir', () => {
  assert.strictEqual(check('https://api.example.com/api/v1', HOST), null);
  assert.strictEqual(check('https://API.example.com/api/v1/', HOST), null);
});

test('izinli host tanımlı değilse reddedilir', () => {
  assert.ok(check('https://api.example.com/api/v1', ''));
});

for (const bad of [
  'https://other.com/api/v1',
  'http://api.example.com/api/v1',
  'https://192.168.1.10/api/v1',
  'https://[::1]/api/v1',
  'https:///',
  'https://',
  'https://localhost/api/v1',
  'https://localhost./api/v1',
  'https://real.invalid./api/v1',
  'https://api.example.com./api/v1',
  'https://u:p@api.example.com/api/v1',
  'https://api.example.com/api/v1?x=1',
  'https://api.example.com/api/v1?',
  'https://api.example.com/api/v1#x',
  'https://api.example.com:8443/api/v1',
  'https://api.example.com/x',
  ' https://api.example.com/api/v1',
  'https://api.example.com/api/v1\n',
  'https:api.example.com/api/v1',
  'https:/api.example.com/api/v1',
  'https:///api.example.com/api/v1',
  'https:\\\\api.example.com/api/v1',
  'https://api.example.com:443/api/v1',
  'https://api.example.com/a/../api/v1',
  'https://api.example.com/api/v1//',
]) {
  test(`reddedilir: ${JSON.stringify(bad)}`, () => {
    assert.ok(check(bad, HOST));
  });
}

for (const badHost of ['localhost', 'localhost.', '192.168.1.10', '[::1]', 'real.invalid', 'api.example.com.', 'api.example.com:443']) {
  test(`izinli host olarak reddedilir: ${badHost}`, () => {
    assert.ok(check(`https://${badHost}/api/v1`, badHost));
  });
}
