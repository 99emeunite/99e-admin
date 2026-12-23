// Acceptance tests: run by the pipeline against a deployed environment (qa), after each deploy,
// on what only the deployed app can show: the expected version answers over HTTPS with its
// configuration, the web app is served, and an account can sign in and read its profile.
//   BASE_URL=https://99eme-admin-test.fly.dev REVISION=<sha> npm run acceptance
// ACCEPTANCE_EMAIL and ACCEPTANCE_PASSWORD (an ordinary account kept for these tests) enable the
// signed-in scenario; without them it is skipped. Not part of `npm test`.
import { test, describe } from 'node:test';
import assert from 'node:assert/strict';

const BASE = (process.env.BASE_URL ?? '').replace(/\/+$/, '');
const REVISION = process.env.REVISION?.trim() || null;
const EMAIL = process.env.ACCEPTANCE_EMAIL?.trim() || null;
const PASSWORD = process.env.ACCEPTANCE_PASSWORD || null;
if (!/^https:\/\//.test(BASE)) throw new Error('Set BASE_URL to the https address of the deployed app.');

async function call(path, { method = 'GET', body, token, redirect = 'follow' } = {}) {
  const res = await fetch(BASE + path, {
    method,
    redirect,
    signal: AbortSignal.timeout(30_000),
    headers: {
      ...(body ? { 'Content-Type': 'application/json' } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  return { status: res.status, headers: res.headers, data: text.startsWith('{') ? JSON.parse(text) : text };
}

describe('the deployed server', () => {
  test('is Admin Scouts, at the expected version, set up and with Google sign-in', async () => {
    const { status, data } = await call('/api/auth/status');
    assert.equal(status, 200);
    assert.equal(data.app, 'admin-scouts');
    if (REVISION) assert.equal(data.revision, REVISION, 'the environment does not run the commit just deployed');
    assert.equal(data.needsSetup, false, 'no account yet: the database is empty');
    assert.ok(data.googleClientId, 'GOOGLE_CLIENT_ID is not set');
  });

  test('sends plain HTTP to HTTPS', async () => {
    const res = await fetch(BASE.replace(/^https:/, 'http:') + '/', { redirect: 'manual', signal: AbortSignal.timeout(30_000) });
    assert.ok([301, 302, 307, 308].includes(res.status), `status ${res.status}`);
    assert.match(res.headers.get('location') ?? '', /^https:\/\//);
  });

  test('protects its responses: HSTS behind the proxy, CSP, no framing', async () => {
    for (const path of ['/', '/api/auth/status']) {
      const { headers } = await call(path);
      assert.match(headers.get('strict-transport-security') ?? '', /max-age=\d+/, `${path}: TRUST_PROXY is not set`);
      assert.ok(headers.get('content-security-policy'), `${path}: no CSP`);
      assert.equal(headers.get('x-frame-options'), 'DENY', path);
    }
  });

  test('serves the web app', async () => {
    const page = await call('/');
    assert.equal(page.status, 200);
    assert.match(page.headers.get('content-type') ?? '', /text\/html/);
    assert.match(page.data, /flutter_bootstrap\.js/);
    // sw.js: what lets the app open without a connection.
    for (const file of ['/flutter_bootstrap.js', '/main.dart.js', '/sw.js']) assert.equal((await call(file)).status, 200, file);
  });

  test('refuses the API without a session', async () => {
    assert.equal((await call('/api/me')).status, 401);
  });
});

describe('a signed-in account', { skip: EMAIL && PASSWORD ? false : 'ACCEPTANCE_EMAIL and ACCEPTANCE_PASSWORD are not set' }, () => {
  test('signs in, reads its profile, signs out', async () => {
    const login = await call('/api/auth/login', { method: 'POST', body: { email: EMAIL, password: PASSWORD } });
    assert.equal(login.status, 200, `sign-in refused (${login.data.error ?? login.status})`);
    const token = login.data.token;
    try {
      const me = await call('/api/me', { token });
      assert.equal(me.status, 200);
      assert.equal(me.data.user.email, EMAIL.toLowerCase());
    } finally {
      assert.equal((await call('/api/auth/logout', { method: 'POST', token })).status, 200);
    }
    assert.equal((await call('/api/me', { token })).status, 401, 'the session survives sign-out');
  });
});
