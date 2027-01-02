import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import crypto from 'node:crypto';
import { openDb } from '../server/db.js';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createApp } from '../server/app.js';
import { line, csv, baloo, kaa } from './desk-file.js';

// ---------- Google token signer (same scheme as test/google.test.js) ----------
const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');
const pair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = { ...pair.publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256' };

function idToken({ sub, email, name, hd } = {}) {
  const payload = {
    iss: 'https://accounts.google.com',
    aud: 'client-1',
    sub,
    email,
    email_verified: true,
    exp: Math.floor(Date.now() / 1000) + 3600,
    ...(name !== undefined ? { name } : {}),
    ...(hd !== undefined ? { hd } : {}),
  };
  const head = `${b64({ alg: 'RS256', kid: 'k1', typ: 'JWT' })}.${b64(payload)}`;
  return `${head}.${crypto.sign('RSA-SHA256', Buffer.from(head), pair.privateKey).toString('base64url')}`;
}

const GOOGLE = { googleClientId: 'client-1', googleKeys: async () => ({ keys: [jwk], maxAgeMs: 3_600_000 }) };

// ---------- harness (as in test/api.test.js) ----------
const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start(config = GOOGLE) {
  const server = http.createServer(createApp({ db: openDb(':memory:'), config: { webDir: '/nonexistent', ...config } }));
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  servers.push(server);
  return `http://127.0.0.1:${server.address().port}`;
}

function client(base, token = null) {
  const call = async (path, { method = 'GET', body, headers = {} } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: {
        ...(body ? { 'Content-Type': 'application/json' } : {}),
        ...(call.token ? { Authorization: `Bearer ${call.token}` } : {}),
        ...headers,
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    const data = text && res.headers.get('content-type')?.includes('json') ? JSON.parse(text) : text;
    if (data && data.token) call.token = data.token;
    return { status: res.status, data, headers: res.headers };
  };
  call.token = token;
  return call;
}

const google = (call, token, extra = {}) => call('/api/auth/google', { method: 'POST', body: { idToken: token, ...extra } });
const register = (call, body) =>
  call('/api/auth/register', { method: 'POST', body: { name: 'User', password: 'secret-123', ...body } });
const invite = async (adminCall) => (await adminCall('/api/admin/invites', { method: 'POST' })).data.code;

describe('status and configuration', () => {
  test('status announces googleClientId', async () => {
    const call = client(await start());
    assert.equal((await call('/api/auth/status')).data.googleClientId, 'client-1');
  });

  test('a server without the config announces null and refuses Google sign-in', async () => {
    const call = client(await start({}));
    assert.equal((await call('/api/auth/status')).data.googleClientId, null);
    const r = await google(call, idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' }));
    assert.equal(r.status, 404);
    assert.equal(r.data.error, 'not_found');
  });

  test('invalid token', async () => {
    const call = client(await start());
    const r = await google(call, 'not.a.token');
    assert.equal(r.status, 401);
    assert.equal(r.data.error, 'invalid_google_token');
  });

  test('rate limited per client IP', async () => {
    const call = client(await start());
    for (let i = 0; i < 200; i++) assert.equal((await google(call, 'x')).status, 401);
    const r = await google(call, idToken({ sub: 'g-1', email: 'marie@gmail.com' }));
    assert.equal(r.status, 429);
    assert.equal(r.data.error, 'rate_limited');
  });
});

describe('web sign-in with a code', () => {
  // Google's token endpoint: a code it issued gives that account's ID token, any other a 400.
  function tokenEndpoint(codes, seen = []) {
    return async (url, init) => {
      const form = new URLSearchParams(init.body);
      seen.push({ url, form });
      const token = codes[form.get('code')];
      return token
        ? new Response(JSON.stringify({ id_token: token, access_token: 'a' }), { status: 200 })
        : new Response(JSON.stringify({ error: 'invalid_grant' }), { status: 400 });
    };
  }
  const exchange = (call, code) => call('/api/auth/google/code', { method: 'POST', body: { code } });

  test('a code from the popup gives the ID token, which then signs in like Android', async () => {
    const seen = [];
    const token = idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' });
    const call = client(
      await start({ ...GOOGLE, googleClientSecret: 'shh', googleToken: tokenEndpoint({ 'code-1': token }, seen) }),
    );
    assert.equal((await call('/api/auth/status')).data.googleCode, true);
    const r = await exchange(call, 'code-1');
    assert.equal(r.status, 200);
    assert.equal(r.data.idToken, token);
    assert.equal(seen[0].url, 'https://oauth2.googleapis.com/token');
    assert.equal(seen[0].form.get('client_id'), 'client-1');
    assert.equal(seen[0].form.get('client_secret'), 'shh');
    assert.equal(seen[0].form.get('redirect_uri'), 'postmessage');
    assert.equal(seen[0].form.get('grant_type'), 'authorization_code');
    // The first account needs no invite.
    assert.equal((await google(call, r.data.idToken)).status, 201);
  });

  test('a code Google refuses is an invalid Google token', async () => {
    const call = client(await start({ ...GOOGLE, googleClientSecret: 'shh', googleToken: tokenEndpoint({}) }));
    const r = await exchange(call, 'used-code');
    assert.equal(r.status, 401);
    assert.equal(r.data.error, 'invalid_google_token');
  });

  test('an ID token for another client is refused', async () => {
    const other = idToken({ sub: 'g-1', email: 'marie@gmail.com' }).split('.');
    const payload = JSON.parse(Buffer.from(other[1], 'base64url').toString());
    const head = `${other[0]}.${b64({ ...payload, aud: 'client-2' })}`;
    const forged = `${head}.${crypto.sign('RSA-SHA256', Buffer.from(head), pair.privateKey).toString('base64url')}`;
    const call = client(await start({ ...GOOGLE, googleClientSecret: 'shh', googleToken: tokenEndpoint({ c: forged }) }));
    assert.equal((await exchange(call, 'c')).status, 401);
  });

  test('Google unreachable', async () => {
    const call = client(
      await start({
        ...GOOGLE,
        googleClientSecret: 'shh',
        googleToken: async () => {
          throw new Error('offline');
        },
      }),
    );
    const r = await exchange(call, 'c');
    assert.equal(r.status, 503);
    assert.equal(r.data.error, 'google_unavailable');
  });

  test('without the client secret, the server announces no code sign-in and refuses codes', async () => {
    const call = client(await start());
    assert.equal((await call('/api/auth/status')).data.googleCode, false);
    assert.equal((await exchange(call, 'c')).status, 404);
  });

  test('a hundred sign-ins with Google from one address (a scout hall\'s connection) all pass', async () => {
    const codes = Object.fromEntries(
      Array.from({ length: 100 }, (_, i) => [`code-${i}`, idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' })]),
    );
    const call = client(await start({ ...GOOGLE, googleClientSecret: 'shh', googleToken: tokenEndpoint(codes) }));
    for (let i = 0; i < 100; i++) {
      const r = await exchange(call, `code-${i}`);
      assert.equal(r.status, 200, `code of sign-in ${i + 1}`);
      assert.ok((await google(call, r.data.idToken)).status < 300, `sign-in ${i + 1}`);
    }
  });

  test('codes count in the same per-address limit as ID tokens', async () => {
    const call = client(await start({ ...GOOGLE, googleClientSecret: 'shh', googleToken: tokenEndpoint({}) }));
    for (let i = 0; i < 200; i++) assert.equal((await google(call, 'x')).status, 401);
    const r = await exchange(call, 'c');
    assert.equal(r.status, 429);
    assert.equal(r.data.error, 'rate_limited');
  });
});

describe('sign-up through Google', () => {
  let base;
  let admin;
  before(async () => {
    base = await start();
    admin = client(base);
  });

  test('first Google sign-in creates the admin', async () => {
    const r = await google(admin, idToken({ sub: 'g-admin', email: 'Marie@Gmail.com', name: 'Marie' }));
    assert.equal(r.status, 201);
    assert.equal(r.data.user.isAdmin, true);
    assert.equal(r.data.user.hasPassword, false);
    assert.equal(r.data.user.googleEmail, 'marie@gmail.com');
    assert.equal(r.data.user.name, 'Marie');
    assert.equal(r.data.user.email, 'marie@gmail.com');
    assert.ok(r.data.token);
  });

  test('unknown Google without invite', async () => {
    const r = await google(client(base), idToken({ sub: 'g-x', email: 'x@gmail.com', name: 'X' }));
    assert.equal(r.status, 400);
    assert.equal(r.data.error, 'invite_required');
  });

  test('invite creates the account and is consumed', async () => {
    const code = await invite(admin);
    const r = await google(client(base), idToken({ sub: 'g-kid', email: 'kid@gmail.com', name: 'Kid' }), { inviteCode: code });
    assert.equal(r.status, 201);
    assert.equal(r.data.user.isAdmin, false);
    assert.equal(r.data.user.googleEmail, 'kid@gmail.com');
    const again = await google(client(base), idToken({ sub: 'g-other', email: 'other@gmail.com' }), { inviteCode: code });
    assert.equal(again.status, 400);
    assert.equal(again.data.error, 'invalid_invite');
  });

  test('an invite made for an animateur links the account Google opens to them', async () => {
    const file = Buffer.from(csv(line(baloo, 'meute', 'Animateur'))).toString('base64');
    const year = (await admin('/api/admin/years', { method: 'POST', body: { startYear: 2026 } })).data;
    await admin('/api/members/desk-import', { method: 'POST', body: { file, yearId: year.id, apply: true } });
    const [person] = (await admin('/api/admin/people')).data.people;
    const { code } = (await admin('/api/admin/invites', { method: 'POST', body: { personId: person.id } })).data;
    const r = await google(client(base), idToken({ sub: 'g-baloo', email: 'baloo.ours@gmail.com', name: 'Baloo' }), { inviteCode: code });
    assert.equal(r.status, 201);
    assert.deepEqual((await admin('/api/admin/people')).data.people[0].user, { id: r.data.user.id, name: 'Baloo', signsIn: true });
  });

  test('the account an administrator opened for an animateur is theirs once Google signs in with their invite, not before', async () => {
    const file = Buffer.from(csv(line(baloo, 'meute', 'Animateur'), line(kaa, 'meute', 'Animateur'))).toString('base64');
    const year = (await admin('/api/admin/years')).data.years.find((y) => y.current);
    await admin('/api/members/desk-import', { method: 'POST', body: { file, yearId: year.id, apply: true } });
    const listed = async () => (await admin('/api/admin/people')).data.people.find((p) => p.firstName === 'Kaa');
    const person = await listed();
    // A client keeps the last token it was answered: the administrator's own stays theirs.
    const opened = (await client(base, admin.token)(`/api/admin/people/${person.id}/impersonate`, { method: 'POST' })).data.user;
    const claims = idToken({ sub: 'g-kaa', email: 'kaa@example.be', name: 'Kaa' });

    const before = await google(client(base), claims);
    assert.deepEqual([before.status, before.data.error], [400, 'invite_required']);
    const other = await google(client(base), claims, { inviteCode: await invite(admin) });
    assert.deepEqual([other.status, other.data.error], [409, 'email_taken']);

    const { code } = (await admin('/api/admin/invites', { method: 'POST', body: { personId: person.id } })).data;
    const r = await google(client(base), claims, { inviteCode: code });
    assert.deepEqual([r.status, r.data.user.id, r.data.user.googleEmail], [201, opened.id, 'kaa@example.be']);
    assert.deepEqual((await listed()).user, { id: opened.id, name: 'Kaa', signsIn: true });
    assert.equal((await google(client(base), claims)).status, 200);
  });

  test('name fallback', async () => {
    const noName = await google(client(base), idToken({ sub: 'g-jean', email: 'jean.dupont@gmail.com' }), {
      inviteCode: await invite(admin),
    });
    assert.equal(noName.status, 201);
    assert.equal(noName.data.user.name, 'jean.dupont');
    const long = await google(client(base), idToken({ sub: 'g-long', email: 'long@gmail.com', name: 'A'.repeat(80) }), {
      inviteCode: await invite(admin),
    });
    assert.equal(long.status, 201);
    assert.equal(long.data.user.name, 'A'.repeat(60));
  });

  test("deleted user's Google needs an invite again", async () => {
    const token = idToken({ sub: 'g-gone', email: 'gone@gmail.com', name: 'Gone' });
    const created = await google(client(base), token, { inviteCode: await invite(admin) });
    assert.equal(created.status, 201);
    assert.equal((await admin(`/api/admin/users/${created.data.user.id}`, { method: 'DELETE' })).status, 200);
    const r = await google(client(base), token);
    assert.equal(r.status, 400);
    assert.equal(r.data.error, 'invite_required');
  });
});

describe('setup code', () => {
  test('setup code enforced', async () => {
    const base = await start({ ...GOOGLE, setupCode: 'S3T' });
    const token = idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' });
    const none = await google(client(base), token);
    assert.equal(none.status, 400);
    assert.equal(none.data.error, 'invalid_setup_code');
    const ok = await google(client(base), token, { setupCode: 'S3T' });
    assert.equal(ok.status, 201);
    assert.equal(ok.data.user.isAdmin, true);
  });
});

describe('an existing account is never taken by a Google sign-in with its address', () => {
  const login = (base, email) => client(base)('/api/auth/login', { method: 'POST', body: { email, password: 'secret-123' } });

  // A Google account under the address of a account of the app may not be its owner's: an address
  // mistyped at sign-up, or an account made under someone else's address.
  for (const [label, email, claims] of [
    ['a Gmail address, whatever its capitals', 'marie@gmail.com', { email: 'Marie@Gmail.com' }],
    ['a Googlemail address', 'marie@googlemail.com', { email: 'marie@googlemail.com' }],
    ['a Workspace address', 'prof@school.example', { email: 'prof@school.example', hd: 'school.example' }],
    ['an address at another provider', 'claire@skynet.be', { email: 'claire@skynet.be' }],
  ]) {
    test(`${label}: refused, the account keeps its password, its sessions and no Google link`, async () => {
      const base = await start();
      const owner = client(base);
      assert.equal((await register(owner, { email, name: 'Owner' })).status, 201);

      const r = await google(client(base), idToken({ sub: 'g-other', ...claims }));
      assert.equal(r.status, 409);
      assert.equal(r.data.error, 'google_link_required');
      assert.equal('token' in r.data, false);

      const me = await owner('/api/me');
      assert.equal(me.status, 200);
      assert.equal(me.data.user.hasPassword, true);
      assert.equal(me.data.user.googleEmail, null);
      assert.equal((await login(base, email)).status, 200);
    });
  }

  test('its owner links it from the account page after signing in with the password, then signs in with Google', async () => {
    const base = await start();
    const claire = client(base);
    const id = (await register(claire, { email: 'claire@gmail.com', name: 'Claire' })).data.user.id;
    const token = idToken({ sub: 'g-claire', email: 'claire@gmail.com' });
    const link = await claire('/api/me/google', { method: 'POST', body: { idToken: token } });
    assert.equal(link.status, 200);
    const r = await google(client(base), token);
    assert.equal(r.status, 200);
    assert.equal(r.data.user.id, id);
    assert.equal(r.data.user.hasPassword, true);
    assert.equal((await claire('/api/me')).status, 200);
  });

  test('a linked account is found by its Google identity after the Google e-mail changed', async () => {
    const base = await start();
    const marie = client(base);
    const id = (await register(marie, { email: 'marie@gmail.com', name: 'Marie' })).data.user.id;
    await marie('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-9', email: 'marie@gmail.com' }) } });
    const r = await google(client(base), idToken({ sub: 'g-9', email: 'new@gmail.com' }));
    assert.equal(r.status, 200);
    assert.equal(r.data.user.id, id);
    assert.equal(r.data.user.googleEmail, 'new@gmail.com');

    const other = await google(client(base), idToken({ sub: 'g-2', email: 'marie@gmail.com' }));
    assert.equal(other.status, 409);
    assert.equal(other.data.error, 'email_taken');
  });

  test('with an invite, any Google address can still create an account', async () => {
    const base = await start();
    const admin = client(base);
    await register(admin, { email: 'admin@example.be' });
    const r = await google(client(base), idToken({ sub: 'g-new', email: 'new@skynet.be' }), { inviteCode: await invite(admin) });
    assert.equal(r.status, 201);
    assert.equal(r.data.user.email, 'new@skynet.be');
  });
});

describe('linking from the account page', () => {
  let base;
  let admin;
  let adminId;
  before(async () => {
    base = await start();
    admin = client(base);
    adminId = (await register(admin, { email: 'admin@example.be', name: 'Admin' })).data.user.id;
  });

  test('link from the account page with another address', async () => {
    const token = idToken({ sub: 'g-5', email: 'other@gmail.com' });
    const r = await admin('/api/me/google', { method: 'POST', body: { idToken: token } });
    assert.equal(r.status, 200);
    assert.equal(r.data.user.googleEmail, 'other@gmail.com');
    assert.equal(r.data.user.id, adminId);
    const me = await admin('/api/me');
    assert.equal(me.data.user.googleEmail, 'other@gmail.com');
    const s = await google(client(base), token);
    assert.equal(s.status, 200);
    assert.equal(s.data.user.id, adminId);
  });

  test("link replaces the account's previous link", async () => {
    assert.equal((await admin('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-3', email: 'three@gmail.com' }) } })).status, 200);
    const r = await admin('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-4', email: 'four@gmail.com' }) } });
    assert.equal(r.status, 200);
    assert.equal(r.data.user.googleEmail, 'four@gmail.com');
    const four = await google(client(base), idToken({ sub: 'g-4', email: 'four@gmail.com' }));
    assert.equal(four.status, 200);
    assert.equal(four.data.user.id, adminId);
    const three = await google(client(base), idToken({ sub: 'g-3', email: 'three@gmail.com' }));
    assert.equal(three.status, 400);
    assert.equal(three.data.error, 'invite_required');
  });

  test('relinking the same Google identity is accepted', async () => {
    const r = await admin('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-4', email: 'four.new@gmail.com' }) } });
    assert.equal(r.status, 200);
    assert.equal(r.data.user.googleEmail, 'four.new@gmail.com');
  });

  test('google_taken', async () => {
    const b = client(base);
    assert.equal((await register(b, { email: 'b@example.be', inviteCode: await invite(admin) })).status, 201);
    const r = await b('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-4', email: 'four@gmail.com' }) } });
    assert.equal(r.status, 409);
    assert.equal(r.data.error, 'google_taken');
    const four = await google(client(base), idToken({ sub: 'g-4', email: 'four@gmail.com' }));
    assert.equal(four.data.user.id, adminId);
  });

  test("google_taken when the Google e-mail belongs to another account of the app", async () => {
    const kid = client(base);
    assert.equal((await register(kid, { email: 'kid@example.be', name: 'Kid', inviteCode: await invite(admin) })).status, 201);
    // The admin's Google (its e-mail is the admin's address in the app) cannot be linked into the kid's account.
    const r = await kid('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-mum', email: 'Admin@Example.be' }) } });
    assert.equal(r.status, 409);
    assert.equal(r.data.error, 'google_taken');
    assert.equal((await kid('/api/me')).data.user.googleEmail, null);
    // Linking a Google whose e-mail is the account's own address is still fine.
    const own = await kid('/api/me/google', { method: 'POST', body: { idToken: idToken({ sub: 'g-kid-own', email: 'kid@example.be' }) } });
    assert.equal(own.status, 200);
    assert.equal(own.data.user.googleEmail, 'kid@example.be');
  });

  test('link requires a valid token', async () => {
    const r = await admin('/api/me/google', { method: 'POST', body: { idToken: 'garbage' } });
    assert.equal(r.status, 401);
    assert.equal(r.data.error, 'invalid_google_token');
  });

  test('unlink', async () => {
    const r = await admin('/api/me/google', { method: 'DELETE' });
    assert.equal(r.status, 200);
    assert.equal(r.data.user.googleEmail, null);
    const gone = await google(client(base), idToken({ sub: 'g-4', email: 'four@gmail.com' }));
    assert.equal(gone.data.error, 'invite_required');

    const g = client(base);
    assert.equal((await google(g, idToken({ sub: 'g-only', email: 'only@gmail.com' }), { inviteCode: await invite(admin) })).status, 201);
    const refused = await g('/api/me/google', { method: 'DELETE' });
    assert.equal(refused.status, 400);
    assert.equal(refused.data.error, 'last_login_method');
    assert.equal((await g('/api/me')).data.user.googleEmail, 'only@gmail.com');
  });
});

