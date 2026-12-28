import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { fakeGoogle, googleConfig } from './fake-google.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start(google, config = {}) {
  const app = createApp({
    db: openDb(':memory:'),
    config: { webDir: '/nonexistent', ...googleConfig(google), ...config },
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
  test('the page says of a linked account that Google refuses its access, until it is linked again', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' }, 'code-2': { email: 'unite@gmail.com', refreshToken: 'lasting-2' } });
    const { link, drive } = await start(google);
    await link('code-1');
    google.revoked.push('lasting-1');
    assert.equal((await drive()).accessLost, true);
    assert.equal((await link('code-2')).data.drive.accessLost, false);
    assert.equal((await drive()).accessLost, false);
  });

  test('an administrator links a Google account: the app’s folder is made in its Drive, and the page names the account', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    const { link, drive } = await start(google);
    assert.equal(await drive(), null);

    const linked = await link('code-1');
    assert.equal(linked.status, 200);
    assert.deepEqual([...google.files.values()], [{ email: 'unite@gmail.com', name: '99e Admin', mimeType: 'application/vnd.google-apps.folder', trashed: false }]);
    const { linkedAt, ...shown } = await drive();
    assert.deepEqual(shown, { email: 'unite@gmail.com', folderId: 'file-1', folderName: '99e Admin', backup: null, accessLost: false });
    assert.ok(Date.now() - linkedAt < 60_000);
    assert.deepEqual(linked.data.drive, { ...shown, linkedAt });
  });

  test('a server named for qa makes its folder under its own name; linked again, it keeps the folder under the name the account gave it', async () => {
    const google = fakeGoogle({
      'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
      'code-2': { email: 'unite@gmail.com' },
    });
    const { link, drive } = await start(google, { driveFolder: '99e Admin Test' });
    await link('code-1');
    assert.deepEqual(google.listed('unite@gmail.com', undefined), ['99e Admin Test/']);

    google.files.get('file-1').name = 'Tickets Test';
    assert.equal((await link('code-2')).status, 200);
    const { folderId, folderName } = await drive();
    assert.deepEqual({ folderId, folderName }, { folderId: 'file-1', folderName: 'Tickets Test' });
    assert.deepEqual(google.listed('unite@gmail.com', undefined), ['Tickets Test/']);
  });

  test('the folder an administrator chooses must be a folder of the linked account, and not one the app made in it', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    const { call, admin, link, drive } = await start(google);
    const choose = (folderId) => call('/api/admin/drive', { method: 'PATCH', token: admin, body: { folderId } });
    assert.deepEqual((await choose('file-1')).data.error, 'drive_not_linked');
    await link('code-1');

    const elsewhere = google.made('tresorier@gmail.com', { name: 'Compta', mimeType: 'application/vnd.google-apps.folder' });
    const sheet = google.made('unite@gmail.com', { name: 'Budget', mimeType: 'application/vnd.google-apps.spreadsheet' });
    const binned = google.made('unite@gmail.com', { name: 'Vieux', mimeType: 'application/vnd.google-apps.folder', trashed: true });
    const year = google.made('unite@gmail.com', { name: '2026-2027', mimeType: 'application/vnd.google-apps.folder', parents: ['file-1'], appProperties: { year: '2026' } });
    for (const folderId of [elsewhere, sheet, binned, 'file-99']) {
      const refused = await choose(folderId);
      assert.deepEqual([refused.status, refused.data.error], [400, 'drive_folder_unreachable'], folderId);
    }
    const own = await choose(year);
    assert.deepEqual([own.status, own.data.error], [400, 'drive_folder_inside']);
    assert.equal((await drive()).folderId, 'file-1');
  });

  test('a code Google refuses, or a consent without the Drive permission, links nothing and keeps the session', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: 'openid email' } });
    const { link, drive } = await start(google);
    const forged = await link('code-9');
    assert.deepEqual([forged.status, forged.data.error], [400, 'invalid_google_token']);
    const unticked = await link('code-1');
    assert.deepEqual([unticked.status, unticked.data.error], [400, 'drive_not_granted']);
    assert.equal(await drive(), null);
    assert.equal(google.files.size, 0);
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
    assert.equal((await drive()).folderId, 'file-1');
    assert.deepEqual(google.revoked, []);

    google.files.get('file-1').trashed = true;
    assert.equal((await link('code-3')).status, 200);
    assert.equal((await drive()).folderId, 'file-2');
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
    assert.deepEqual({ email, folderId }, { email: 'tresorier@gmail.com', folderId: 'file-2' });
    assert.deepEqual(google.revoked, ['lasting-1']);
  });

  test('an account Google gives no lasting grant for is refused, unless it is the one linked', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com' } });
    const { link, drive } = await start(google);
    const refused = await link('code-1');
    assert.deepEqual([refused.status, refused.data.error], [409, 'drive_grant_missing']);
    assert.equal(await drive(), null);
    assert.equal(google.files.size, 0);
  });

  test('a Drive whose API the Google Cloud project has not enabled links nothing, and says so', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    google.enabled = false;
    const { link, drive } = await start(google);
    const refused = await link('code-1');
    assert.deepEqual([refused.status, refused.data.error], [503, 'drive_api_disabled']);
    assert.equal(await drive(), null);
  });

  test('a Drive that fails links nothing, and is told apart from one whose API is not enabled', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
    google.down = true;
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
