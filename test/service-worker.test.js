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
      clients: { claim: async () => {} },
    },
  });
  vm.runInContext(source, context);
  return {
    cache,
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
      listeners.message({ data: { keep: addresses }, waitUntil: (p) => waited.push(p) });
      await Promise.all(waited);
    },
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

test('what the API answers, and what the app sends, is left to the app', async () => {
  const page = browser(app(1));
  assert.equal(await page.get('/api/members'), undefined);
  assert.equal(await page.get('/privacy.html', 'POST'), undefined);
  assert.equal(page.cache.writes, 0);
});