describe('Google-only accounts and passwords', () => {
  test('Google-only account: password login refused, first password set without current', async () => {
    const base = await start();
    const g = client(base);
    assert.equal((await google(g, idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' }))).status, 201);
    for (const password of ['', 'anything123']) {
      const r = await client(base)('/api/auth/login', { method: 'POST', body: { email: 'marie@gmail.com', password } });
      assert.equal(r.status, 401);
      assert.equal(r.data.error, 'bad_credentials');
    }
    const set = await g('/api/me/password', { method: 'POST', body: { next: 'longenough' } });
    assert.equal(set.status, 200);
    const login = await client(base)('/api/auth/login', { method: 'POST', body: { email: 'marie@gmail.com', password: 'longenough' } });
    assert.equal(login.status, 200);
    assert.equal(login.data.user.hasPassword, true);
    assert.equal(login.data.user.googleEmail, 'marie@gmail.com');
    // Once a password exists, changing it needs the current one again.
    const change = await g('/api/me/password', { method: 'POST', body: { next: 'otherpassword' } });
    assert.equal(change.status, 400);
    assert.equal(change.data.error, 'bad_password');
  });
});

test('a first password set after 10 wrong ones on its address is used at once', async () => {
  const base = await start({ ...GOOGLE, trustProxy: true, clientIpHeader: 'Fly-Client-IP' });
  const g = client(base);
  assert.equal((await google(g, idToken({ sub: 'g-1', email: 'marie@gmail.com', name: 'Marie' }))).status, 201);
  const login = (password, i) =>
    client(base)('/api/auth/login', {
      method: 'POST',
      body: { email: 'marie@gmail.com', password },
      headers: { 'Fly-Client-IP': `198.51.100.${i}` },
    });
  for (let i = 0; i < 10; i++) assert.equal((await login(`guess-${i}`, i)).status, 401);
  assert.equal((await g('/api/me/password', { method: 'POST', body: { next: 'longenough' } })).status, 200);
  assert.equal((await login('longenough', 10)).status, 200);
});

describe('security headers', () => {
  const webDir = fs.mkdtempSync(path.join(os.tmpdir(), 'admin-scouts-web-'));
  fs.writeFileSync(path.join(webDir, 'index.html'), '<!doctype html><title>t</title>');
  after(() => fs.rmSync(webDir, { recursive: true, force: true }));

  for (const [label, url] of [['API response', '/api/auth/status'], ['static file', '/']]) {
    test(`${label}: widened only when Google is configured`, async () => {
      const on = (await client(await start({ ...GOOGLE, webDir }))(url)).headers;
      const csp = on.get('content-security-policy');
      assert.match(csp, /script-src 'self' 'wasm-unsafe-eval' https:\/\/accounts\.google\.com\/gsi\/client/);
      assert.match(csp, /frame-src https:\/\/accounts\.google\.com\/gsi\//);
      assert.match(csp, /connect-src [^;]*https:\/\/accounts\.google\.com\/gsi\//);
      assert.match(csp, /style-src [^;]*https:\/\/accounts\.google\.com\/gsi\//);
      assert.equal(on.get('cross-origin-opener-policy'), 'same-origin-allow-popups');
      // Google Identity Services checks the origin from the Referer.
      assert.equal(on.get('referrer-policy'), 'strict-origin-when-cross-origin');

      const off = (await client(await start({ webDir }))(url)).headers;
      assert.equal(
        off.get('content-security-policy'),
        "default-src 'self'; img-src 'self' data: blob:; style-src 'self' 'unsafe-inline'; script-src 'self' 'wasm-unsafe-eval'; font-src 'self' data: https://fonts.gstatic.com; connect-src 'self' https://fonts.gstatic.com; worker-src 'self' blob:; base-uri 'self'; form-action 'self'; frame-ancestors 'none'",
      );
      assert.equal(off.get('cross-origin-opener-policy'), 'same-origin');
      assert.equal(off.get('referrer-policy'), 'same-origin');
    });
  }

  test('the Drive folder picker is let in only with a browser key', async () => {
    const without = (await client(await start({ ...GOOGLE, webDir }))('/')).headers.get('content-security-policy');
    assert.doesNotMatch(without, /apis\.google\.com|docs\.google\.com/);
    const csp = (await client(await start({ ...GOOGLE, googleApiKey: 'browser-key', webDir }))('/')).headers.get('content-security-policy');
    assert.match(csp, /script-src [^;]*https:\/\/apis\.google\.com/);
    assert.match(csp, /frame-src [^;]*https:\/\/docs\.google\.com/);
    const status = await client(await start({ ...GOOGLE, googleApiKey: 'browser-key', webDir }))('/api/auth/status');
    assert.equal(status.data.googleApiKey, 'browser-key');
  });
});
