import crypto from 'node:crypto';
import { refuseImpersonated } from './auth.js';
import { HttpError } from './http.js';
import { UNIT_STAFF } from './letter.js';

const b64 = (bytes) => Buffer.from(bytes).toString('base64url');
const bytesOf = (text) => (typeof text === 'string' && /^[\w-]+$/.test(text) ? Buffer.from(text, 'base64url') : Buffer.alloc(0));

// The push services of Chrome, Firefox, Edge and Safari. The server posts to the address a browser
// gives it: any other would let an account make it call a host of its own network.
const isPushService = (host) =>
  host === 'fcm.googleapis.com' || ['.push.services.mozilla.com', '.notify.windows.com', '.push.apple.com'].some((service) => host.endsWith(service));

// Where the tasks were before their own module: the only address of theirs that an Android app
// installed then knows. Those since lead it to /tasks (app/lib/ui/router.dart).
export const TASKS_PAGE = '/rooms/tasks';

const VAPID_HOURS = 12;
// A notification a phone did not receive within half a day is about a day gone by.
const KEPT_SECONDS = 12 * 3600;

/**
 * [text] for the browser whose subscription holds [p256dh] and [auth] alone to read (RFC 8291,
 * « aes128gcm »): one record, under a key agreed between the browser's and one made for this message.
 */
function sealed(text, { p256dh, auth }) {
  const browser = bytesOf(p256dh);
  const ecdh = crypto.createECDH('prime256v1');
  const ours = ecdh.generateKeys();
  const hkdf = (secret, salt, info, length) => Buffer.from(crypto.hkdfSync('sha256', secret, salt, info, length));
  const secret = hkdf(ecdh.computeSecret(browser), bytesOf(auth), Buffer.concat([Buffer.from('WebPush: info\0'), browser, ours]), 32);
  const salt = crypto.randomBytes(16);
  const cipher = crypto.createCipheriv('aes-128-gcm', hkdf(secret, salt, 'Content-Encoding: aes128gcm\0', 16), hkdf(secret, salt, 'Content-Encoding: nonce\0', 12));
  // 2 ends the last record.
  const record = Buffer.concat([cipher.update(Buffer.concat([Buffer.from(text), Buffer.from([2])])), cipher.final(), cipher.getAuthTag()]);
  const size = Buffer.alloc(4);
  size.writeUInt32BE(4096);
  return Buffer.concat([salt, size, Buffer.from([ours.length]), ours, record]);
}

const GOOGLE_TOKEN = 'https://oauth2.googleapis.com/token';
const FCM_SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';

/**
 * Firebase Cloud Messaging, which reaches the Android app: [account] is the service account of the
 * Firebase project ({ client_email, private_key, project_id }), [fetchFirebase] reaches Google.
 */
