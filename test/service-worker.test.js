import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';

const source = fs.readFileSync(new URL('../app/web/sw.js', import.meta.url), 'utf8');
const ORIGIN = 'https://admin.test';

/**
 * The browser as the service worker sees it. [server]: what it answers by path, changed by a test
 * as a deploy would; `null` for no connection, a number of milliseconds for a connection that slow.
 */
function browser(server) {
  const listeners = {};
  const kept = new Map();
  const cache = {
    match: async (key) => kept.get(new URL(key, ORIGIN).href)?.clone(),
    put: async (key, response) => {
      kept.set(new URL(key, ORIGIN).href, response);
      cache.writes++;
    },
    writes: 0,
  };
  const context = vm.createContext({
    URL,
    Request,
    Promise,
    // The worker's own wait must not hold a test that got its answer.
    setTimeout: (run, ms) => setTimeout(run, ms).unref(),
    caches: { open: async () => cache },
    fetch: async (request) => {
      if (server.connection === null) throw new TypeError('Failed to fetch');
      if (server.connection) await new Promise((r) => setTimeout(r, server.connection));
      const answer = server.files[new URL(request.url ?? request).pathname] ?? server.files['/index.html'];
      return new Response(answer.body, { status: answer.status ?? 200, headers: { ETag: answer.etag } });
    },
    self: {
      location: new URL(ORIGIN),
      addEventListener: (type, listener) => (listeners[type] = listener),
      skipWaiting() {},
      clients: {
        claim: async () => {},
        matchAll: async () => windows,
        openWindow: async (address) => windows.push(windowAt(address)),
      },
      registration: { showNotification: async (title, options) => shown.push({ title, ...options }) },
    },
  });
  // The app's windows, each at its address, the one in front last told so.
  const windows = [];
  const windowAt = (address) => {
    const open = { address, focused: false, navigate: async (to) => (open.address = to), focus: async () => (open.focused = true) };
    return open;
  };
  const shown = [];
  vm.runInContext(source, context);
  return {
    cache,
    windows,
    shown,
    /** The app, open at [path]. */
    open: (path) => windows.push(windowAt(ORIGIN + path)),
    /** The push service delivers [message]. */
    async pushed(message) {
      const waited = [];
      listeners.push({ data: { json: () => message }, waitUntil: (p) => waited.push(p) });
      await Promise.all(waited);
    },
    /** The member touches the notification shown last. */
    async touched() {
      const waited = [];
      let closed = false;
      listeners.notificationclick({ notification: { data: shown.at(-1).data, close: () => (closed = true) }, waitUntil: (p) => waited.push(p) });
      await Promise.all(waited);
      return closed;
    },
    /** What the page gets for [path]; `undefined` when the worker leaves the request to the browser. */
    async get(path, method = 'GET') {
      let answer;
      const waited = [];
      listeners.fetch({ request: new Request(ORIGIN + path, { method }), respondWith: (r) => (answer = r), waitUntil: (p) => waited.push(p) });
      const response = await answer;
      await Promise.all(waited);
      return response && { status: response.status, body: await response.text() };
    },
    /** The page, drawn, tells the worker the addresses it loaded. */
    async loaded(...addresses) {
      const waited = [];
      listeners.message({ data: { keep: addresses }, ports: [], waitUntil: (p) => waited.push(p) });
      await Promise.all(waited);
    },
    /** The page asks for the latest of the addresses it loaded, and waits for the worker's answer. */
    latest: (...addresses) =>
      new Promise((resolve) => listeners.message({ data: { keep: addresses }, ports: [{ postMessage: resolve }], waitUntil() {} })),
  };
}

const app = (version) => ({
  connection: 0,
  files: {
    '/index.html': { body: `index ${version}`, etag: `"index-${version}"` },
    '/main.dart.wasm': { body: `app ${version}`, etag: `"app-${version}"` },
  },
});

test('the app opens without a connection on any of its pages, with the files the server gave last', async () => {
  const server = app(1);
  const page = browser(server);
  assert.equal((await page.get('/')).body, 'index 1');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 1');

  server.connection = null;
  assert.equal((await page.get('/compta/sections/3/years/1')).body, 'index 1');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 1');
});

