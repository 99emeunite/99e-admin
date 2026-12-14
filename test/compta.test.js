import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { line, csv, mowgli, baloo, kaa, raksha, hathi } from './desk-file.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const bagheera = { Tiers: '1000006', Nom: 'Panthère', Prenom: 'Bagheera' };

// The meute: Baloo leads it, Raksha is one of its animateurs, Mowgli a cub. Kaa leads the troupe.
// Hathi and Bagheera are the unit staff.
const UNIT = [
  line(mowgli, 'meute'),
  line(baloo, 'meute', 'Animateur responsable'),
  line(raksha, 'meute', 'Animateur'),
  line(kaa, 'troupe', 'Animateur responsable'),
  line(hathi, 'unit', "Animateur d'unité"),
  line(bagheera, 'unit', "Equipier d'unité"),
];

async function start() {
  const db = openDb(':memory:');
  const server = http.createServer(createApp({ db, config: { webDir: '/nonexistent' } }));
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
  const importDesk = (file) =>
    call('/api/admin/desk-import', { method: 'POST', token: admin, body: { file: Buffer.from(file).toString('base64'), apply: true } });
  await importDesk(csv(...UNIT));

  const sections = Object.fromEntries(
    (await call('/api/admin/sections', { token: admin })).data.sections.map((s) => [s.branch, s.id]),
  );
  const people = async (branch) => (await call(`/api/admin/sections/${sections[branch]}/people`, { token: admin })).data.people;
  const personId = async (branch, firstName) => (await people(branch)).find((p) => p.firstName === firstName).id;

  // Each member signs up with an invite, and an administrator links the account to them.
  const tokens = {};
  for (const [branch, firstName] of [['louveteaux', 'Mowgli'], ['louveteaux', 'Baloo'], ['louveteaux', 'Raksha'], ['eclaireurs', 'Kaa'], ['staff', 'Hathi'], ['staff', 'Bagheera']]) {
    const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const made = await register({ email: `${firstName.toLowerCase()}@example.be`, name: firstName, inviteCode });
    tokens[firstName] = made.data.token;
    await call(`/api/admin/people/${await personId(branch, firstName)}`, {
      method: 'PATCH',
      token: admin,
      body: { userId: made.data.user.id },
    });
  }
  const designate = async (branch, firstName, treasurer = true) =>
    call(`/api/admin/sections/${sections[branch]}/people/${await personId(branch, firstName)}`, {
      method: 'PATCH',
      token: admin,
      body: { treasurer },
    });
  const compta = async (firstName) => (await call('/api/compta', { token: tokens[firstName] })).data;
  return { call, admin, importDesk, sections, people, designate, compta, tokens };
}

const shown = (c) => c.sections.map((s) => [s.branch, s.canWrite]);

describe('Compta: who reads and who keeps which books', () => {
  test('an animateur reads their section’s books and its treasurers keep them; a cub and another section’s animateurs see none', async () => {
    const { designate, compta, people } = await start();
    assert.equal((await designate('louveteaux', 'Baloo')).status, 200);
    assert.equal((await people('louveteaux')).find((p) => p.firstName === 'Baloo').treasurer, true);

    assert.deepEqual(shown(await compta('Baloo')), [['louveteaux', true]]);
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
    assert.deepEqual(shown(await compta('Kaa')), [['eclaireurs', false]]);
    assert.deepEqual(await compta('Mowgli'), { sections: [], canEditBankAccounts: false });
  });

  test('an account linked to no member sees no section, an administrator’s too', async () => {
    const { call, admin } = await start();
    assert.deepEqual((await call('/api/compta', { token: admin })).data, { sections: [], canEditBankAccounts: false });
  });

  test('the unit staff reads every section’s books, by age, and keeps only its own as treasurer', async () => {
    const { designate, compta } = await start();
    await designate('staff', 'Hathi');
    assert.deepEqual(shown(await compta('Hathi')), [['louveteaux', false], ['eclaireurs', false], ['staff', true]]);
    assert.deepEqual(shown(await compta('Bagheera')), [['louveteaux', false], ['eclaireurs', false], ['staff', false]]);
  });

  test('a treasurer stops being one when they are designated no longer', async () => {
    const { designate, compta } = await start();
    await designate('louveteaux', 'Raksha');
    await designate('louveteaux', 'Raksha', false);
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
  });

  test('only an animateur of the section can be its treasurer', async () => {
    const { call, admin, sections, designate, people } = await start();
    assert.deepEqual((await designate('louveteaux', 'Mowgli')).data, { error: 'not_a_leader' });
    const kaaId = (await people('eclaireurs')).find((p) => p.firstName === 'Kaa').id;
    const elsewhere = await call(`/api/admin/sections/${sections.louveteaux}/people/${kaaId}`, {
      method: 'PATCH',
      token: admin,
      body: { treasurer: true },
    });
    assert.deepEqual([elsewhere.status, elsewhere.data.error], [400, 'not_a_leader']);
  });

  test('an import that no longer lists a treasurer leading the section ends it, and their coming back does not restore it', async () => {
    const { importDesk, designate, compta } = await start();
    await designate('louveteaux', 'Raksha');
    const others = UNIT.filter((l) => !l.startsWith(raksha.Tiers));
    await importDesk(csv(...others, line(raksha, 'meute', 'Scout')));
    assert.deepEqual(shown(await compta('Raksha')), []);
    await importDesk(csv(...UNIT));
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
  });
});

