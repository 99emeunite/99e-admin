import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';

const webDir = fs.mkdtempSync(path.join(os.tmpdir(), 'admin-scouts-web-'));
fs.writeFileSync(path.join(webDir, 'index.html'), '<!doctype html><title>t</title>');
fs.writeFileSync(path.join(webDir, 'main.dart.js'), 'main();');
const server = http.createServer(createApp({ db: openDb(':memory:'), config: { webDir } }));
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;
after(() => {
  server.close();
  fs.rmSync(webDir, { recursive: true, force: true });
});

const get = async (p, headers = {}) => {
  const res = await fetch(base + p, { headers });
  return { status: res.status, headers: res.headers, body: await res.text() };
};

test('a browser that already has the app file is told it has not changed, without the file', async () => {
  const first = await get('/main.dart.js');
  assert.equal(first.status, 200);
  assert.equal(first.body, 'main();');
  assert.equal(first.headers.get('cache-control'), 'no-cache');
  const etag = first.headers.get('etag');
  assert.match(etag, /^W\/"/);

  const again = await get('/main.dart.js', { 'If-None-Match': etag });
  assert.equal(again.status, 304);
  assert.equal(again.body, '');
  assert.equal(again.headers.get('etag'), etag);
  assert.ok(again.headers.get('content-security-policy'));

  const byDate = await get('/main.dart.js', { 'If-Modified-Since': first.headers.get('last-modified') });
  assert.equal(byDate.status, 304);
});

test('a file written in the last half millisecond of a second is not sent again to a browser that only checks the date', async () => {
  // Node gives such a file the date of the second after: `stat.mtime` rounds the half millisecond up.
  const at = Math.floor(Date.now() / 1000) + 0.9997;
  fs.utimesSync(path.join(webDir, 'main.dart.js'), at, at);
  const first = await get('/main.dart.js');

  const byDate = await get('/main.dart.js', { 'If-Modified-Since': first.headers.get('last-modified') });
  assert.equal(byDate.status, 304);
});

test('an app file changed since the browser got it is sent again', async () => {
  const first = await get('/main.dart.js');
  const later = new Date(Date.now() + 60_000);
  fs.writeFileSync(path.join(webDir, 'main.dart.js'), 'main(2);');
  fs.utimesSync(path.join(webDir, 'main.dart.js'), later, later);

  const again = await get('/main.dart.js', {
    'If-None-Match': first.headers.get('etag'),
    'If-Modified-Since': first.headers.get('last-modified'),
  });
  assert.equal(again.status, 200);
  assert.equal(again.body, 'main(2);');
});

test('after a rollback to an older version, a browser that only checks the date gets the older file', async () => {
  const first = await get('/main.dart.js');
  const older = new Date(Date.parse(first.headers.get('last-modified')) - 86_400_000);
  fs.writeFileSync(path.join(webDir, 'main.dart.js'), 'main(0);');
  fs.utimesSync(path.join(webDir, 'main.dart.js'), older, older);

  const again = await get('/main.dart.js', { 'If-Modified-Since': first.headers.get('last-modified') });
  assert.equal(again.status, 200);
  assert.equal(again.body, 'main(0);');
});

test('a page address the app opens on is checked against index.html', async () => {
  const first = await get('/home/progress');
  assert.equal(first.status, 200);
  const again = await get('/books/3', { 'If-None-Match': first.headers.get('etag') });
  assert.equal(again.status, 304);
});

test('the qa web app has its « TEST » icons, and prod the plain ones', async () => {
  const appWeb = path.resolve(import.meta.dirname, '../app/web');
  const { icons } = JSON.parse(fs.readFileSync(path.join(appWeb, 'manifest.json'), 'utf8'));
  const served = ['favicon.png', ...icons.map((icon) => icon.src)];
  for (const [testIcons, folder] of [[true, 'test'], [false, '']]) {
    const env = http.createServer(createApp({ db: openDb(':memory:'), config: { webDir: appWeb, testIcons } }));
    await new Promise((r) => env.listen(0, '127.0.0.1', r));
    const address = `http://127.0.0.1:${env.address().port}`;
    try {
      for (const icon of served) {
        const body = Buffer.from(await (await fetch(`${address}/${icon}`)).arrayBuffer());
        assert.ok(body.equals(fs.readFileSync(path.join(appWeb, folder, icon))), `${icon}, testIcons ${testIcons}`);
      }
      assert.equal(await (await fetch(`${address}/home`)).text(), fs.readFileSync(path.join(appWeb, 'index.html'), 'utf8'));
    } finally {
      env.close();
    }
  }
});

test('the loading page is light or dark as the member chose on the device, as the device is without a choice', () => {
  const source = fs.readFileSync(new URL('../app/web/theme.js', import.meta.url), 'utf8');
  const asDevice = '(prefers-color-scheme: dark)';
  // What shared_preferences writes in the browser: its own prefix, the value in JSON.
  for (const [kept, media] of [[null, asDevice], ['"dark"', 'all'], ['"light"', 'not all']]) {
    const dark = { media: asDevice };
    vm.runInNewContext(source, {
      localStorage: { getItem: (key) => (key === 'flutter.brightness' ? kept : null) },
      document: { getElementById: (id) => (id === 'dark' ? dark : null) },
    });
    assert.equal(dark.media, media, `kept: ${kept}`);
  }
});
