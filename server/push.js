import crypto from 'node:crypto';
import { HttpError } from './http.js';
import { UNIT_STAFF } from './letter.js';

const b64 = (bytes) => Buffer.from(bytes).toString('base64url');
const bytesOf = (text) => (typeof text === 'string' && /^[\w-]+$/.test(text) ? Buffer.from(text, 'base64url') : Buffer.alloc(0));

// The push services of Chrome, Firefox, Edge and Safari. The server posts to the address a browser
// gives it: any other would let an account make it call a host of its own network.
const isPushService = (host) =>
  host === 'fcm.googleapis.com' || ['.push.services.mozilla.com', '.notify.windows.com', '.push.apple.com'].some((service) => host.endsWith(service));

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

/**
 * The notifications the server sends to the browsers that asked for them, each through its own
 * push service (Web Push, RFC 8030), which knows the server by a key pair made once and kept
 * (VAPID, RFC 8292). [fetchPush] reaches the push services.
 */
export function createPush(db, { fetchPush }) {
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

  /**
   * Shows [message] ({ title, body, url }: the page it opens) on every device of the accounts
   * [userIds]: on how many it was sent.
   */
  async function notify(userIds, message) {
    const devices = db.prepare('SELECT id, endpoint, p256dh, auth FROM push_devices WHERE user_id IN (SELECT value FROM json_each(?))').all(JSON.stringify(userIds));
    const sent = await Promise.all(
      devices.map((device) =>
        deliver(device, message).catch((err) => {
          console.error(`A notification was not sent: ${err.message}`);
          return false;
        }),
      ),
    );
    return sent.filter(Boolean).length;
  }

  /** The browser of [userId] that subscribed asks for the notifications; it is theirs alone from then on. */
  function register(userId, { endpoint, p256dh, auth }) {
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

  const remove = (userId, endpoint) => db.prepare('DELETE FROM push_devices WHERE user_id = ? AND endpoint = ?').run(userId, endpoint);

  return { key: () => keys().public_key, notify, register, remove };
}

export function addPushRoutes(r, push) {
  r.add('GET', '/api/push', () => ({ key: push.key() }));
  r.add('POST', '/api/push/devices', (ctx) => {
    push.register(ctx.user.id, ctx.body);
    return { status: 201, body: { ok: true } };
  });
  r.add('DELETE', '/api/push/devices', (ctx) => {
    push.remove(ctx.user.id, ctx.query.get('endpoint'));
    return { ok: true };
  });
  // For a member to see that their device receives them.
  r.add('POST', '/api/push/test', async (ctx) => ({
    sent: await push.notify([ctx.user.id], { title: '99e Admin', body: 'Les notifications arrivent bien sur cet appareil.', url: '/rooms/tasks' }),
  }));
}
