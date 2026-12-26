// Keeps the app's own files as the server last gave them, so that the app opens without a
// connection. The server is asked first: a new version is the one that opens as soon as it is
// deployed. What /api answers is the app's to keep (lib/data/app_state.dart).
const KEPT = 'app';
// On a connection that hardly passes anything, a file the browser has kept is not waited for longer.
const PATIENCE_MS = 4000;

const ours = (url) => url.origin === self.location.origin && !url.pathname.startsWith('/api/');
// An address without an extension is a page of the app: the server answers each with the same index.html.
const keyOf = (url) => (/\.[^/]+$/.test(url.pathname) ? url.href : '/');

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url);
  if (event.request.method === 'GET' && ours(url)) event.respondWith(serve(event, url));
});

async function serve(event, url) {
  const cache = await caches.open(KEPT);
  const key = keyOf(url);
  const kept = await cache.match(key);
  const fresh = fetch(event.request).then(async (response) => {
    // The server's validator: a file unchanged since it was kept (5.5 MB for the app itself) is not written again.
    const same = kept && kept.headers.get('ETag') && kept.headers.get('ETag') === response.headers.get('ETag');
    if (response.ok && !same) await cache.put(key, response.clone());
    return response;
  });
  if (!kept) return fresh;
  // Still kept up to date when the answer comes after the kept file was served.
  event.waitUntil(fresh.catch(() => {}));
  const late = new Promise((resolve) => setTimeout(resolve, PATIENCE_MS));
  // A server that is being deployed answers 502 or 503 for a moment.
  return Promise.race([fresh.then((response) => (response.status >= 500 ? kept : response)).catch(() => kept), late.then(() => kept)]);
}

// A first visit loads its files before the worker is there: once drawn, the page tells which
// (flutter_bootstrap.js), and the browser, which has just received them, gives them again. A page about
// to open a new version asks the same, and is answered on its port once they are kept.
self.addEventListener('message', (event) => {
  const keep = async (address) => {
    const url = new URL(address);
    if (!ours(url)) return;
    const response = await fetch(address);
    if (response.ok) await (await caches.open(KEPT)).put(keyOf(url), response);
  };
  event.waitUntil(Promise.all(event.data.keep.map((address) => keep(address).catch(() => {}))).then(() => event.ports[0]?.postMessage('kept')));
});

// A notification of the server (server/push.js), shown even with the app closed: touched, it opens
// its page of the app, in the app's window if there is one.
self.addEventListener('push', (event) => {
  const { title, body, url } = event.data.json();
  event.waitUntil(self.registration.showNotification(title, { body, icon: 'icons/Icon-192.png', badge: 'icons/Icon-192.png', data: { url } }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const address = new URL(event.notification.data.url, self.location.origin).href;
  const show = async () => {
    const [open] = await self.clients.matchAll({ type: 'window' });
    if (!open) return self.clients.openWindow(address);
    await open.navigate(address);
    return open.focus();
  };
  event.waitUntil(show());
});
