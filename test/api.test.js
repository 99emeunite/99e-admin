import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';

const DAY = 86_400_000;
const servers = [];
after(() => servers.forEach((s) => s.close()));

async function start(config = {}) {
  const db = openDb(':memory:');
  const server = http.createServer(createApp({ db, config: { webDir: '/nonexistent', ...config } }));
  servers.push(server);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = async (path, { method = 'GET', body, token } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: {
        ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, data: await res.json() };
  };
  const register = (body) => call('/api/auth/register', { method: 'POST', body: { password: 'correct horse', ...body } });
  const admin = (await register({ email: 'akela@example.be', name: 'Akela' })).data.token;
  const invite = async () => (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
  return { db, call, register, admin, invite };
}

describe('sign-up', () => {
  test('the first account is the administrator; the next ones need an invite, used once', async () => {
    const { call, register, admin, invite } = await start();
    assert.equal((await call('/api/me', { token: admin })).data.user.isAdmin, true);

    const without = await register({ email: 'baloo@example.be', name: 'Baloo' });
    assert.deepEqual([without.status, without.data.error], [400, 'invalid_invite']);

    const code = await invite();
    // As read aloud or copied from a message: lower case, spaces and dashes.
    const typed = `${code.slice(0, 5).toLowerCase()} - ${code.slice(5)}`;
    const made = await register({ email: 'Baloo@Example.be', name: 'Baloo', inviteCode: typed });
    assert.equal(made.status, 201);
    assert.deepEqual(made.data.user, {
      id: made.data.user.id,
      email: 'baloo@example.be',
      name: 'Baloo',
      isAdmin: false,
      hasPassword: true,
      googleEmail: null,
    });
    const again = await register({ email: 'bagheera@example.be', name: 'Bagheera', inviteCode: code });
    assert.deepEqual([again.status, again.data.error], [400, 'invalid_invite']);
  });

  test('an address already used is refused, whatever its capitals', async () => {
    const { register, invite } = await start();
    const res = await register({ email: 'AKELA@example.be', name: 'Akela 2', inviteCode: await invite() });
    assert.deepEqual([res.status, res.data.error], [409, 'email_taken']);
  });

  test('an invite is valid 14 days; extended, it is valid again', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const { call, register, admin, invite } = await start();
    const code = await invite();
    t.mock.timers.tick(14 * DAY + 60_000);
    assert.equal((await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: code })).data.error, 'invalid_invite');
    const extended = await call(`/api/admin/invites/${code}/extend`, { method: 'POST', token: admin });
    assert.equal(extended.data.expiresAt, Date.now() + 14 * DAY);
    assert.equal((await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: code })).status, 201);
  });

  test('a deleted invite no longer opens an account; a used one stays listed with its user', async () => {
    const { call, register, admin, invite } = await start();
    const deleted = await invite();
    const used = await invite();
    await call(`/api/admin/invites/${deleted}`, { method: 'DELETE', token: admin });
    assert.equal((await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: deleted })).data.error, 'invalid_invite');
    await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: used });
    await call(`/api/admin/invites/${used}`, { method: 'DELETE', token: admin });
    const { invites } = (await call('/api/admin/invites', { token: admin })).data;
    assert.deepEqual(invites.map((i) => [i.code, i.usedBy]), [[used, 'Baloo']]);
  });
});

describe('sessions', () => {
  test('signing in gives a session; signing out ends that one only', async () => {
    const { call } = await start();
    const login = () => call('/api/auth/login', { method: 'POST', body: { email: 'Akela@example.be', password: 'correct horse' } });
    const first = (await login()).data.token;
    const second = (await login()).data.token;
    await call('/api/auth/logout', { method: 'POST', token: first });
    assert.equal((await call('/api/me', { token: first })).status, 401);
    assert.equal((await call('/api/me', { token: second })).status, 200);
  });

  test('a wrong password and an unknown address give the same answer', async () => {
    const { call } = await start();
    const wrong = await call('/api/auth/login', { method: 'POST', body: { email: 'akela@example.be', password: 'wrong horse' } });
    const unknown = await call('/api/auth/login', { method: 'POST', body: { email: 'nobody@example.be', password: 'wrong horse' } });
    assert.deepEqual([wrong.status, wrong.data], [401, { error: 'bad_credentials' }]);
    assert.deepEqual([unknown.status, unknown.data], [401, { error: 'bad_credentials' }]);
  });

  test('changing the password signs out the other devices, not this one', async () => {
    const { call, admin } = await start();
    const other = (await call('/api/auth/login', { method: 'POST', body: { email: 'akela@example.be', password: 'correct horse' } })).data.token;
    const res = await call('/api/me/password', { method: 'POST', token: admin, body: { current: 'correct horse', next: 'another horse' } });
    assert.equal(res.status, 200);
    assert.equal((await call('/api/me', { token: other })).status, 401);
    assert.equal((await call('/api/me', { token: admin })).status, 200);
  });
});

describe('members', () => {
  test('an administrator lists the members, makes one administrator, and cannot change themselves', async () => {
    const { call, register, admin, invite } = await start();
    const baloo = (await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: await invite() })).data;
    const { users } = (await call('/api/admin/users', { token: admin })).data;
    assert.deepEqual(users.map((u) => [u.name, u.isAdmin, u.hasPassword]), [['Akela', true, true], ['Baloo', false, true]]);

    assert.equal((await call(`/api/admin/users/${baloo.user.id}`, { method: 'PATCH', token: admin, body: { isAdmin: true } })).status, 200);
    assert.equal((await call('/api/admin/users', { token: baloo.token })).status, 200);

    const self = await call(`/api/admin/users/${users[0].id}`, { method: 'PATCH', token: admin, body: { isAdmin: false } });
    assert.deepEqual([self.status, self.data.error], [400, 'cannot_change_self']);
    const deleteSelf = await call(`/api/admin/users/${users[0].id}`, { method: 'DELETE', token: admin });
    assert.deepEqual([deleteSelf.status, deleteSelf.data.error], [400, 'cannot_change_self']);
  });

  test('a temporary password replaces the old one and ends every session of that member', async () => {
    const { call, register, admin, invite } = await start();
    const baloo = (await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: await invite() })).data;
    const { password } = (await call(`/api/admin/users/${baloo.user.id}/reset-password`, { method: 'POST', token: admin })).data;
    assert.match(password, /^[A-Z2-9]{12}$/);
    assert.equal((await call('/api/me', { token: baloo.token })).status, 401);
    const login = await call('/api/auth/login', { method: 'POST', body: { email: 'baloo@example.be', password } });
    assert.equal(login.status, 200);
  });

  test('a deleted member can no longer sign in', async () => {
    const { call, register, admin, invite } = await start();
    const baloo = (await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: await invite() })).data;
    assert.equal((await call(`/api/admin/users/${baloo.user.id}`, { method: 'DELETE', token: admin })).status, 200);
    assert.equal((await call('/api/me', { token: baloo.token })).status, 401);
    const login = await call('/api/auth/login', { method: 'POST', body: { email: 'baloo@example.be', password: 'correct horse' } });
    assert.equal(login.status, 401);
  });
});
