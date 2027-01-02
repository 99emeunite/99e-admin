import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { line, csv } from './desk-file.js';
import { startUnit, UNIT } from './unit.js';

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
      unitStaff: false,
      branch: null,
      totem: null,
      birthday: null,
      campDays: [],
      passageDays: [],
      arcEnCielDays: made.data.user.arcEnCielDays,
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

  test('a deleted invite no longer opens an account; a used one is no longer listed, and is kept for it to open no other', async () => {
    const { call, register, admin, invite } = await start();
    const deleted = await invite();
    const used = await invite();
    await call(`/api/admin/invites/${deleted}`, { method: 'DELETE', token: admin });
    assert.equal((await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: deleted })).data.error, 'invalid_invite');
    await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: used });
    await call(`/api/admin/invites/${used}`, { method: 'DELETE', token: admin });
    assert.deepEqual((await call('/api/admin/invites', { token: admin })).data.invites, []);
    assert.equal((await register({ email: 'kaa@example.be', name: 'Kaa', inviteCode: used })).data.error, 'invalid_invite');
  });
});

test('the invite of an account deleted since opens no other', async () => {
  const { call, register, admin, invite } = await start();
  const inviteCode = await invite();
  const baloo = (await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode })).data;
  await call(`/api/admin/users/${baloo.user.id}`, { method: 'DELETE', token: admin });
  const again = await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode });
  assert.deepEqual([again.status, again.data.error], [400, 'invalid_invite']);
});

