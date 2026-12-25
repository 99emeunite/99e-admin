// Security regression tests: who may call which route, the headers every response carries,
// the limits on sign-in attempts and on what an anonymous client can make the server read.
import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import net from 'node:net';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { AccountThrottle } from '../server/auth.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start({ db = openDb(':memory:'), ...config } = {}) {
  const app = createApp({ db, config: { webDir: '/nonexistent', ...config } });
  const server = http.createServer(app);
  servers.push(server);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const port = server.address().port;
  const base = `http://127.0.0.1:${port}`;
  const call = async (path, { method = 'GET', body, token, headers = {} } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: {
        ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
    });
    const text = await res.text();
    return { status: res.status, headers: res.headers, data: text.startsWith('{') ? JSON.parse(text) : text };
  };
  return { app, port, call };
}

// A concrete path for a route pattern: ids are numbers, codes and uids are long enough to be valid.
const pathOf = (pattern) => pattern.replace(/:id\b/g, '1').replace(/:\w+/g, 'abcdefgh1234');
const bodyOf = (method) => (method === 'GET' || method === 'DELETE' ? undefined : {});
const label = (r) => `${r.method} ${r.pattern}`;

describe('access to routes', () => {
  test('only the sign-in routes are open without a session', async () => {
    const { app } = await start();
    assert.deepEqual(
      app.routes.filter((r) => r.auth === 'none').map(label).sort(),
      [
        'GET /api/auth/status',
        'POST /api/auth/google',
        'POST /api/auth/google/code',
        'POST /api/auth/login',
        'POST /api/auth/password-reset',
        'POST /api/auth/password-reset/confirm',
        'POST /api/auth/register',
      ],
    );
  });

  test('every other route answers 401 without a session or with an unknown token', async () => {
    const { app, call } = await start();
    const closed = app.routes.filter((r) => r.auth !== 'none');
    assert.ok(closed.length > 10, `only ${closed.length} routes listed`);
    for (const r of closed) {
      const req = { method: r.method, body: bodyOf(r.method) };
      assert.equal((await call(pathOf(r.pattern), req)).status, 401, label(r));
      const forged = await call(pathOf(r.pattern), { ...req, token: 'A'.repeat(43) });
      assert.equal(forged.status, 401, `${label(r)} with an unknown token`);
    }
  });

  test('admin routes answer 403 to a member', async () => {
    const { app, call } = await start();
    const admin = (await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'admin@example.be', name: 'Admin', password: 'correct horse' },
    })).data.token;
    const invite = (await call('/api/admin/invites', { method: 'POST', token: admin, body: {} })).data.code;
    const member = (await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'chef@example.be', name: 'Chef', password: 'correct horse', inviteCode: invite },
    })).data.token;
    assert.ok(member, 'the member account was created');

    // By path, not by the route's own flag: a route under /api/admin that lost the flag must fail here.
    const adminOnly = app.routes.filter((r) => r.pattern.startsWith('/api/admin'));
    assert.ok(adminOnly.length > 5, `only ${adminOnly.length} admin routes listed`);
    for (const r of adminOnly) {
      const res = await call(pathOf(r.pattern), { method: r.method, body: bodyOf(r.method), token: member });
      assert.equal(res.status, 403, label(r));
    }
  });
});

describe('response headers', () => {
  const paths = ['/', '/api/auth/status', '/api/me', '/api/nowhere'];

  test('pages, API answers and errors all forbid framing and content sniffing', async () => {
    const { call } = await start();
    for (const p of paths) {
      const h = (await call(p)).headers;
      assert.match(h.get('content-security-policy') ?? '', /frame-ancestors 'none'/, p);
      assert.equal(h.get('x-content-type-options'), 'nosniff', p);
    }
  });

  test('behind an HTTPS proxy, every response tells the browser to stay on HTTPS', async () => {
    const { call } = await start({ trustProxy: true });
    for (const p of paths) {
      assert.equal((await call(p)).headers.get('strict-transport-security'), 'max-age=31536000', p);
    }
  });

  test('served directly, possibly over plain HTTP, no response asks for HTTPS', async () => {
    const { call } = await start();
    for (const p of paths) assert.equal((await call(p)).headers.get('strict-transport-security'), null, p);
  });
});

