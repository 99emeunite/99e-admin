import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';

// Google's ID tokens, signed as in test/google.test.js.
const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');
const pair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = { ...pair.publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256' };
function idToken(email) {
  const payload = { iss: 'https://accounts.google.com', aud: 'client-1', sub: `sub-${email}`, email, email_verified: true, exp: Math.floor(Date.now() / 1000) + 3600 };
  const head = `${b64({ alg: 'RS256', kid: 'k1', typ: 'JWT' })}.${b64(payload)}`;
  return `${head}.${crypto.sign('RSA-SHA256', Buffer.from(head), pair.privateKey).toString('base64url')}`;
}

const DRIVE_FILE = 'https://www.googleapis.com/auth/drive.file';
const json = (body, status = 200) => new Response(JSON.stringify(body), { status });

/**
 * Google as the server reaches it. [codes]: what the popup's code stands for, by code:
 * { email, scope, refreshToken }. The Drive of each account holds the folders made in it.
 */
function fakeGoogle(codes) {
  const google = { folders: new Map(), revoked: [], made: [], enabled: true };
  google.token = async (url, init) => {
    const form = new URLSearchParams(init.body);
    if (url.endsWith('/revoke')) {
      google.revoked.push(form.get('token'));
      return json({});
    }
    const grant = codes[form.get('code')];
    if (!grant) return json({ error: 'invalid_grant' }, 400);
    return json({
      id_token: idToken(grant.email),
      access_token: `access-${grant.email}`,
      scope: grant.scope ?? `openid email ${DRIVE_FILE}`,
      ...(grant.refreshToken ? { refresh_token: grant.refreshToken } : {}),
    });
  };
  google.drive = async (url, init = {}) => {
    if (!google.enabled) return json({ error: { status: 'PERMISSION_DENIED' } }, 403);
    const email = init.headers.Authorization.replace('Bearer access-', '');
    const { pathname } = new URL(url);
    if (init.method === 'POST') {
      const body = JSON.parse(init.body);
      const id = `folder-${google.made.length + 1}`;
      google.made.push({ email, ...body });
      google.folders.set(id, { email, trashed: false });
      return json({ id });
    }
    const folder = google.folders.get(pathname.split('/').at(-1));
    return folder?.email === email ? json({ id: pathname.split('/').at(-1), trashed: folder.trashed }) : json({}, 404);
  };
  return google;
}

const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start(google, config = {}) {
  const app = createApp({
    db: openDb(':memory:'),
    config: {
      webDir: '/nonexistent',
      googleClientId: 'client-1',
      googleClientSecret: 'shh',
      googleKeys: async () => ({ keys: [jwk], maxAgeMs: 3_600_000 }),
      googleToken: google.token,
      googleDrive: google.drive,
      ...config,
    },
  });
  const server = http.createServer(app);
  servers.push(server);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = async (path, { method = 'GET', body, token } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: {
        ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, data: await res.json() };
  };
  const admin = (await call('/api/auth/register', { method: 'POST', body: { email: 'akela@example.be', name: 'Akela', password: 'correct horse' } })).data.token;
  const link = (code) => call('/api/admin/drive', { method: 'POST', token: admin, body: { code } });
  const drive = async () => (await call('/api/admin/drive', { token: admin })).data.drive;
  const unlink = () => call('/api/admin/drive', { method: 'DELETE', token: admin });
  return { call, admin, link, drive, unlink };
}

describe('The Google Drive of the receipts', () => {
  test('an administrator links a Google account: the app’s folder is made in its Drive, and the page names the account', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    const { link, drive } = await start(google);
    assert.equal(await drive(), null);

    const linked = await link('code-1');
    assert.equal(linked.status, 200);
    assert.deepEqual(google.made, [{ email: 'unite@gmail.com', name: '99e Admin', mimeType: 'application/vnd.google-apps.folder' }]);
    const { linkedAt, ...shown } = await drive();
    assert.deepEqual(shown, { email: 'unite@gmail.com', folderId: 'folder-1' });
    assert.ok(Date.now() - linkedAt < 60_000);
    assert.deepEqual(linked.data.drive, { ...shown, linkedAt });
  });

  test('a code Google refuses, or a consent without the Drive permission, links nothing and keeps the session', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: 'openid email' } });
    const { link, drive } = await start(google);
    const forged = await link('code-9');
    assert.deepEqual([forged.status, forged.data.error], [400, 'invalid_google_token']);
    const unticked = await link('code-1');
    assert.deepEqual([unticked.status, unticked.data.error], [400, 'drive_not_granted']);
    assert.equal(await drive(), null);
    assert.deepEqual(google.made, []);
  });

  test('the same account linked again keeps its folder and its grant; a folder gone from its Drive is made again', async () => {
    const google = fakeGoogle({
      'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
      'code-2': { email: 'unite@gmail.com' },
      'code-3': { email: 'unite@gmail.com' },
    });
    const { link, drive } = await start(google);
    await link('code-1');
    assert.equal((await link('code-2')).status, 200);
    assert.equal((await drive()).folderId, 'folder-1');
    assert.deepEqual(google.revoked, []);

    google.folders.get('folder-1').trashed = true;
    assert.equal((await link('code-3')).status, 200);
    assert.equal((await drive()).folderId, 'folder-2');
  });

  test('another account takes the place of the one linked, whose grant is given back to Google', async () => {
    const google = fakeGoogle({
      'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
      'code-2': { email: 'tresorier@gmail.com', refreshToken: 'lasting-2' },
    });
    const { link, drive } = await start(google);
    await link('code-1');
    assert.equal((await link('code-2')).status, 200);
    const { email, folderId } = await drive();
    assert.deepEqual({ email, folderId }, { email: 'tresorier@gmail.com', folderId: 'folder-2' });
    assert.deepEqual(google.revoked, ['lasting-1']);
  });

  test('an account Google gives no lasting grant for is refused, unless it is the one linked', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com' } });
    const { link, drive } = await start(google);
    const refused = await link('code-1');
    assert.deepEqual([refused.status, refused.data.error], [409, 'drive_grant_missing']);
    assert.equal(await drive(), null);
    assert.deepEqual(google.made, []);
  });

  test('a Drive that refuses the folder (its API not enabled) links nothing', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    google.enabled = false;
    const { link, drive } = await start(google);
    const refused = await link('code-1');
    assert.deepEqual([refused.status, refused.data.error], [503, 'drive_unavailable']);
    assert.equal(await drive(), null);
  });

  test('an administrator unlinks the Drive: its grant is given back to Google', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    const { link, drive, unlink } = await start(google);
    await link('code-1');
    assert.equal((await unlink()).status, 200);
    assert.equal(await drive(), null);
    assert.deepEqual(google.revoked, ['lasting-1']);
  });

  test('a server without the Google client’s secret links no Drive', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    const { link } = await start(google, { googleClientSecret: null });
    assert.equal((await link('code-1')).status, 404);
  });
});
