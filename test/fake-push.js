// The push services as the server reaches them, and the browsers that subscribed to them, for the tests.
import crypto from 'node:crypto';

const b64 = (bytes) => Buffer.from(bytes).toString('base64url');
const hkdf = (secret, salt, info, length) => Buffer.from(crypto.hkdfSync('sha256', secret, salt, info, length));

/**
 * [fetch] is what createApp reaches the push services by ({ pushService: push.fetch }). [gone]
 * lists the addresses of the subscriptions a push service no longer knows, [down] those of a push
 * service that fails.
 */
export function fakePush() {
  const push = { posted: [], gone: new Set(), down: new Set() };
  push.fetch = async (endpoint, init) => {
    if (push.gone.has(endpoint)) return new Response('', { status: 410 });
    if (push.down.has(endpoint)) return new Response('unavailable', { status: 503 });
    push.posted.push({ endpoint, headers: init.headers, body: Buffer.from(init.body) });
    return new Response('', { status: 201 });
  };

  /** A browser subscribed to the push service of Chrome, or to the one at [origin]. */
  push.browser = (name, origin = 'https://fcm.googleapis.com/fcm/send') => {
    const ecdh = crypto.createECDH('prime256v1');
    const point = ecdh.generateKeys();
    const auth = crypto.randomBytes(16);
    const subscription = { endpoint: `${origin}/${name}`, p256dh: b64(point), auth: b64(auth) };
    // The message as the browser alone reads it (RFC 8291).
    const read = (body) => {
      const salt = body.subarray(0, 16);
      const server = body.subarray(21, 21 + body[20]);
      const secret = hkdf(ecdh.computeSecret(server), auth, Buffer.concat([Buffer.from('WebPush: info\0'), point, server]), 32);
      const opener = crypto.createDecipheriv('aes-128-gcm', hkdf(secret, salt, 'Content-Encoding: aes128gcm\0', 16), hkdf(secret, salt, 'Content-Encoding: nonce\0', 12));
      opener.setAuthTag(body.subarray(-16));
      const record = Buffer.concat([opener.update(body.subarray(21 + body[20], -16)), opener.final()]);
      return JSON.parse(record.subarray(0, -1).toString('utf8'));
    };
    return {
      subscription,
      /** The notifications received since the last time it was asked, each { title, body, url }. */
      received() {
        const mine = push.posted.filter((p) => p.endpoint === subscription.endpoint);
        push.posted = push.posted.filter((p) => p.endpoint !== subscription.endpoint);
        return mine.map((p) => read(p.body));
      },
    };
  };
  return push;
}

/**
 * Firebase as the server reaches it, for the Android app: [account] is the service account to
 * give createApp ({ firebaseAccount: firebase.account, firebase: firebase.fetch }), [sent] the
 * messages Firebase took, and [gone] the tokens of the apps it no longer knows.
 */
export function fakeFirebase() {
  const pair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
  const firebase = {
    account: { client_email: 'server@unit.iam.gserviceaccount.com', project_id: 'unit', private_key: pair.privateKey.export({ type: 'pkcs8', format: 'pem' }) },
    sent: [],
    gone: new Set(),
    granted: 0,
  };
  const json = (body, status = 200) => new Response(JSON.stringify(body), { status });
  firebase.fetch = async (url, init) => {
    if (url === 'https://oauth2.googleapis.com/token') {
      const form = new URLSearchParams(init.body);
      const [head, claims, signature] = form.get('assertion').split('.');
      const said = JSON.parse(Buffer.from(claims, 'base64url').toString());
      const signed = crypto.verify('RSA-SHA256', Buffer.from(`${head}.${claims}`), pair.publicKey, Buffer.from(signature, 'base64url'));
      const asked = said.iss === firebase.account.client_email && said.aud === url && said.scope === 'https://www.googleapis.com/auth/firebase.messaging';
      if (form.get('grant_type') !== 'urn:ietf:params:oauth:grant-type:jwt-bearer' || !signed || !asked) return json({ error: 'invalid_grant' }, 400);
      firebase.granted++;
      return json({ access_token: `access-${firebase.granted}`, expires_in: 3600 });
    }
    if (url !== 'https://fcm.googleapis.com/v1/projects/unit/messages:send') return json({}, 404);
    if (!/^Bearer access-\d+$/.test(init.headers.Authorization)) return json({ error: { status: 'UNAUTHENTICATED' } }, 401);
    const { message } = JSON.parse(init.body);
    if (firebase.gone.has(message.token)) return json({ error: { code: 404, status: 'NOT_FOUND', details: [{ errorCode: 'UNREGISTERED' }] } }, 404);
    firebase.sent.push(message);
    return json({ name: `projects/unit/messages/${firebase.sent.length}` });
  };
  return firebase;
}