test('every invite is listed, however many an administrator makes at once', async () => {
  const { call, admin, invite } = await start();
  const codes = [];
  for (let i = 0; i < 60; i++) codes.push(await invite());
  const { invites } = (await call('/api/admin/invites', { token: admin })).data;
  assert.deepEqual(invites.map((i) => i.code).sort(), codes.sort());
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

describe('an administrator signed in as a member', () => {
  const opened = async () => {
    const { call, register, admin, invite } = await start();
    const baloo = (await register({ email: 'baloo@example.be', name: 'Baloo', inviteCode: await invite() })).data;
    const impersonate = (id, token = admin) => call(`/api/admin/users/${id}/impersonate`, { method: 'POST', token });
    const res = await impersonate(baloo.user.id);
    assert.equal(res.status, 201);
    return { call, register, admin, invite, baloo, impersonate, user: res.data.user, token: res.data.token };
  };

  test('has that member\'s account and rights, until they come back to their own; the member stays signed in', async () => {
    const { call, admin, baloo, user, token } = await opened();
    assert.deepEqual(user, baloo.user);
    assert.deepEqual((await call('/api/me', { token })).data.user, baloo.user);
    assert.equal((await call('/api/admin/users', { token })).status, 403);

    await call('/api/auth/logout', { method: 'POST', token });
    assert.equal((await call('/api/me', { token })).status, 401);
    assert.equal((await call('/api/me', { token: admin })).data.user.name, 'Akela');
    assert.equal((await call('/api/me', { token: baloo.token })).status, 200);
  });

  test('changes neither how the member signs in nor the devices they are notified on', async () => {
    const { call, token } = await opened();
    for (const [method, path, body] of [
      ['POST', '/api/me/password', { current: 'correct horse', next: 'another horse' }],
      ['POST', '/api/me/google', { idToken: 'x' }],
      ['DELETE', '/api/me/google'],
      ['POST', '/api/push/devices', { token: 'x'.repeat(30) }],
    ]) {
      const res = await call(path, { method, token, body });
      assert.deepEqual([res.status, res.data.error], [403, 'impersonated'], `${method} ${path}`);
    }
  });

  test('as another administrator, opens no third account; an unknown account is not found', async () => {
    const { call, admin, baloo, impersonate } = await opened();
    const { id } = (await call('/api/me', { token: admin })).data.user;
    await call(`/api/admin/users/${baloo.user.id}`, { method: 'PATCH', token: admin, body: { isAdmin: true } });
    const asBaloo = (await impersonate(baloo.user.id)).data.token;
    assert.equal((await call('/api/admin/users', { token: asBaloo })).status, 200);
    assert.equal((await impersonate(id, asBaloo)).data.error, 'impersonated');
    assert.equal((await impersonate(999)).status, 404);
  });

  test('is signed out of it with their own session', async () => {
    const { call, admin, baloo, token } = await opened();
    await call('/api/auth/logout', { method: 'POST', token: admin });
    assert.equal((await call('/api/me', { token })).status, 401);
    assert.equal((await call('/api/me', { token: baloo.token })).status, 200);
  });

  test('is signed out of it when they are no longer administrator', async () => {
    const { call, register, admin, invite, baloo, impersonate } = await opened();
    const kaa = (await register({ email: 'kaa@example.be', name: 'Kaa', inviteCode: await invite() })).data;
    const setAdmin = (isAdmin) => call(`/api/admin/users/${kaa.user.id}`, { method: 'PATCH', token: admin, body: { isAdmin } });
    await setAdmin(true);
    const { token } = (await impersonate(baloo.user.id, kaa.token)).data;
    assert.equal((await call('/api/me', { token })).status, 200);
    await setAdmin(false);
    assert.equal((await call('/api/me', { token })).status, 401);
    assert.equal((await call('/api/me', { token: kaa.token })).status, 200);
  });

  test('is signed out of it after a day, even while using it', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const { call, admin, token } = await opened();
    t.mock.timers.tick(DAY - 60_000);
    assert.equal((await call('/api/me', { token })).status, 200);
    t.mock.timers.tick(2 * 60_000);
    assert.equal((await call('/api/me', { token })).status, 401);
    assert.equal((await call('/api/me', { token: admin })).status, 200);
  });
});

describe('an administrator signed in as an animateur who has no account yet', () => {
  /**
   * The unit, with Chil, an animateur of the meute whose address in Desk is [email], and Ikki, one
   * of its cubs: neither has an account.
   */
  const withChil = async (email = 'chil@example.be') => {
    const unit = await startUnit(servers);
    await unit.importDesk(
      csv(
        ...UNIT,
        line({ 'ID Membre': '1000098', 'Membre : Nom': 'Porc-Épic', 'Membre : Prénom': 'Ikki' }, 'meute'),
        line({ 'ID Membre': '1000099', 'Membre : Nom': 'Vautour', 'Membre : Prénom': 'Chil', EMail: email }, 'meute', 'Animateur'),
      ),
    );
    const id = async (firstName) => (await unit.people('louveteaux')).find((p) => p.firstName === firstName).id;
    const open = async (firstName = 'Chil', token = unit.admin) =>
      unit.call(`/api/admin/people/${await id(firstName)}/impersonate`, { method: 'POST', token });
    const listed = async () => (await unit.call('/api/admin/people', { token: unit.admin })).data.people.find((p) => p.firstName === 'Chil');
    const invite = async () => unit.call('/api/admin/invites', { method: 'POST', token: unit.admin, body: { personId: await id('Chil') } });
    const register = (body) => unit.call('/api/auth/register', { method: 'POST', body: { password: 'correct horse', ...body } });
    const login = (email) => unit.call('/api/auth/login', { method: 'POST', body: { email, password: 'correct horse' } });
    return { ...unit, open, listed, invite, register, login };
  };

  test('has an account made for them, linked to them and with their rights, that nobody signs in to; opened again, it is the same', async () => {
    const { call, admin, open, listed, login } = await withChil('Chil@Example.be');
    const { status, data } = await open();
    assert.equal(status, 201);
    const { id, email, name, branch, hasPassword, googleEmail } = data.user;
    assert.deepEqual([email, name, branch, hasPassword, googleEmail], ['chil@example.be', 'Chil Vautour', 'louveteaux', false, null]);
    assert.equal((await call('/api/compta', { token: data.token })).data.linked, true);
    assert.equal((await call('/api/admin/users', { token: data.token })).status, 403);

    assert.deepEqual((await listed()).user, { id, name: 'Chil Vautour', signsIn: false });
    const account = (await call('/api/admin/users', { token: admin })).data.users.find((u) => u.id === id);
    assert.deepEqual([account.personName, account.hasPassword, account.googleEmail], ['Chil Vautour', false, null]);
    assert.equal((await login('chil@example.be')).data.error, 'bad_credentials');

    await call('/api/auth/logout', { method: 'POST', token: data.token });
    assert.equal((await open()).data.user.id, id);
  });

  test('the invite in their name hands them that account, under the name and the address they sign up with', async () => {
    const { open, listed, invite, register, login } = await withChil();
    const { id } = (await open()).data.user;
    const invited = await invite();
    assert.equal(invited.status, 201);

    const made = await register({ email: 'chil.vautour@example.be', name: 'Chil', inviteCode: invited.data.code });
    assert.deepEqual([made.status, made.data.user.id, made.data.user.hasPassword], [201, id, true]);
    assert.deepEqual((await listed()).user, { id, name: 'Chil', signsIn: true });
    assert.equal((await login('chil.vautour@example.be')).data.user.id, id);
    assert.equal((await login('chil@example.be')).status, 401);
    assert.equal((await invite()).data.error, 'person_has_account');
    assert.equal((await open()).data.error, 'person_has_account');
  });

  test('the address Desk gives them signs them up too; an invite in no one’s name does not hand the account over', async () => {
    const { call, admin, open, invite, register } = await withChil();
    const { id } = (await open()).data.user;
    const blank = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const other = await register({ email: 'chil@example.be', name: 'Chil', inviteCode: blank });
    assert.deepEqual([other.status, other.data.error], [409, 'email_taken']);
    const made = await register({ email: 'chil@example.be', name: 'Chil', inviteCode: (await invite()).data.code });
    assert.deepEqual([made.status, made.data.user.id], [201, id]);
  });

  test('a temporary password opens that account to them too, at the address Desk gives', async () => {
    const { call, admin, open, listed, login } = await withChil();
    const { id } = (await open()).data.user;
    const { password } = (await call(`/api/admin/users/${id}/reset-password`, { method: 'POST', token: admin })).data;
    const signedIn = await call('/api/auth/login', { method: 'POST', body: { email: 'chil@example.be', password } });
    assert.deepEqual([signedIn.status, signedIn.data.user.id], [200, id]);
    assert.equal((await listed()).user.signsIn, true);
    assert.equal((await login('chil@example.be')).status, 401);
  });

  test('is refused for a member who is no animateur, who signs in to an account, whose address Desk does not give or another account has; an unknown member is not found', async () => {
    const { call, admin, open } = await withChil();
    const refused = async (res) => [(await res).status, (await res).data.error];
    assert.deepEqual(await refused(open('Ikki')), [400, 'invite_not_a_leader']);
    assert.deepEqual(await refused(open('Baloo')), [409, 'person_has_account']);
    assert.deepEqual(await refused(call('/api/admin/people/999/impersonate', { method: 'POST', token: admin })), [404, 'not_found']);
    assert.deepEqual(await refused((await withChil('')).open()), [409, 'person_no_address']);
    assert.deepEqual(await refused((await withChil('akela@example.be')).open()), [409, 'email_taken']);
  });

  test('as another administrator, opens no account for a third', async () => {
    const { call, admin, open, tokens } = await withChil();
    const baloo = (await call('/api/me', { token: tokens.Baloo })).data.user.id;
    await call(`/api/admin/users/${baloo}`, { method: 'PATCH', token: admin, body: { isAdmin: true } });
    const asBaloo = (await call(`/api/admin/users/${baloo}/impersonate`, { method: 'POST', token: admin })).data.token;
    const res = await open('Chil', asBaloo);
    assert.deepEqual([res.status, res.data.error], [403, 'impersonated']);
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

describe('sections', () => {
  test('an administrator defines sections, listed by branch from the youngest, then by name', async () => {
    const { call, admin } = await start();
    const add = (name, branch) => call('/api/admin/sections', { method: 'POST', token: admin, body: { name, branch } });
    assert.equal((await add('Staff d’unité', 'staff')).status, 201);
    assert.equal((await add('Waingunga', 'louveteaux')).status, 201);
    const seeonee = (await add(' Seeonee ', 'louveteaux')).data;
    assert.equal((await add('Les Lutins', 'baladins')).status, 201);
    assert.deepEqual(seeonee, { id: seeonee.id, name: 'Seeonee', branch: 'louveteaux' });

    const { sections } = (await call('/api/members', { token: admin })).data;
    assert.deepEqual(sections.map((s) => [s.name, s.branch]), [
      ['Les Lutins', 'baladins'],
      ['Seeonee', 'louveteaux'],
      ['Waingunga', 'louveteaux'],
      ['Staff d’unité', 'staff'],
    ]);
  });

  test('a section is renamed or moved to another branch, and deleted', async () => {
    const { call, admin } = await start();
    const { id } = (await call('/api/admin/sections', { method: 'POST', token: admin, body: { name: 'Troupe', branch: 'eclaireurs' } })).data;
    const edited = await call(`/api/admin/sections/${id}`, { method: 'PATCH', token: admin, body: { name: 'Poste', branch: 'pionniers' } });
    assert.deepEqual(edited.data, { id, name: 'Poste', branch: 'pionniers' });
    assert.deepEqual((await call('/api/members', { token: admin })).data.sections, [{ id, name: 'Poste', branch: 'pionniers', deskCode: null, deskName: null, members: 0 }]);

    assert.equal((await call(`/api/admin/sections/${id}`, { method: 'DELETE', token: admin })).status, 200);
    assert.deepEqual((await call('/api/members', { token: admin })).data.sections, []);
    assert.equal((await call(`/api/admin/sections/${id}`, { method: 'DELETE', token: admin })).status, 404);
  });

  test('a section needs a name of its own, whatever its capitals, and one of the seven branches', async () => {
    const { call, admin } = await start();
    const add = (body) => call('/api/admin/sections', { method: 'POST', token: admin, body });
    const { id } = (await add({ name: 'Clan', branch: 'route' })).data;
    const route = (await add({ name: 'Raiders', branch: 'route' })).data;

    const twice = await add({ name: 'clan', branch: 'route' });
    assert.deepEqual([twice.status, twice.data.error], [409, 'section_name_taken']);
    const renamed = await call(`/api/admin/sections/${route.id}`, { method: 'PATCH', token: admin, body: { name: 'CLAN', branch: 'route' } });
    assert.deepEqual([renamed.status, renamed.data.error], [409, 'section_name_taken']);
    // Its own name, with other capitals, is not taken.
    const same = await call(`/api/admin/sections/${id}`, { method: 'PATCH', token: admin, body: { name: 'CLAN', branch: 'route' } });
    assert.equal(same.status, 200);

    const unnamed = await add({ name: '  ', branch: 'route' });
    assert.deepEqual([unnamed.status, unnamed.data.error, unnamed.data.field], [400, 'invalid', 'name']);
    const scouts = await add({ name: 'Scouts', branch: 'scouts' });
    assert.deepEqual([scouts.status, scouts.data.error, scouts.data.field], [400, 'invalid', 'branch']);
  });
});

describe('scout years', () => {
  test('an administrator introduces the scout years, each once, listed from the latest', async () => {
    const { call, admin } = await start();
    const add = (startYear) => call('/api/admin/years', { method: 'POST', token: admin, body: { startYear } });
    assert.equal((await add(2026)).status, 201);
    const made = await add(2027);
    assert.deepEqual(made.data, { id: made.data.id, startYear: 2027, current: false });
    const again = await add(2026);
    assert.deepEqual([again.status, again.data.error], [409, 'scout_year_taken']);
    const odd = await add('2026-2027');
    assert.deepEqual([odd.status, odd.data], [400, { error: 'invalid', field: 'startYear' }]);
    const years = async () => (await call('/api/admin/years', { token: admin })).data.years.map((y) => y.startYear);
    assert.deepEqual(await years(), [2027, 2026]);

    assert.equal((await call(`/api/admin/years/${made.data.id}`, { method: 'DELETE', token: admin })).status, 200);
    assert.deepEqual(await years(), [2026]);
  });

  test('the first scout year is the current one, until an administrator makes another current; the current one is not deleted', async () => {
    const { call, admin } = await start();
    const add = async (startYear) => (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear } })).data;
    const first = await add(2026);
    assert.equal(first.current, true);
    const next = await add(2027);
    assert.equal(next.current, false);
    const current = async () => (await call('/api/admin/years', { token: admin })).data.years.filter((y) => y.current).map((y) => y.startYear);
    assert.deepEqual(await current(), [2026]);

    const deleted = await call(`/api/admin/years/${first.id}`, { method: 'DELETE', token: admin });
    assert.deepEqual([deleted.status, deleted.data.error], [409, 'scout_year_current']);
    assert.equal((await call(`/api/admin/years/${next.id}/current`, { method: 'POST', token: admin, body: {} })).status, 200);
    assert.deepEqual(await current(), [2027]);
    assert.equal((await call(`/api/admin/years/${first.id}`, { method: 'DELETE', token: admin })).status, 200);
    assert.equal((await call('/api/admin/years/999/current', { method: 'POST', token: admin, body: {} })).status, 404);
  });
});