test('a first visit, whose files came before the worker, opens again without a connection once the page has told the worker what it loaded', async () => {
  const server = app(1);
  const page = browser(server);
  await page.loaded(`${ORIGIN}/sales/sections/1`, `${ORIGIN}/main.dart.wasm`, `${ORIGIN}/api/me`, 'https://fonts.gstatic.com/s/roboto.woff2');
  assert.equal(page.cache.writes, 2);

  server.connection = null;
  assert.equal((await page.get('/')).body, 'index 1');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 1');
});

test('a file never received fails without a connection, as it would without the worker', async () => {
  const page = browser({ ...app(1), connection: null });
  await assert.rejects(page.get('/main.dart.wasm'), TypeError);
});

test('with a connection, a new version opens at once, and is the one kept', async () => {
  const server = app(1);
  const page = browser(server);
  await page.get('/sales');
  await page.get('/main.dart.wasm');

  Object.assign(server, app(2));
  assert.equal((await page.get('/sales')).body, 'index 2');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 2');
  server.connection = null;
  assert.equal((await page.get('/')).body, 'index 2');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 2');
});

test('a file the server has not changed is not written again on the device', async () => {
  const page = browser(app(1));
  await page.get('/main.dart.wasm');
  await page.get('/main.dart.wasm');
  assert.equal(page.cache.writes, 1);
});

test('while the server is being deployed and answers 503, the app opens with the files kept', async () => {
  const server = app(1);
  const page = browser(server);
  await page.get('/');
  server.files['/index.html'] = { body: 'no machine', status: 503, etag: null };
  assert.deepEqual(await page.get('/'), { status: 200, body: 'index 1' });
});

test('on a connection that hardly passes anything, a kept file is served after 4 seconds, and the answer that comes later is kept', async () => {
  const server = app(1);
  const page = browser(server);
  await page.get('/main.dart.wasm');

  Object.assign(server, app(2), { connection: 4300 });
  const started = Date.now();
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 1');
  assert.ok(Date.now() - started >= 4000);
  server.connection = null;
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 2');
});

test('a page that opens the new version waits for the worker to keep it: it then opens however slow the connection', async () => {
  const server = app(1);
  const page = browser(server);
  await page.get('/');
  await page.get('/main.dart.wasm');

  Object.assign(server, app(2));
  await page.latest(`${ORIGIN}/attestations`, `${ORIGIN}/main.dart.wasm`);
  server.connection = null;
  assert.equal((await page.get('/attestations')).body, 'index 2');
  assert.equal((await page.get('/main.dart.wasm')).body, 'app 2');
  await page.latest(`${ORIGIN}/main.dart.wasm`);
});

test('what the API answers, and what the app sends, is left to the app', async () => {
  const page = browser(app(1));
  assert.equal(await page.get('/api/members'), undefined);
  assert.equal(await page.get('/privacy.html', 'POST'), undefined);
  assert.equal(page.cache.writes, 0);
});

test('a notification of the server is shown with the app closed; touched, it opens its page of the app, in the app’s window if one is open', async () => {
  const page = browser(app(1));
  await page.pushed({ title: 'Demain : Sortie des poubelles', body: 'C’est le tour de la meute.', url: '/rooms/tasks' });
  assert.deepEqual(page.shown.map((n) => [n.title, n.body, n.icon]), [['Demain : Sortie des poubelles', 'C’est le tour de la meute.', 'icons/Icon-192.png']]);

  assert.equal(await page.touched(), true);
  assert.deepEqual(page.windows.map((w) => w.address), [`${ORIGIN}/rooms/tasks`]);

  const other = browser(app(1));
  other.open('/compta');
  await other.pushed({ title: 'Aujourd’hui : Nettoyage', body: 'C’est le tour de la troupe.', url: '/rooms/tasks' });
  await other.touched();
  assert.deepEqual(other.windows.map((w) => [w.address, w.focused]), [[`${ORIGIN}/rooms/tasks`, true]]);
});