function createFirebase({ account, fetchFirebase }) {
  let access = null;
  async function accessToken() {
    if (access && Date.now() < access.until) return access.token;
    const now = Math.floor(Date.now() / 1000);
    const claims = { iss: account.client_email, scope: FCM_SCOPE, aud: GOOGLE_TOKEN, iat: now, exp: now + 3600 };
    const signed = `${b64(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.${b64(JSON.stringify(claims))}`;
    const assertion = `${signed}.${b64(crypto.sign('RSA-SHA256', Buffer.from(signed), account.private_key))}`;
    const res = await fetchFirebase(GOOGLE_TOKEN, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion }).toString(),
      signal: AbortSignal.timeout(20_000),
    });
    if (!res.ok) throw new Error(`Google gave no access to Firebase (${res.status}): ${await res.text().catch(() => '')}`);
    const granted = await res.json();
    // A minute short of its life, for the call that starts with it to end with it.
    access = { token: granted.access_token, until: Date.now() + (granted.expires_in - 60) * 1000 };
    return access.token;
  }

  /** False for a token Firebase no longer knows: the app was removed, or gave the notifications up. */
  return async function send(token, { title, body, url }) {
    const res = await fetchFirebase(`https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${await accessToken()}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({ message: { token, notification: { title, body }, data: { url }, android: { ttl: `${KEPT_SECONDS}s` } } }),
      signal: AbortSignal.timeout(20_000),
    });
    if (res.ok) return true;
    const answer = await res.text().catch(() => '');
    // Firebase's words for a token that is no device's (any more).
    if (res.status === 404 || (res.status === 400 && /registration token/i.test(answer))) return false;
    if (res.status === 401) access = null;
    throw new Error(`Firebase answered ${res.status}: ${answer}`);
  };
}

/**
 * The notifications the server sends to the devices that asked for them. To a browser, through
 * its own push service (Web Push, RFC 8030), which knows the server by a key pair made once and
 * kept (VAPID, RFC 8292): [fetchPush] reaches the push services. To the Android app, through
 * Firebase, on a server given its service account ([firebase], null otherwise).
 */
export function createPush(db, { fetchPush, firebase }) {
  const toApp = firebase && createFirebase(firebase);

  const keys = () => {
    const kept = db.prepare('SELECT public_key, private_key FROM push_keys').get();
    if (kept) return kept;
    const { publicKey, privateKey } = crypto.generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
    const { x, y } = publicKey.export({ format: 'jwk' });
    // The point as a browser takes it: uncompressed.
    const made = { public_key: b64(Buffer.concat([Buffer.from([4]), Buffer.from(x, 'base64url'), Buffer.from(y, 'base64url')])), private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }) };
    db.prepare('INSERT INTO push_keys (id, public_key, private_key) VALUES (1, ?, ?)').run(made.public_key, made.private_key);
    return made;
  };

  /** Who the server is, for the push service at [origin]. */
  const identity = (origin) => {
    const { public_key: key, private_key: signer } = keys();
    const claims = { aud: origin, exp: Math.floor(Date.now() / 1000) + VAPID_HOURS * 3600, sub: `mailto:${UNIT_STAFF.address}` };
    const signed = `${b64(JSON.stringify({ typ: 'JWT', alg: 'ES256' }))}.${b64(JSON.stringify(claims))}`;
    const signature = crypto.sign('sha256', Buffer.from(signed), { key: signer, dsaEncoding: 'ieee-p1363' });
    return `vapid t=${signed}.${b64(signature)}, k=${key}`;
  };

  // A push service forgets a subscription the browser gave up (404, 410): so does the server.
  async function deliver(device, message) {
    const res = await fetchPush(device.endpoint, {
      method: 'POST',
      headers: {
        Authorization: identity(new URL(device.endpoint).origin),
        'Content-Encoding': 'aes128gcm',
        'Content-Type': 'application/octet-stream',
        TTL: String(KEPT_SECONDS),
      },
      body: sealed(JSON.stringify(message), device),
      signal: AbortSignal.timeout(20_000),
    });
    if (res.status === 404 || res.status === 410) db.prepare('DELETE FROM push_devices WHERE id = ?').run(device.id);
    else if (!res.ok) throw new Error(`the push service answered ${res.status}: ${await res.text().catch(() => '')}`);
    return res.ok;
  }

  async function deliverToApp(app, message) {
    const known = await toApp(app.token, message);
    if (!known) db.prepare('DELETE FROM push_apps WHERE id = ?').run(app.id);
    return known;
  }

  /**
   * Shows [message] ({ title, body, url }: the page it opens) on every device of the accounts
   * [userIds]: on how many it was sent.
   */
  async function notify(userIds, message) {
    const of = JSON.stringify(userIds);
    const browsers = db.prepare('SELECT id, endpoint, p256dh, auth FROM push_devices WHERE user_id IN (SELECT value FROM json_each(?))').all(of);
    const apps = toApp ? db.prepare('SELECT id, token FROM push_apps WHERE user_id IN (SELECT value FROM json_each(?))').all(of) : [];
    const sent = await Promise.all(
      [...browsers.map((device) => deliver(device, message)), ...apps.map((app) => deliverToApp(app, message))].map((sending) =>
        sending.catch((err) => {
          console.error(`A notification was not sent: ${err.message}`);
          return false;
        }),
      ),
    );
    return sent.filter(Boolean).length;
  }

  /**
   * The device of [userId] that subscribed asks for the notifications, and is theirs alone from
   * then on: the Android app by its [token] at Firebase, a browser by its subscription.
   */
  function register(userId, { token, endpoint, p256dh, auth }) {
    // No timing to protect: whether there is a token, not which one.
    // nosemgrep: ajinabraham.njsscan.crypto.timing_attack_node.node_timing_attack
    if (token !== undefined) {
      if (!toApp) throw new HttpError(409, 'push_app_off');
      if (typeof token !== 'string' || !/^[\w:-]{20,4096}$/.test(token)) throw new HttpError(400, 'invalid', { field: 'token' });
      db.prepare('INSERT INTO push_apps (user_id, token, created_at) VALUES (?, ?, ?) ON CONFLICT (token) DO UPDATE SET user_id = excluded.user_id').run(userId, token, Date.now());
      return;
    }
    let host = '';
    try {
      const url = new URL(endpoint);
      if (url.protocol === 'https:') host = url.hostname;
    } catch {
      // No address at all.
    }
    if (!isPushService(host) || endpoint.length > 2000) throw new HttpError(400, 'invalid', { field: 'endpoint' });
    const point = bytesOf(p256dh);
    if (point.length !== 65 || point[0] !== 4) throw new HttpError(400, 'invalid', { field: 'p256dh' });
    if (bytesOf(auth).length !== 16) throw new HttpError(400, 'invalid', { field: 'auth' });
    db.prepare(
      `INSERT INTO push_devices (user_id, endpoint, p256dh, auth, created_at) VALUES (?, ?, ?, ?, ?)
       ON CONFLICT (endpoint) DO UPDATE SET user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth`,
    ).run(userId, endpoint, p256dh, auth, Date.now());
  }

  /** [address]: a browser's at its push service, or the app's token. */
  function remove(userId, address) {
    db.prepare('DELETE FROM push_devices WHERE user_id = ? AND endpoint = ?').run(userId, address);
    db.prepare('DELETE FROM push_apps WHERE user_id = ? AND token = ?').run(userId, address);
  }

  return { key: () => keys().public_key, reachesApp: !!toApp, notify, register, remove };
}

export function addPushRoutes(r, push) {
  // [key]: what a browser subscribes under; [app]: whether the server reaches the Android app.
  r.add('GET', '/api/push', () => ({ key: push.key(), app: push.reachesApp }));
  r.add('POST', '/api/push/devices', (ctx) => {
    refuseImpersonated(ctx.user);
    push.register(ctx.user.id, ctx.body);
    return { status: 201, body: { ok: true } };
  });
  r.add('DELETE', '/api/push/devices', (ctx) => {
    push.remove(ctx.user.id, ctx.query.get('endpoint') ?? ctx.query.get('token'));
    return { ok: true };
  });
  // For a member to see that their device receives them.
  r.add('POST', '/api/push/test', async (ctx) => ({
    sent: await push.notify([ctx.user.id], { title: '99e Admin', body: 'Les notifications arrivent bien sur cet appareil.', url: TASKS_PAGE }),
  }));
}