describe('sign-in limits', () => {
  // Google sign-in allows 200 attempts per address per 15 minutes; it is not configured here, so an
  // attempt within the limit answers 404.
  const google = (call, headers) => call('/api/auth/google', { method: 'POST', body: { idToken: 'x' }, headers });

  test('with a client address header, each client has its own allowance', async () => {
    const { call } = await start({ trustProxy: true, clientIpHeader: 'Fly-Client-IP' });
    const statuses = [];
    for (let i = 0; i < 201; i++) {
      // Fly ends X-Forwarded-For with the app's own address, the same for every client.
      const res = await google(call, { 'Fly-Client-IP': `198.51.100.${i}`, 'X-Forwarded-For': `198.51.100.${i}, 66.241.125.10` });
      statuses.push(res.status);
    }
    assert.deepEqual([...new Set(statuses)], [404]);
  });

  test('with a client address header, a forged X-Forwarded-For does not reset the allowance', async () => {
    const { call } = await start({ trustProxy: true, clientIpHeader: 'Fly-Client-IP' });
    const statuses = [];
    for (let i = 0; i < 201; i++) {
      statuses.push((await google(call, { 'Fly-Client-IP': '203.0.113.7', 'X-Forwarded-For': `10.0.0.${i}` })).status);
    }
    assert.deepEqual(statuses, [...Array(200).fill(404), 429]);
  });

  test('without that setting, a client cannot name its own address', async () => {
    const { call } = await start();
    const statuses = [];
    for (let i = 0; i < 201; i++) statuses.push((await google(call, { 'Fly-Client-IP': `198.51.100.${i}` })).status);
    assert.deepEqual(statuses, [...Array(200).fill(404), 429]);
  });

  test('one address cannot try a password on more than 30 accounts in a row', async () => {
    const { call } = await start();
    const statuses = [];
    for (let i = 0; i < 31; i++) {
      const res = await call('/api/auth/login', { method: 'POST', body: { email: `member${i}@example.be`, password: 'Winter2026!' } });
      statuses.push(res.status);
    }
    assert.deepEqual(statuses, [...Array(30).fill(401), 429]);
  });

  // Someone who knows a member's e-mail, from as many addresses as they like.
  const fromMany = async () => {
    const { call } = await start({ trustProxy: true, clientIpHeader: 'Fly-Client-IP' });
    let n = 0;
    const login = (password) =>
      call('/api/auth/login', {
        method: 'POST',
        body: { email: 'chef@example.be', password },
        headers: { 'Fly-Client-IP': `198.51.100.${n++}` },
      });
    const token = (await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'chef@example.be', name: 'Chef', password: 'correct horse' },
      headers: { 'Fly-Client-IP': '203.0.113.1' },
    })).data.token;
    return { call, login, token };
  };

  test('after 10 wrong passwords on one account, from 10 addresses, even the right one waits', async () => {
    const { login } = await fromMany();
    const statuses = [];
    for (let i = 0; i < 10; i++) statuses.push((await login(`guess-${i}`)).status);
    const right = await login('correct horse');
    assert.deepEqual([...statuses, right.status], [...Array(10).fill(401), 429]);
    assert.equal(right.data.error, 'rate_limited');
  });

  test('the right password starts the count of wrong ones again', async () => {
    const { login } = await fromMany();
    const statuses = [];
    for (let i = 0; i < 9; i++) statuses.push((await login(`guess-${i}`)).status);
    statuses.push((await login('correct horse')).status);
    for (let i = 0; i < 9; i++) statuses.push((await login(`again-${i}`)).status);
    statuses.push((await login('correct horse')).status);
    assert.deepEqual(statuses, [...Array(9).fill(401), 200, ...Array(9).fill(401), 200]);
  });

  test('a wrong current password in a password change counts as a wrong password', async () => {
    const { call, login, token } = await fromMany();
    for (let i = 0; i < 10; i++) {
      const res = await call('/api/me/password', { method: 'POST', token, body: { current: `guess-${i}`, next: 'another horse' } });
      assert.equal(res.status, 400);
    }
    assert.equal((await login('correct horse')).status, 429);
  });

  test('an account made after 10 tries on its address signs in at once', async () => {
    const { call } = await start({ trustProxy: true, clientIpHeader: 'Fly-Client-IP' });
    const from = (i) => ({ 'Fly-Client-IP': `198.51.100.${i}` });
    for (let i = 0; i < 10; i++) {
      const res = await call('/api/auth/login', { method: 'POST', body: { email: 'new@example.be', password: `guess-${i}` }, headers: from(i) });
      assert.equal(res.status, 401);
    }
    const made = await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'new@example.be', name: 'New', password: 'correct horse' },
      headers: from(10),
    });
    assert.equal(made.status, 201);
    const login = await call('/api/auth/login', { method: 'POST', body: { email: 'new@example.be', password: 'correct horse' }, headers: from(11) });
    assert.equal(login.status, 200);
  });

  test('an e-mail of 200 characters that lengthens when lower-cased still signs in', async () => {
    const { call } = await start();
    // « İ » lower-cases to two characters, « i » and a combining dot.
    const email = `İ${'a'.repeat(188)}@example.be`;
    assert.equal(email.length, 200);
    const made = await call('/api/auth/register', { method: 'POST', body: { email, name: 'Chef', password: 'correct horse' } });
    assert.equal(made.status, 201);
    assert.equal((await call('/api/auth/login', { method: 'POST', body: { email, password: 'correct horse' } })).status, 200);
  });

  test('an account waits one more minute every 10 wrong passwords, 15 at most, and is forgotten after 12 hours', () => {
    const t = new AccountThrottle();
    const MIN = 60_000;
    let now = 0;
    const tries = (n) => {
      for (let i = 0; i < n; i++) assert.ok(t.hit('chef', now), `try ${i + 1} of ${n} at ${now / MIN} min`);
    };
    for (let k = 1; k <= 20; k++) {
      tries(10);
      const wait = Math.min(k, 15) * MIN;
      assert.equal(t.hit('chef', now + wait - 1), false, `waits ${wait / MIN} min after ${10 * k} wrong`);
      assert.ok(t.hit('other', now), 'each account has its own count');
      t.reset('other');
      now += wait;
    }
    tries(9);
    now += 12 * 60 * MIN;
    tries(10);
  });
});

