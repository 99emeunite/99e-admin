import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { DatabaseSync } from 'node:sqlite';
import { openDb, migrate } from '../server/db.js';
import { createApp } from '../server/app.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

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
  // As the app sends it: the file's bytes in base64.
  const importDesk = (csv, apply, encoding = 'utf8') =>
    call('/api/admin/desk-import', { method: 'POST', token: admin, body: { file: Buffer.from(csv, encoding).toString('base64'), apply } });
  const sections = async () => (await call('/api/admin/sections', { token: admin })).data.sections;
  const people = async (sectionId) => (await call(`/api/admin/sections/${sectionId}/people`, { token: admin })).data.people;
  return { db, call, register, admin, importDesk, sections, people };
}

// The header line of a Desk export (« Export des membres », December 2026), in its order.
const HEADER =
  "Tiers,Nom,Prenom,Genre,Date de naissance,Tél,GSM,Email Tiers,Rue,No,Bte,cplt adr,Code Postal,Ville,Pays,Type d'adresse," +
  "Courrier fédération,Courrier d'unité,Tarif,Assurance complémentaire,Groupe unités,Fonction au sein de l'unité,FONCTION," +
  'Branche,SECTION,Section,Handicap,Date début,Date fin,fin de mandat,Fonction principale,Totem,Quali,Sizaine/Patrouillle,' +
  'Niveau formation,' + Array.from({ length: 20 }, (_, i) => (i === 14 ? 'Zone 15' : `Champ libre ${i + 1}`)).join(',');
const COLUMNS = HEADER.split(',');

const UNIT = 'BH099-SCOUTS DU METTEWIE - MOLENBEEK-SAINT-JEAN';
const SECTIONS = {
  meute: { Branche: 'Louveteaux', SECTION: 'MEUTE FLEUR ROUGE', Section: 'BH099L1' },
  troupe: { Branche: 'Eclaireurs', SECTION: 'LA TROUPE RANGERS', Section: 'BH099E1' },
  iama: { Branche: 'Iama locaux', SECTION: 'BH099 Clan Iama', Section: 'BH099AL1' },
  unit: { Branche: '', SECTION: '', Section: '' },
};

/** One line of the export: the person [p] in [section], with [fn]. */
function line(p, section, fn = 'Scout', extra = {}) {
  const row = {
    Genre: 'H',
    'Date de naissance': '2016-03-04',
    'Email Tiers': `${p.Prenom.toLowerCase()}@example.be`,
    Rue: 'Rue des Loups',
    No: '7',
    'Code Postal': '1080',
    Ville: 'Molenbeek-Saint-Jean',
    Pays: 'BELGIQUE',
    "Type d'adresse": 'Domicile',
    'Fonction au sein de l\'unité': UNIT,
    'Groupe unités': 'Bruxelles-Zénith Ouest',
    'Date début': '2026-09-01',
    'Fonction principale': 'true',
    Handicap: 'false',
    ...p,
    ...SECTIONS[section],
    FONCTION: fn,
    ...extra,
  };
  return COLUMNS.map((c) => row[c] ?? '').join(',');
}

const mowgli = { Tiers: '1000001', Nom: 'Jungle', Prenom: 'Mowgli' };
const baloo = { Tiers: '1000002', Nom: 'Ours', Prenom: 'Baloo', 'Date de naissance': '1998-05-06', Totem: 'Ours brun' };
const kaa = { Tiers: '1000003', Nom: 'Python', Prenom: 'Kaa' };
const raksha = { Tiers: '1000004', Nom: 'Louve', Prenom: 'Raksha', Genre: 'F' };
const hathi = { Tiers: '1000005', Nom: 'Éléphant', Prenom: 'Hathi' };

const csv = (...lines) => [HEADER, ...lines].join('\n') + '\n';

