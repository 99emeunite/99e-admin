import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

// A fresh server with an empty database, so each test starts before the first account.
async function start(config = {}) {
  const server = http.createServer(createApp({ db: openDb(':memory:'), config: { webDir: '/nonexistent', ...config } }));
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  servers.push(server);
  const base = `http://127.0.0.1:${server.address().port}`;
  return async (path, body) => {
    const res = await fetch(base + path, body
      ? { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }
      : {});
    return { status: res.status, data: await res.json() };
  };
}

const account = (extra = {}) => ({ email: 'admin@example.be', password: 'correct horse', name: 'Admin', ...extra });
const CODE = 'GREEN-OWL-42';

test('no setup code: first account registers as today', async () => {
  const call = await start();
  assert.deepEqual((await call('/api/auth/status')).data, { needsSetup: true, passwordReset: false, setupCodeRequired: false, googleClientId: null, googleCode: false, googleApiKey: null, app: 'admin-scouts', revision: null });
  const r = await call('/api/auth/register', account());
  assert.equal(r.status, 201);
  assert.equal(r.data.user.isAdmin, true);
});

test('setup code configured: status says so', async () => {
  const call = await start({ setupCode: CODE });
  const { data } = await call('/api/auth/status');
  assert.equal(data.needsSetup, true);
  assert.equal(data.setupCodeRequired, true);
});

test('refused without code, with wrong code, with wrong length', async () => {
  const call = await start({ setupCode: CODE });
  for (const setupCode of [undefined, 'GREEN-OWL-43', 'X']) {
    const r = await call('/api/auth/register', account({ setupCode }));
    assert.equal(r.status, 400, `setupCode=${setupCode}`);
    assert.equal(r.data.error, 'invalid_setup_code');
  }
  assert.equal((await call('/api/auth/status')).data.needsSetup, true);
});

test('accepted with the right code, spaces trimmed', async () => {
  const call = await start({ setupCode: CODE });
  const r = await call('/api/auth/register', account({ setupCode: `  ${CODE} ` }));
  assert.equal(r.status, 201);
  assert.equal(r.data.user.isAdmin, true);
});

test('not needed once a user exists', async () => {
  const call = await start({ setupCode: CODE });
  assert.equal((await call('/api/auth/register', account({ setupCode: CODE }))).status, 201);
  assert.deepEqual((await call('/api/auth/status')).data, { needsSetup: false, passwordReset: false, setupCodeRequired: false, googleClientId: null, googleCode: false, googleApiKey: null, app: 'admin-scouts', revision: null });
  const second = await call('/api/auth/register', account({ email: 'kid@example.be', setupCode: CODE }));
  assert.equal(second.status, 400);
  assert.equal(second.data.error, 'invalid_invite');
});

test('status shows the commit the server was built from', async () => {
  const call = await start({ revision: '51fb3e644b06939058c5b3f069dcc8a34f9efdfd' });
  assert.equal((await call('/api/auth/status')).data.revision, '51fb3e644b06939058c5b3f069dcc8a34f9efdfd');
});
