import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  generateToken,
  generateShortCode,
  hashToken,
  hashShortCode,
  isValidToken,
  isValidShortCode
} from '../src/modules/qr/qr-token.js';

test('generates secure QR tokens', () => {
  const tokens = Array.from({ length: 100 }, generateToken);
  assert.equal(new Set(tokens).size, 100);
  assert.ok(tokens.every(isValidToken));
});

test('generates six-character short codes', () => {
  const codes = Array.from({ length: 100 }, generateShortCode);
  assert.ok(codes.every(isValidShortCode));
});

test('hashes QR tokens without storing raw values', () => {
  const token = generateToken();
  const digest = hashToken(token);
  assert.equal(digest.length, 64);
  assert.notEqual(digest, token);
  assert.equal(hashToken(token), digest);
});

test('protects short codes with a keyed hash', () => {
  const code = generateShortCode();
  const secret = 'test-secret-for-qr-at-least-32-characters';
  const digest = hashShortCode(code, secret);

  assert.equal(digest.length, 64);
  assert.notEqual(digest, code);
  assert.equal(hashShortCode(code, secret), digest);
  assert.notEqual(hashShortCode(code, secret + '2'), digest);
  assert.throws(() => hashShortCode(code, 'weak'));
});

test('rejects malformed QR tokens and short codes', () => {
  for (const token of ['', null, 'invalid', 123]) {
    assert.equal(isValidToken(token), false);
  }

  for (const code of ['', null, 'ABC', 'O0I1AB', 'abcdef']) {
    assert.equal(isValidShortCode(code), false);
  }
});