describe('sessions', () => {
  const DAY = 86_400_000;
  const signUp = async (call) =>
    (await call('/api/auth/register', { method: 'POST', body: { email: 'chef@example.be', name: 'Chef', password: 'secret-123' } })).data.token;

  test('a session lasts 89 to 90 days after its last use, so a summer without the app keeps it', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const { call } = await start();
    const token = await signUp(call);
    t.mock.timers.tick(DAY);
    assert.equal((await call('/api/me', { token })).status, 200);
    t.mock.timers.tick(89 * DAY);
    assert.equal((await call('/api/me', { token })).status, 200);
    t.mock.timers.tick(90 * DAY + 60_000);
    assert.equal((await call('/api/me', { token })).status, 401);
  });

  test('a session given a year before the server started ends 90 days after it started', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const db = openDb(':memory:');
    const before = await start({ db, sessionDays: 365 });
    const used = await signUp(before.call);
    const login = await before.call('/api/auth/login', { method: 'POST', body: { email: 'chef@example.be', password: 'secret-123' } });
    const left = login.data.token;
    const { call } = await start({ db });
    t.mock.timers.tick(89 * DAY);
    assert.equal((await call('/api/me', { token: used })).status, 200);
    t.mock.timers.tick(DAY + 60_000);
    assert.equal((await call('/api/me', { token: left })).status, 401);
    assert.equal((await call('/api/me', { token: used })).status, 200);
  });
});

describe('passwords', () => {
  test('a common password is refused at sign-up and when changed, whatever its capitals', async () => {
    const { call } = await start();
    const signUp = await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'chef@example.be', name: 'Chef', password: 'Azertyui' },
    });
    assert.equal(signUp.status, 400);
    assert.deepEqual([signUp.data.error, signUp.data.field], ['common_password', 'password']);
    const token = (await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'chef@example.be', name: 'Chef', password: 'correct horse' },
    })).data.token;
    const change = await call('/api/me/password', { method: 'POST', token, body: { current: 'correct horse', next: 'wachtwoord' } });
    assert.equal(change.status, 400);
    assert.deepEqual([change.data.error, change.data.field], ['common_password', 'next']);
    // Hashed as « azertyui », to which a sign-in typed plainly would match.
    const wide = await call('/api/me/password', { method: 'POST', token, body: { current: 'correct horse', next: 'ａｚｅｒｔｙｕｉ' } });
    assert.equal(wide.data.error, 'common_password');
  });
});

describe('request handling', () => {
  // Sends the head of a request announcing [announced] body bytes, then only [sent] of them.
  const partialPost = (port, path, { announced, sent }) =>
    new Promise((resolve, reject) => {
      const socket = net.connect(port, '127.0.0.1', () => {
        socket.write(
          `POST ${path} HTTP/1.1\r\nHost: localhost\r\nContent-Type: application/json\r\nContent-Length: ${announced}\r\n\r\n` +
            ' '.repeat(sent),
        );
      });
      const timer = setTimeout(() => {
        socket.destroy();
        resolve('no answer');
      }, 1500);
      socket.once('data', (d) => {
        clearTimeout(timer);
        socket.destroy();
        resolve(d.toString('latin1').split('\r\n')[0]);
      });
      socket.once('error', reject);
    });

  test('without a session, a protected route answers 401 before the body has arrived', async () => {
    const { port } = await start();
    assert.equal(await partialPost(port, '/api/me/password', { announced: 4_000_000, sent: 10 }), 'HTTP/1.1 401 Unauthorized');
  });

  test('a sign-in route refuses a body far larger than any credentials', async () => {
    const { call } = await start();
    const res = await call('/api/auth/login', {
      method: 'POST',
      body: { email: 'chef@example.be', password: 'x', pad: 'x'.repeat(100_000) },
    });
    assert.equal(res.status, 413);
  });

  test('a malformed escape in the path is a bad request, not a server error', async () => {
    const { call } = await start();
    const res = await call('/api/admin/invites/%E0%A4%A', { method: 'DELETE' });
    assert.equal(res.status, 400);
    assert.equal(res.data.error, 'invalid');
  });
});