describe('Compta: bank accounts', () => {
  const meuteAccount = { name: 'Compte de la meute', iban: 'be68 5390 0754 7034' };

  test('a unit staff treasurer records a section’s bank account, which all its readers see', async () => {
    const { call, sections, designate, compta, tokens } = await start();
    await designate('staff', 'Hathi');
    assert.equal((await compta('Hathi')).canEditBankAccounts, true);
    const made = await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
      method: 'POST',
      token: tokens.Hathi,
      body: meuteAccount,
    });
    assert.equal(made.status, 201);
    assert.deepEqual(made.data, { id: made.data.id, name: 'Compte de la meute', iban: 'BE68539007547034' });

    for (const who of ['Raksha', 'Bagheera', 'Hathi']) {
      const meute = (await compta(who)).sections.find((s) => s.branch === 'louveteaux');
      assert.deepEqual(meute.bankAccounts, [made.data], who);
    }
    assert.deepEqual((await compta('Kaa')).sections[0].bankAccounts, []);

    const edited = await call(`/api/compta/bank-accounts/${made.data.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Meute', iban: 'BE71 0961 2345 6769' },
    });
    assert.deepEqual(edited.data, { id: made.data.id, name: 'Meute', iban: 'BE71096123456769' });
    assert.equal((await call(`/api/compta/bank-accounts/${made.data.id}`, { method: 'DELETE', token: tokens.Hathi })).status, 200);
    assert.deepEqual((await compta('Raksha')).sections[0].bankAccounts, []);
  });

  test('a section’s treasurer and the rest of the unit staff cannot record bank accounts', async () => {
    const { call, sections, designate, compta, tokens } = await start();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    for (const who of ['Baloo', 'Bagheera']) {
      assert.equal((await compta(who)).canEditBankAccounts, false, who);
      const tried = await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
        method: 'POST',
        token: tokens[who],
        body: meuteAccount,
      });
      assert.deepEqual([tried.status, tried.data.error], [403, 'forbidden'], who);
    }
    const { id } = (await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
      method: 'POST',
      token: tokens.Hathi,
      body: meuteAccount,
    })).data;
    const edit = await call(`/api/compta/bank-accounts/${id}`, { method: 'PATCH', token: tokens.Baloo, body: meuteAccount });
    const remove = await call(`/api/compta/bank-accounts/${id}`, { method: 'DELETE', token: tokens.Baloo });
    assert.deepEqual([edit.status, remove.status], [403, 403]);
  });

  test('an IBAN whose check digits are wrong is refused, and one already recorded too', async () => {
    const { call, sections, designate, tokens } = await start();
    await designate('staff', 'Hathi');
    const add = (section, body) =>
      call(`/api/compta/sections/${sections[section]}/bank-accounts`, { method: 'POST', token: tokens.Hathi, body });
    const wrong = await add('louveteaux', { name: 'Meute', iban: 'BE68 5390 0754 7035' });
    assert.deepEqual([wrong.status, wrong.data], [400, { error: 'invalid', field: 'iban' }]);
    await add('louveteaux', meuteAccount);
    const again = await add('eclaireurs', { name: 'Troupe', iban: 'BE68539007547034' });
    assert.deepEqual([again.status, again.data.error], [409, 'iban_taken']);
  });
});