describe('Desk import', () => {
  test('a preview says what the import would do, each member with their totem, and changes nothing', async () => {
    const { importDesk, sections } = await start();
    const preview = await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'meute', 'Animateur responsable')), false);
    assert.equal(preview.status, 200);
    // By surname: Jungle, then Ours.
    assert.deepEqual(preview.data, {
      people: 2,
      arriving: [
        { firstName: 'Mowgli', lastName: 'Jungle', totem: null, cubTotem: null, sections: ['MEUTE FLEUR ROUGE'] },
        { firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', cubTotem: 'Akela', sections: ['MEUTE FLEUR ROUGE'] },
      ],
      leaving: [],
      sections: [
        {
          name: 'MEUTE FLEUR ROUGE',
          branch: 'louveteaux',
          members: 2,
          state: 'created',
          people: [
            { firstName: 'Mowgli', lastName: 'Jungle', totem: null, cubTotem: null, functions: ['Scout'] },
            { firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', cubTotem: 'Akela', functions: ['Animateur responsable'] },
          ],
        },
      ],
    });
    assert.deepEqual(await sections(), []);
  });

  test('the sections come from Desk with their branch, the unit staff and the Iama included, and each lists its members', async () => {
    const { importDesk, sections, people } = await start();
    const file = csv(
      line(mowgli, 'meute'),
      line(baloo, 'meute', 'Animateur responsable'),
      // A second address is a second line of the same person.
      line(baloo, 'meute', 'Animateur responsable', { "Type d'adresse": 'Adresse secondaire', Rue: 'Rue du Camp', No: '1' }),
      // Baloo is also in the unit staff, which Desk lists without a branch or a section.
      line(baloo, 'unit', "Equipier d'unité", { 'Fonction principale': 'false' }),
      line(kaa, 'troupe'),
      line(hathi, 'iama', 'Iama local'),
    );
    const done = await importDesk(file, true);
    assert.equal(done.status, 200);
    assert.equal(done.data.people, 4);

    const list = await sections();
    assert.deepEqual(list.map((s) => [s.name, s.branch, s.members]), [
      ['MEUTE FLEUR ROUGE', 'louveteaux', 2],
      ['LA TROUPE RANGERS', 'eclaireurs', 1],
      ['BH099 Clan Iama', 'iama', 1],
      ['Staff d’unité', 'staff', 1],
    ]);

    const meute = await people(list[0].id);
    // By surname: Jungle, then Ours.
    assert.deepEqual(meute.map((p) => [p.firstName, p.functions]), [['Mowgli', ['Scout']], ['Baloo', ['Animateur responsable']]]);
    const b = meute.find((p) => p.firstName === 'Baloo');
    assert.deepEqual(b, {
      id: b.id,
      lastName: 'Ours',
      firstName: 'Baloo',
      gender: 'H',
      birthDate: '1998-05-06',
      email: 'baloo@example.be',
      phone: null,
      mobile: null,
      address: { street: 'Rue des Loups', number: '7', box: null, postalCode: '1080', city: 'Molenbeek-Saint-Jean' },
      totem: 'Ours brun',
      user: null,
      cubTotem: { name: 'Akela', fixed: true },
      functions: ['Animateur responsable'],
    });
    assert.deepEqual((await people(list[3].id)).map((p) => [p.firstName, p.functions]), [['Baloo', ["Equipier d'unité"]]]);
  });

  test('a new import updates the members, removes those Desk no longer lists, and keeps the names given to sections', async () => {
    const { call, admin, importDesk, sections, people } = await start();
    // Made by hand before the first import: Desk's section of the same name joins it.
    const made = (await call('/api/admin/sections', { method: 'POST', token: admin, body: { name: 'La Troupe Rangers', branch: 'eclaireurs' } })).data;
    await importDesk(csv(line(mowgli, 'meute'), line(kaa, 'troupe'), line(raksha, 'meute', 'Animateur', { Totem: 'Louve grise' })), true);
    const meute = (await sections()).find((s) => s.name === 'MEUTE FLEUR ROUGE');
    await call(`/api/admin/sections/${meute.id}`, { method: 'PATCH', token: admin, body: { name: 'Meute Fleur Rouge', branch: 'louveteaux' } });

    const preview = await importDesk(csv(line({ ...mowgli, Nom: 'Jungle-Loup' }, 'meute'), line(kaa, 'troupe'), line(hathi, 'meute')), false);
    assert.deepEqual(preview.data, {
      people: 3,
      arriving: [{ firstName: 'Hathi', lastName: 'Éléphant', totem: null, cubTotem: null, sections: ['Meute Fleur Rouge'] }],
      // With the sections they leave, under the names given here.
      leaving: [{ firstName: 'Raksha', lastName: 'Louve', totem: 'Louve grise', cubTotem: null, sections: ['Meute Fleur Rouge'] }],
      sections: [
        {
          name: 'Meute Fleur Rouge',
          branch: 'louveteaux',
          members: 2,
          state: 'kept',
          people: [
            { firstName: 'Hathi', lastName: 'Éléphant', totem: null, cubTotem: null, functions: ['Scout'] },
            { firstName: 'Mowgli', lastName: 'Jungle-Loup', totem: null, cubTotem: null, functions: ['Scout'] },
          ],
        },
        {
          name: 'La Troupe Rangers',
          branch: 'eclaireurs',
          members: 1,
          state: 'kept',
          people: [{ firstName: 'Kaa', lastName: 'Python', totem: null, cubTotem: null, functions: ['Scout'] }],
        },
      ],
    });
    await importDesk(csv(line({ ...mowgli, Nom: 'Jungle-Loup' }, 'meute'), line(kaa, 'troupe'), line(hathi, 'meute')), true);

    const list = await sections();
    // The name given here stays; Desk's own stays beside it, read-only, with its code.
    assert.deepEqual(list.map((s) => [s.id, s.name, s.deskName, s.deskCode, s.members]), [
      [meute.id, 'Meute Fleur Rouge', 'MEUTE FLEUR ROUGE', 'BH099L1', 2],
      [made.id, 'La Troupe Rangers', 'LA TROUPE RANGERS', 'BH099E1', 1],
    ]);
    assert.deepEqual((await people(meute.id)).map((p) => `${p.firstName} ${p.lastName}`), ['Hathi Éléphant', 'Mowgli Jungle-Loup']);

    const { lastDeskImport } = (await call('/api/admin/sections', { token: admin })).data;
    assert.deepEqual([lastDeskImport.people, lastDeskImport.by], [3, 'Akela']);
  });

  test('a meute’s animateurs go by their louveteau totem: Akela for the one in charge, the others’ entered here and kept by each import', async () => {
    const { call, admin, importDesk, sections, people } = await start();
    const file = (...more) =>
      csv(
        line(mowgli, 'meute'),
        line(baloo, 'meute', 'Animateur responsable'),
        line(baloo, 'unit', "Equipier d'unité", { 'Fonction principale': 'false' }),
        line(kaa, 'troupe', 'Animateur'),
        ...more,
      );
    await importDesk(file(line(raksha, 'meute', 'Animateur', { Totem: 'Louve grise' })), true);
    const [meute, troupe, staff] = await sections();
    const cubTotems = async (sectionId) => (await people(sectionId)).map((p) => [p.firstName, p.cubTotem]);
    // By surname: Jungle, Louve, Ours.
    assert.deepEqual(await cubTotems(meute.id), [
      ['Mowgli', null],
      ['Raksha', { name: null, fixed: false }],
      ['Baloo', { name: 'Akela', fixed: true }],
    ]);
    assert.deepEqual(await cubTotems(troupe.id), [['Kaa', null]]);
    assert.deepEqual(await cubTotems(staff.id), [['Baloo', null]]);

    const r = (await people(meute.id))[1];
    const name = (cubTotem) => call(`/api/admin/people/${r.id}`, { method: 'PATCH', token: admin, body: { cubTotem } });
    assert.equal((await name(' Chil ')).status, 200);
    assert.deepEqual((await people(meute.id))[1].cubTotem, { name: 'Chil', fixed: false });

    const again = await importDesk(file(line(raksha, 'meute', 'Animateur', { Totem: 'Louve grise' })), false);
    assert.deepEqual(again.data.sections[0].people.map((p) => [p.firstName, p.totem, p.cubTotem]), [
      ['Mowgli', null, null],
      ['Raksha', 'Louve grise', 'Chil'],
      ['Baloo', 'Ours brun', 'Akela'],
    ]);
    await importDesk(file(line(raksha, 'meute', 'Animateur', { Totem: 'Louve grise' })), true);
    assert.deepEqual((await people(meute.id))[1].cubTotem, { name: 'Chil', fixed: false });
    assert.deepEqual((await importDesk(file(), false)).data.leaving, [
      { firstName: 'Raksha', lastName: 'Louve', totem: 'Louve grise', cubTotem: 'Chil', sections: ['MEUTE FLEUR ROUGE'] },
    ]);

    for (const wrong of [7, 'x'.repeat(81)]) {
      assert.deepEqual(Object.values(await name(wrong)), [400, { error: 'invalid', field: 'cubTotem' }]);
    }
    assert.equal((await name('')).status, 200);
    assert.deepEqual((await people(meute.id))[1].cubTotem, { name: null, fixed: false });
  });

  test('a section renamed in Desk is still found by its code, and shows Desk’s new name beside the one given here', async () => {
    const { call, admin, importDesk, sections } = await start();
    await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'unit', "Equipier d'unité")), true);
    const [meute, staff] = await sections();
    assert.deepEqual([staff.name, staff.deskName, staff.deskCode], ['Staff d’unité', null, 'BH099']);
    await call(`/api/admin/sections/${meute.id}`, { method: 'PATCH', token: admin, body: { name: 'Meute Fleur Rouge', branch: 'louveteaux' } });

    await importDesk(csv(line(mowgli, 'meute', 'Scout', { SECTION: 'MEUTE FLEUR ROUGE ET BLANCHE' })), true);
    const [again] = await sections();
    assert.deepEqual([again.id, again.name, again.deskName, again.members], [meute.id, 'Meute Fleur Rouge', 'MEUTE FLEUR ROUGE ET BLANCHE', 1]);
    const page = (await call(`/api/admin/sections/${meute.id}/people`, { token: admin })).data.section;
    assert.deepEqual(page, { id: meute.id, name: 'Meute Fleur Rouge', branch: 'louveteaux', deskCode: 'BH099L1', deskName: 'MEUTE FLEUR ROUGE ET BLANCHE' });
  });

  test('a file Desk wrote in other years is read too: semicolons, dates as 14/12/2026, Windows-1252', async () => {
    const { importDesk, sections, people } = await start();
    const file = csv(line(hathi, 'meute', 'Scout', { 'Date de naissance': '04/03/2016' })).replaceAll(',', ';');
    assert.equal((await importDesk(file, true, 'latin1')).status, 200);
    const [p] = await people((await sections())[0].id);
    assert.deepEqual([p.lastName, p.birthDate], ['Éléphant', '2016-03-04']);
  });

  test('a cell in quotes may hold the separator', async () => {
    const { importDesk, sections, people } = await start();
    const file = csv(line(kaa, 'meute', 'Scout', { Rue: '"Rue de la Paix, bâtiment ""B"""' }));
    await importDesk(file, true);
    const [p] = await people((await sections())[0].id);
    assert.equal(p.address.street, 'Rue de la Paix, bâtiment "B"');
  });

  test('a file that is not a whole Desk export is refused, saying why, and changes nothing', async () => {
    const { importDesk, sections } = await start();
    const refused = async (file) => {
      const res = await importDesk(file, true);
      assert.equal(res.status, 400);
      return res.data;
    };
    assert.equal((await refused('')).error, 'desk_empty');
    assert.deepEqual(await refused('Nom,Prenom\nJungle,Mowgli\n'), {
      error: 'desk_columns_missing',
      columns: ['Tiers', 'FONCTION', 'Branche', 'Section', 'SECTION', "Fonction au sein de l'unité"],
    });
    assert.deepEqual(await refused(csv(line(mowgli, 'meute', 'Scout', { Branche: 'Scouts marins' }))), {
      error: 'desk_unknown_branch',
      values: ['Scouts marins'],
    });
    assert.deepEqual(await refused(csv(line(mowgli, 'meute'), line({ ...kaa, Tiers: '' }, 'meute'))), {
      error: 'desk_invalid_rows',
      lines: [3],
    });
    assert.deepEqual(await sections(), []);
  });

  test('an administrator links a member to an account, one account per member, and the account’s deletion unlinks it', async () => {
    const { call, register, admin, importDesk, sections, people } = await start();
    const code = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const bagheera = (await register({ email: 'bagheera@example.be', name: 'Bagheera', inviteCode: code })).data.user;
    await importDesk(csv(line(baloo, 'meute', 'Animateur'), line(raksha, 'meute', 'Animateur')), true);
    const meute = (await sections())[0].id;
    const [b, r] = await people(meute);

    const link = (personId, userId) => call(`/api/admin/people/${personId}`, { method: 'PATCH', token: admin, body: { userId } });
    assert.equal((await link(b.id, bagheera.id)).status, 200);
    assert.deepEqual((await people(meute))[0].user, { id: bagheera.id, name: 'Bagheera' });
    const users = (await call('/api/admin/users', { token: admin })).data.users;
    assert.equal(users.find((u) => u.id === bagheera.id).personId, b.id);

    const twice = await link(r.id, bagheera.id);
    assert.deepEqual([twice.status, twice.data.error], [409, 'user_already_linked']);

    // An import keeps the link.
    await importDesk(csv(line(baloo, 'meute', 'Animateur'), line(raksha, 'meute', 'Animateur')), true);
    assert.equal((await people(meute))[0].user.id, bagheera.id);

    assert.equal((await link(b.id, null)).status, 200);
    assert.equal((await people(meute))[0].user, null);
    await link(r.id, bagheera.id);
    await call(`/api/admin/users/${bagheera.id}`, { method: 'DELETE', token: admin });
    assert.equal((await people(meute))[1].user, null);
  });
});

test('the sections made before the Desk import stay, with their ids and branches', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 2);
  db.prepare("INSERT INTO sections (name, branch, created_at) VALUES ('Clan', 'route', 1)").run();
  migrate(db);
  assert.deepEqual({ ...db.prepare('SELECT id, name, branch, desk_code FROM sections').get() }, { id: 1, name: 'Clan', branch: 'route', desk_code: null });
});

test('the sections imported before Desk’s name was kept apart take their name as Desk’s, except the unit staff', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 3);
  const add = db.prepare('INSERT INTO sections (name, branch, desk_code, created_at) VALUES (?, ?, ?, 1)');
  add.run('MEUTE FLEUR ROUGE', 'louveteaux', 'BH099L1');
  add.run('Staff d’unité', 'staff', 'BH099');
  add.run('Clan', 'route', null);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT name, desk_name FROM sections ORDER BY id').all().map((s) => [s.name, s.desk_name]), [
    ['MEUTE FLEUR ROUGE', 'MEUTE FLEUR ROUGE'],
    ['Staff d’unité', null],
    ['Clan', null],
  ]);
});
