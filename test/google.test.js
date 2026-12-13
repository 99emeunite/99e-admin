import { test } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { createGoogleVerifier } from '../server/google.js';

const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');
const newPair = () => crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const pair = newPair();
const jwk = { ...pair.publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256' };

const NOW = 1_800_000_000_000;
const INVALID = { status: 401, code: 'invalid_google_token' };

function sign(payload, { kid = 'k1', alg = 'RS256', key = pair.privateKey } = {}) {
  const head = `${b64({ alg, kid, typ: 'JWT' })}.${b64(payload)}`;
  const sig = alg === 'RS256' ? crypto.sign('RSA-SHA256', Buffer.from(head), key).toString('base64url') : '';
  return `${head}.${sig}`;
}

const payload = (over = {}) => ({
  iss: 'https://accounts.google.com',
  aud: 'client-1',
  sub: 'g-1',
  email: 'Marie@Gmail.com',
  email_verified: true,
  name: 'Marie',
  exp: NOW / 1000 + 3600,
  ...over,
});

function setup({ fetchKeys, now } = {}) {
  const calls = { n: 0 };
  const clock = { t: NOW };
  const verifier = createGoogleVerifier({
    clientId: 'client-1',
    fetchKeys:
      fetchKeys ??
      (async () => {
        calls.n += 1;
        return { keys: [jwk], maxAgeMs: 3600_000 };
      }),
    now: now ?? (() => clock.t),
  });
  return { verifier, calls, clock };
}

test('valid token returns sub, lower-cased email and name', async () => {
  const { verifier } = setup();
  assert.deepEqual(await verifier.verify(sign(payload())), {
    sub: 'g-1',
    email: 'marie@gmail.com',
    name: 'Marie',
  });
});

test('iss without https is accepted', async () => {
  const { verifier } = setup();
  const r = await verifier.verify(sign(payload({ iss: 'accounts.google.com' })));
  assert.equal(r.sub, 'g-1');
});

test('missing name gives null', async () => {
  const { verifier } = setup();
  const r = await verifier.verify(sign(payload({ name: undefined })));
  assert.equal(r.name, null);
});

test('bad signature is rejected', async () => {
  const { verifier } = setup();
  await assert.rejects(verifier.verify(sign(payload(), { key: newPair().privateKey })), INVALID);
});

test('alg other than RS256 is rejected', async () => {
  const { verifier } = setup();
  await assert.rejects(verifier.verify(sign(payload(), { alg: 'none' })), INVALID);
});

test('wrong aud, wrong iss, unverified e-mail and garbage are rejected', async () => {
  const { verifier } = setup();
  await assert.rejects(verifier.verify(sign(payload({ aud: 'other' }))), INVALID);
  await assert.rejects(verifier.verify(sign(payload({ iss: 'https://evil.example' }))), INVALID);
  await assert.rejects(verifier.verify(sign(payload({ email_verified: false }))), INVALID);
  await assert.rejects(verifier.verify('abc'), INVALID);
});

test('expiry honours a 60 s leeway', async () => {
  const { verifier } = setup();
  await assert.rejects(verifier.verify(sign(payload({ exp: NOW / 1000 - 61 }))), INVALID);
  const r = await verifier.verify(sign(payload({ exp: NOW / 1000 - 30 })));
  assert.equal(r.sub, 'g-1');
});

test('unknown kid refetches once', async () => {
  let n = 0;
  const { verifier } = setup({
    fetchKeys: async () => {
      n += 1;
      return { keys: n === 1 ? [] : [jwk], maxAgeMs: 3600_000 };
    },
  });
  const r = await verifier.verify(sign(payload()));
  assert.equal(r.sub, 'g-1');
  assert.equal(n, 2);
  await assert.rejects(verifier.verify(sign(payload(), { kid: 'zz' })), INVALID);
  assert.equal(n, 2);
});

test('keys are cached for maxAgeMs', async () => {
  const { verifier, calls, clock } = setup();
  await verifier.verify(sign(payload({ exp: NOW / 1000 + 99999 })));
  await verifier.verify(sign(payload({ exp: NOW / 1000 + 99999 })));
  assert.equal(calls.n, 1);
  clock.t += 3600_000 + 1;
  await verifier.verify(sign(payload({ exp: NOW / 1000 + 99999 })));
  assert.equal(calls.n, 2);
});

test('fetchKeys failure gives 503', async () => {
  const { verifier } = setup({
    fetchKeys: async () => {
      throw new Error('network');
    },
  });
  await assert.rejects(verifier.verify(sign(payload())), { status: 503, code: 'google_unavailable' });
});
