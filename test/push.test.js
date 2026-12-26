import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import crypto from 'node:crypto';
import { startUnit } from './unit.js';
import { fakeFirebase, fakePush } from './fake-push.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start(config = {}) {
  const push = fakePush();
  const unit = await startUnit(servers, { pushService: push.fetch, ...config });
  const { call, tokens } = unit;
  const ask = (firstName, subscription) => call('/api/push/devices', { method: 'POST', token: tokens[firstName], body: subscription });
  const giveUp = (firstName, { endpoint }) => call(`/api/push/devices?endpoint=${encodeURIComponent(endpoint)}`, { method: 'DELETE', token: tokens[firstName] });
  const tried = async (firstName) => (await call('/api/push/test', { method: 'POST', token: tokens[firstName] })).data.sent;
  return { ...unit, push, ask, giveUp, tried };
}

describe('The notifications on a member’s devices', () => {
  test('a browser asks for them by its subscription to its push service: a test reaches each device of the member, sealed for it alone, until it gives them up', async () => {
    const { push, ask, giveUp, tried } = await start();
    const phone = push.browser('phone');
    const laptop = push.browser('laptop', 'https://updates.push.services.mozilla.com/wpush/v2');
    assert.equal(await tried('Baloo'), 0);
    assert.equal((await ask('Baloo', phone.subscription)).status, 201);
    assert.equal((await ask('Baloo', phone.subscription)).status, 201);
    await ask('Baloo', laptop.subscription);

    assert.equal(await tried('Baloo'), 2);
    const [{ headers, body }] = push.posted;
    assert.deepEqual([headers['Content-Encoding'], headers.TTL], ['aes128gcm', '43200']);
    assert.doesNotMatch(body.toString('latin1'), /notifications/);
    const said = { title: '99e Admin', body: 'Les notifications arrivent bien sur cet appareil.', url: '/rooms/tasks' };
    assert.deepEqual(phone.received(), [said]);
    assert.deepEqual(laptop.received(), [said]);

    assert.equal((await giveUp('Kaa', phone.subscription)).status, 200);
    assert.equal(await tried('Baloo'), 2);
    assert.equal(phone.received().length, 1);
    await giveUp('Baloo', phone.subscription);
    assert.equal(await tried('Baloo'), 1);
    assert.deepEqual(phone.received(), []);
  });

  test('the push service knows the server by a key the browser subscribed with, the same each time, which signs for that service alone', async () => {
    const { call, tokens, push, ask, tried } = await start();
    const { key } = (await call('/api/push', { token: tokens.Baloo })).data;
    assert.equal((await call('/api/push', { token: tokens.Kaa })).data.key, key);
    const point = Buffer.from(key, 'base64url');
    assert.deepEqual([point.length, point[0]], [65, 4]);

    await ask('Baloo', push.browser('phone').subscription);
    await tried('Baloo');
    const [, token, sent] = /^vapid t=([\w.-]+), k=([\w-]+)$/.exec(push.posted[0].headers.Authorization);
    assert.equal(sent, key);
    const [head, claims, signature] = token.split('.');
    const read = (part) => JSON.parse(Buffer.from(part, 'base64url').toString());
    assert.deepEqual(read(head), { typ: 'JWT', alg: 'ES256' });
    assert.deepEqual([read(claims).aud, read(claims).sub], ['https://fcm.googleapis.com', 'mailto:admin@99eme.be']);
    assert.ok(read(claims).exp > Date.now() / 1000 && read(claims).exp <= Date.now() / 1000 + 24 * 3600);
    const jwk = { kty: 'EC', crv: 'P-256', x: point.subarray(1, 33).toString('base64url'), y: point.subarray(33).toString('base64url') };
    const signed = crypto.verify('sha256', Buffer.from(`${head}.${claims}`), { key: crypto.createPublicKey({ key: jwk, format: 'jwk' }), dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url'));
    assert.ok(signed);
  });

  test('a browser where another member signs in is theirs from then on', async () => {
    const { push, ask, tried } = await start();
    const shared = push.browser('shared');
    await ask('Baloo', shared.subscription);
    await ask('Kaa', shared.subscription);
    assert.deepEqual([await tried('Baloo'), await tried('Kaa')], [0, 1]);
  });

  test('a subscription its push service no longer knows is forgotten; a push service that fails keeps it', async () => {
    const { push, ask, tried } = await start();
    const phone = push.browser('phone');
    const laptop = push.browser('laptop');
    await ask('Baloo', phone.subscription);
    await ask('Baloo', laptop.subscription);
    push.down.add(laptop.subscription.endpoint);
    push.gone.add(phone.subscription.endpoint);
    assert.equal(await tried('Baloo'), 0);
    push.down.clear();
    push.gone.clear();
    assert.equal(await tried('Baloo'), 1);
    assert.equal(laptop.received().length, 1);
  });

  test('the server posts to the push services of the browsers only, never to an address of its own network, and to keys that are a browser’s', async () => {
    const { push, ask } = await start();
    const { subscription } = push.browser('phone');
    for (const endpoint of ['http://fcm.googleapis.com/fcm/send/x', 'https://99eme-admin-mail.internal/x', 'https://127.0.0.1/x', 'https://evil-fcm.googleapis.com.example.be/x', 'https://push.apple.com.example.be/x', 'nowhere', 7]) {
      assert.deepEqual((await ask('Baloo', { ...subscription, endpoint })).data, { error: 'invalid', field: 'endpoint' }, String(endpoint));
    }
    for (const endpoint of ['https://web.push.apple.com/x', 'https://wns2-par02p.notify.windows.com/w/?token=x', 'https://updates.push.services.mozilla.com/wpush/v2/x']) {
      assert.equal((await ask('Baloo', { ...subscription, endpoint })).status, 201, endpoint);
    }
    assert.equal((await ask('Baloo', { ...subscription, p256dh: subscription.auth })).data.field, 'p256dh');
    assert.equal((await ask('Baloo', { ...subscription, auth: 'short' })).data.field, 'auth');
    assert.equal((await ask('Baloo', { endpoint: subscription.endpoint })).data.field, 'p256dh');
  });
});

describe('The notifications in the Android app', () => {
  const TOKEN = 'fMEP0vJqS0:APA91bHun4MxP5egoKMwt2KZFBaFUH-1RYqx_ZaRbX5-oGxLD';
  const withFirebase = async () => {
    const firebase = fakeFirebase();
    return { ...(await start({ firebaseAccount: firebase.account, firebase: firebase.fetch })), firebase };
  };

  test('the app asks for them by its token at Firebase: a test reaches it there, signed by the project’s service account, until it gives them up', async () => {
    const { call, tokens, firebase, ask, tried } = await withFirebase();
    assert.equal((await call('/api/push', { token: tokens.Baloo })).data.app, true);
    assert.equal((await ask('Baloo', { token: TOKEN })).status, 201);
    await ask('Baloo', { token: TOKEN });
    assert.equal(await tried('Baloo'), 1);
    assert.equal(await tried('Baloo'), 1);
    assert.equal(firebase.granted, 1);
    assert.deepEqual(firebase.sent[0], {
      token: TOKEN,
      notification: { title: '99e Admin', body: 'Les notifications arrivent bien sur cet appareil.' },
      data: { url: '/rooms/tasks' },
      android: { ttl: '43200s' },
    });

    assert.equal((await call(`/api/push/devices?token=${encodeURIComponent(TOKEN)}`, { method: 'DELETE', token: tokens.Kaa })).status, 200);
    assert.equal(await tried('Baloo'), 1);
    await call(`/api/push/devices?token=${encodeURIComponent(TOKEN)}`, { method: 'DELETE', token: tokens.Baloo });
    assert.equal(await tried('Baloo'), 0);
  });

  test('an app Firebase no longer knows is forgotten, and an app where another member signs in is theirs', async () => {
    const { firebase, ask, tried } = await withFirebase();
    await ask('Baloo', { token: TOKEN });
    await ask('Kaa', { token: TOKEN });
    assert.deepEqual([await tried('Baloo'), await tried('Kaa')], [0, 1]);
    firebase.gone.add(TOKEN);
    assert.equal(await tried('Kaa'), 0);
    firebase.gone.clear();
    assert.equal(await tried('Kaa'), 0);
  });

  test('a member with the app and a browser is notified on both', async () => {
    const { push, firebase, ask, tried } = await withFirebase();
    const laptop = push.browser('laptop');
    await ask('Baloo', { token: TOKEN });
    await ask('Baloo', laptop.subscription);
    assert.equal(await tried('Baloo'), 2);
    assert.deepEqual([firebase.sent.length, laptop.received().length], [1, 1]);
  });

  test('a server without the Firebase project’s account says so, and takes no app', async () => {
    const { call, tokens, ask } = await start();
    assert.equal((await call('/api/push', { token: tokens.Baloo })).data.app, false);
    assert.deepEqual((await ask('Baloo', { token: TOKEN })).data, { error: 'push_app_off' });
  });

  test('a token is a few dozen characters of Firebase’s', async () => {
    const { ask } = await withFirebase();
    for (const token of ['short', 'with spaces in it, which no token has', 7, null]) assert.equal((await ask('Baloo', { token })).data.field, 'token', String(token));
  });
});
