import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { DatabaseSync } from 'node:sqlite';
import { openDb, migrate } from '../server/db.js';
import { createApp } from '../server/app.js';
import { line, csv, contact, mowgli, baloo, kaa, raksha, hathi } from './desk-file.js';
import { startUnit, UNIT } from './unit.js';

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
  const year = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2026 } })).data;
  const importDesk = (csv, apply, encoding = 'utf8', yearId = year.id) =>
    call('/api/members/desk-import', { method: 'POST', token: admin, body: { file: Buffer.from(csv, encoding).toString('base64'), yearId, apply } });
  const sections = async () => (await call('/api/members', { token: admin })).data.sections;
  const people = async (sectionId) => (await call(`/api/members/sections/${sectionId}`, { token: admin })).data.people;
  return { db, call, register, admin, year, importDesk, sections, people };
}


describe('Desk import', () => {
  test('a preview says what the import would do, each member with their totem, and changes nothing', async () => {
    const { importDesk, sections } = await start();
    const preview = await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'meute', 'Animateur responsable')), false);
    assert.equal(preview.status, 200);
    // By surname: Jungle, then Ours.
    assert.deepEqual(preview.data, {
      people: 2,
      comparedTo: null,
      arriving: [
        { firstName: 'Mowgli', lastName: 'Jungle', totem: null, cubTotem: null, sections: ['MEUTE FLEUR ROUGE'] },
        { firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', cubTotem: 'Akela', sections: ['MEUTE FLEUR ROUGE'] },
      ],
      moving: [],
      leaving: [],
      delegates: [],
      sections: [
        {
          name: 'MEUTE FLEUR ROUGE',
          branch: 'louveteaux',
          members: 2,
          state: 'created',
          people: [
            { firstName: 'Mowgli', lastName: 'Jungle', totem: null, cubTotem: null, functions: ['Scout'], patrol: null },
            { firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', cubTotem: 'Akela', functions: ['Animateur responsable'], patrol: null },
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
      // Desk lists a second address as another contact under the member's own name: their own
      // coordinates are their main contact's.
      line(baloo, 'meute', 'Animateur responsable', { 'Type de contact': 'Autre', "Type d'adresse": 'Adresse secondaire', Rue: 'Rue du Camp', Numéro: '1', EMail: 'camp@example.be' }),
      line(baloo, 'meute', 'Animateur responsable'),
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
      address: { street: 'Rue des Loups', number: '2', box: null, postalCode: '1080', city: 'Molenbeek-Saint-Jean' },
      totem: 'Ours brun',
      user: null,
      contacts: [{ kind: 'Autre', lastName: 'Ours', firstName: 'Baloo', email: 'camp@example.be', phone: null, mobile: null }],
      family: [],
      cubTotem: { name: 'Akela', fixed: true },
      functions: ['Animateur responsable'],
      patrol: null,
      leadsPatrol: false,
      sectionYear: null,
      treasurer: false,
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

    const preview = await importDesk(csv(line({ ...mowgli, 'Membre : Nom': 'Jungle-Loup' }, 'meute'), line(kaa, 'troupe'), line(hathi, 'meute')), false);
    assert.deepEqual(preview.data, {
      people: 3,
      comparedTo: 2026,
      arriving: [{ firstName: 'Hathi', lastName: 'Éléphant', totem: null, cubTotem: null, sections: ['Meute Fleur Rouge'] }],
      moving: [],
      // With the sections they leave, under the names given here.
      leaving: [{ firstName: 'Raksha', lastName: 'Louve', totem: 'Louve grise', cubTotem: null, sections: ['Meute Fleur Rouge'] }],
      delegates: [],
      sections: [
        {
          name: 'Meute Fleur Rouge',
          branch: 'louveteaux',
          members: 2,
          state: 'kept',
          people: [
            { firstName: 'Hathi', lastName: 'Éléphant', totem: null, cubTotem: null, functions: ['Scout'], patrol: null },
            { firstName: 'Mowgli', lastName: 'Jungle-Loup', totem: null, cubTotem: null, functions: ['Scout'], patrol: null },
          ],
        },
        {
          name: 'La Troupe Rangers',
          branch: 'eclaireurs',
          members: 1,
          state: 'kept',
          people: [{ firstName: 'Kaa', lastName: 'Python', totem: null, cubTotem: null, functions: ['Scout'], patrol: null }],
        },
      ],
    });
    await importDesk(csv(line({ ...mowgli, 'Membre : Nom': 'Jungle-Loup' }, 'meute'), line(kaa, 'troupe'), line(hathi, 'meute')), true);

    const list = await sections();
    // The name given here stays; Desk's own stays beside it, read-only, with its code.
    assert.deepEqual(list.map((s) => [s.id, s.name, s.deskName, s.deskCode, s.members]), [
      [meute.id, 'Meute Fleur Rouge', 'MEUTE FLEUR ROUGE', 'BH099L1', 2],
      [made.id, 'La Troupe Rangers', 'LA TROUPE RANGERS', 'BH099E1', 1],
    ]);
    assert.deepEqual((await people(meute.id)).map((p) => `${p.firstName} ${p.lastName}`), ['Hathi Éléphant', 'Mowgli Jungle-Loup']);

    const { lastDeskImport } = (await call('/api/members', { token: admin })).data;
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

  test('a délégué and a suppléant délégué are animateurs of their section given a role, not members of the unit staff: each listed once, with their sections', async () => {
    const { call, admin, importDesk, sections, people } = await start();
    const file = csv(
      line(mowgli, 'meute'),
      line(baloo, 'meute', 'Animateur responsable'),
      line(baloo, 'unit', 'Délégué', { 'Fonction principale': 'false' }),
      line(kaa, 'troupe', 'Animateur'),
      line(kaa, 'unit', 'Suppléant délégué', { 'Fonction principale': 'false' }),
      line(hathi, 'unit', "Animateur d'unité"),
    );
    const preview = await importDesk(file, false);
    assert.deepEqual(preview.data.delegates, [
      { firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', functions: ['Délégué'] },
      { firstName: 'Kaa', lastName: 'Python', totem: null, functions: ['Suppléant délégué'] },
    ]);
    assert.deepEqual(preview.data.sections.map((s) => [s.name, s.members, s.people.map((p) => p.firstName)]), [
      ['MEUTE FLEUR ROUGE', 2, ['Mowgli', 'Baloo']],
      ['LA TROUPE RANGERS', 1, ['Kaa']],
      ['Staff d’unité', 1, ['Hathi']],
    ]);
    await importDesk(file, true);

    const list = await sections();
    assert.deepEqual(list.map((s) => [s.name, s.members]), [
      ['MEUTE FLEUR ROUGE', 2],
      ['LA TROUPE RANGERS', 1],
      ['Staff d’unité', 1],
    ]);
    assert.deepEqual((await people(list[2].id)).map((p) => p.firstName), ['Hathi']);
    const baloos = (await people(list[0].id)).find((p) => p.firstName === 'Baloo');

    const delegates = (await call('/api/members/delegates', { token: admin })).data.delegates;
    assert.deepEqual(delegates.map((d) => [d.id, d.firstName, d.functions, d.sections]), [
      [baloos.id, 'Baloo', ['Délégué'], ['MEUTE FLEUR ROUGE']],
      [delegates[1].id, 'Kaa', ['Suppléant délégué'], ['LA TROUPE RANGERS']],
    ]);
    assert.deepEqual(delegates[0].totem, 'Ours brun');

    // Once Desk no longer gives Kaa the role, Kaa is no longer listed.
    await importDesk(csv(line(baloo, 'meute', 'Animateur responsable'), line(baloo, 'unit', 'Délégué'), line(kaa, 'troupe', 'Animateur')), true);
    assert.deepEqual((await call('/api/members/delegates', { token: admin })).data.delegates.map((d) => d.firstName), ['Baloo']);
  });

  test('a member’s card lists the contacts Desk gives them beside themself, a father, a mother or another, each once whatever functions the member holds; a new import replaces them', async () => {
    const { call, admin, importDesk, sections, people } = await start();
    const father = contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be', GSM: '+32470123456' });
    // Desk has some contacts without a first name.
    const mother = contact('Mère', 'Louve', '', { 'Téléphone 1': '024123456' });
    const friend = contact('Autre', 'Panthère', 'Bagheera', { EMail: 'bagheera@example.be' });
    await importDesk(
      csv(
        line(mowgli, 'meute'),
        line(mowgli, 'meute', 'Scout', father),
        line(mowgli, 'meute', 'Scout', mother),
        // Each function has a line for each contact.
        line(baloo, 'meute', 'Animateur responsable'),
        line(baloo, 'meute', 'Animateur responsable', friend),
        line(baloo, 'unit', 'Délégué', { 'Fonction principale': 'false' }),
        line(baloo, 'unit', 'Délégué', { 'Fonction principale': 'false', ...friend }),
      ),
      true,
    );
    const [meute] = await sections();
    const [m, b] = await people(meute.id);
    assert.equal(m.email, 'mowgli@example.be');
    assert.deepEqual(m.contacts, [
      { kind: 'Père', lastName: 'Jungle', firstName: 'Shere', email: 'shere@example.be', phone: null, mobile: '+32470123456' },
      { kind: 'Mère', lastName: 'Louve', firstName: null, email: null, phone: '024123456', mobile: null },
    ]);
    const baloos = [{ kind: 'Autre', lastName: 'Panthère', firstName: 'Bagheera', email: 'bagheera@example.be', phone: null, mobile: null }];
    assert.deepEqual(b.contacts, baloos);
    assert.deepEqual((await call('/api/members/delegates', { token: admin })).data.delegates[0].contacts, baloos);

    await importDesk(csv(line(mowgli, 'meute'), line(mowgli, 'meute', 'Scout', { ...mother, 'Contact : Prénom': 'Raksha' })), true);
    assert.deepEqual((await people(meute.id))[0].contacts, [
      { kind: 'Mère', lastName: 'Louve', firstName: 'Raksha', email: null, phone: '024123456', mobile: null },
    ]);
  });

  test('members who share an e-mail address, a phone number or an address, their own or a contact’s, are one family, with those who share one with them in turn: a member’s card lists the others, with their totem, their louveteau totem in a meute’s staff, and their sections', async () => {
    const { call, admin, importDesk, sections, people } = await start();
    await importDesk(
      csv(
        line(mowgli, 'meute'),
        line(mowgli, 'meute', 'Scout', contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be', GSM: '+32 470 12 34 56' })),
        // The father's number, typed otherwise.
        line(kaa, 'troupe'),
        line(kaa, 'troupe', 'Scout', contact('Mère', 'Python', 'Nag', { 'Téléphone 1': '0470/12.34.56' })),
        // At Kaa's address, typed otherwise: of Mowgli's family through Kaa.
        line(raksha, 'meute', 'Animateur', { Totem: 'Louve grise', Rue: 'RUE  DES LOUPS', Numéro: kaa['ID Membre'].slice(-1) }),
        line(baloo, 'meute', 'Animateur responsable', { EMail: 'Shere@Example.be' }),
        line(baloo, 'unit', "Equipier d'unité", { EMail: 'Shere@Example.be', 'Fonction principale': 'false' }),
        line(hathi, 'meute'),
      ),
      true,
    );
    const [meute, troupe] = await sections();
    const inSection = async (section, firstName) => (await people(section.id)).find((p) => p.firstName === firstName);
    const family = async (section, firstName) => (await inSection(section, firstName)).family;
    const id = async (section, firstName) => (await inSection(section, firstName)).id;
    await call(`/api/admin/people/${await id(meute, 'Raksha')}`, { method: 'PATCH', token: admin, body: { cubTotem: 'Chil' } });
    const others = [
      { id: await id(meute, 'Raksha'), firstName: 'Raksha', lastName: 'Louve', totem: 'Louve grise', cubTotem: 'Chil', sections: ['MEUTE FLEUR ROUGE'] },
      { id: await id(meute, 'Baloo'), firstName: 'Baloo', lastName: 'Ours', totem: 'Ours brun', cubTotem: 'Akela', sections: ['MEUTE FLEUR ROUGE', 'Staff d’unité'] },
      { id: await id(troupe, 'Kaa'), firstName: 'Kaa', lastName: 'Python', totem: null, cubTotem: null, sections: ['LA TROUPE RANGERS'] },
    ];
    assert.deepEqual(await family(meute, 'Mowgli'), others);
    const registry = (await call('/api/members', { token: admin })).data.people;
    assert.deepEqual(registry.find((p) => p.firstName === 'Mowgli').family, others);
    assert.deepEqual((await family(troupe, 'Kaa')).map((f) => f.firstName), ['Mowgli', 'Raksha', 'Baloo']);
    assert.deepEqual(await family(meute, 'Hathi'), []);

    // Each import works the families out again.
    await importDesk(csv(line(mowgli, 'meute'), line(raksha, 'meute', 'Animateur'), line(hathi, 'meute', 'Scout', { EMail: 'MOWGLI@example.be' })), true);
    assert.deepEqual(await family(meute, 'Mowgli'), [{ id: await id(meute, 'Hathi'), firstName: 'Hathi', lastName: 'Éléphant', totem: null, cubTotem: null, sections: ['MEUTE FLEUR ROUGE'] }]);
    assert.deepEqual(await family(meute, 'Raksha'), []);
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
    const page = (await call(`/api/members/sections/${meute.id}`, { token: admin })).data.section;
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
    assert.deepEqual(await refused('ID Membre,Membre : Nom,Prénom\n1000001,Jungle,Mowgli\n'), {
      error: 'desk_columns_missing',
      columns: ['Type de contact', 'FONCTION', 'Branche', 'Section', 'SECTION', "Fonction au sein de l'unité"],
    });
    // Desk's « Export des membres », which has no contacts.
    const former = "Tiers,Nom,Prenom,Email Tiers,Fonction au sein de l'unité,FONCTION,Branche,SECTION,Section\n" +
      '1000001,Jungle,Mowgli,mowgli@example.be,BH099-SCOUTS DU METTEWIE,Scout,Louveteaux,MEUTE FLEUR ROUGE,BH099L1\n';
    assert.deepEqual(await refused(former), {
      error: 'desk_columns_missing',
      columns: ['ID Membre', 'Membre : Nom', 'Membre : Prénom', 'Type de contact'],
    });
    assert.deepEqual(await refused(csv(line(mowgli, 'meute', 'Scout', { Branche: 'Scouts marins' }))), {
      error: 'desk_unknown_branch',
      values: ['Scouts marins'],
    });
    assert.deepEqual(await refused(csv(line(mowgli, 'meute'), line({ ...kaa, 'ID Membre': '' }, 'meute'))), {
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
    assert.deepEqual((await people(meute))[0].user, { id: bagheera.id, name: 'Bagheera', signsIn: true });
    const users = (await call('/api/admin/users', { token: admin })).data.users;
    const listed = users.find((u) => u.id === bagheera.id);
    assert.deepEqual([listed.personId, listed.personName], [b.id, `${b.firstName} ${b.lastName}`]);

    const twice = await link(r.id, bagheera.id);
    assert.deepEqual([twice.status, twice.data.error], [409, 'user_already_linked']);

    // Every member, with their sections and account, for linking an account from the users' list.
    const all = (await call('/api/admin/people', { token: admin })).data.people;
    assert.deepEqual(all, [
      { id: b.id, firstName: 'Raksha', lastName: 'Louve', email: 'raksha@example.be', totem: null, cubTotem: null, sections: ['MEUTE FLEUR ROUGE'], leader: true, invited: false, user: { id: bagheera.id, name: 'Bagheera', signsIn: true } },
      { id: r.id, firstName: 'Baloo', lastName: 'Ours', email: 'baloo@example.be', totem: 'Ours brun', cubTotem: null, sections: ['MEUTE FLEUR ROUGE'], leader: true, invited: false, user: null },
    ]);

    // An import keeps the link.
    await importDesk(csv(line(baloo, 'meute', 'Animateur'), line(raksha, 'meute', 'Animateur')), true);
    assert.equal((await people(meute))[0].user.id, bagheera.id);

    assert.equal((await link(b.id, null)).status, 200);
    assert.equal((await people(meute))[0].user, null);
    await link(r.id, bagheera.id);
    await call(`/api/admin/users/${bagheera.id}`, { method: 'DELETE', token: admin });
    assert.equal((await people(meute))[1].user, null);
  });

  test('the users’ list tells who still leads a section, is in the Route or of the unit staff, by the last import', async () => {
    const { call, register, admin, importDesk } = await start();
    const bagheera = { 'ID Membre': '1000006', 'Membre : Nom': 'Panthère', 'Membre : Prénom': 'Bagheera', Totem: 'Panthère noire' };
    const now = (...lines) => importDesk(csv(line(mowgli, 'meute'), ...lines), true);
    await now(
      line(baloo, 'meute', 'Animateur responsable'),
      line(kaa, 'troupe', 'Animateur'),
      line(raksha, 'iama', 'Iama local'),
      line(hathi, 'unit', "Animateur d'unité"),
      line(bagheera, 'clan'),
    );
    for (const p of (await call('/api/admin/people', { token: admin })).data.people) {
      const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
      const { user } = (await register({ email: p.email, name: p.firstName, inviteCode })).data;
      await call(`/api/admin/people/${p.id}`, { method: 'PATCH', token: admin, body: { userId: user.id } });
    }
    const listed = async () =>
      Object.fromEntries((await call('/api/admin/users', { token: admin })).data.users.map((u) => [u.name, u]));
    const active = async () => Object.values(await listed()).filter((u) => u.active).map((u) => u.name);

    // Akela's account is linked to no member; Mowgli is led.
    assert.deepEqual(await active(), ['Bagheera', 'Baloo', 'Hathi', 'Kaa', 'Raksha']);
    const { Akela, Baloo, Bagheera } = await listed();
    assert.deepEqual([Akela.sections, Akela.totem, Akela.cubTotem], [[], null, null]);
    assert.deepEqual([Baloo.sections, Baloo.totem, Baloo.cubTotem], [['MEUTE FLEUR ROUGE'], 'Ours brun', 'Akela']);
    assert.deepEqual([Bagheera.sections, Bagheera.totem], [['CLAN DES CIMES'], 'Panthère noire']);

    // Kaa has left the unit, Hathi is only the troupe's délégué.
    await now(line(baloo, 'meute', 'Animateur'), line(raksha, 'iama', 'Iama local'), line(bagheera, 'clan'), line(hathi, 'unit', 'Délégué'));
    assert.deepEqual(await active(), ['Bagheera', 'Baloo', 'Raksha']);
    assert.equal((await listed()).Kaa.personId, null);
    const { deskImportedAt } = (await call('/api/admin/users', { token: admin })).data;
    assert.equal(deskImportedAt, (await call('/api/members', { token: admin })).data.lastDeskImport.at);
  });

  test('an account is told the branch of its member, for the shirt of its icon: of the oldest age when they are in several sections, the unit staff before the Route and the Route before the others, and none when it is linked to no member', async () => {
    const { call, admin, tokens, importDesk } = await startUnit(servers);
    const branch = async (name) => (await call('/api/me', { token: tokens[name] ?? admin })).data.user.branch;
    const branches = async (...names) => Promise.all(names.map(branch));
    assert.deepEqual(await branches('Mowgli', 'Baloo', 'Kaa', 'Hathi', 'Akela'), ['louveteaux', 'louveteaux', 'eclaireurs', 'staff', null]);

    const also = { 'Fonction principale': 'false' };
    await importDesk(
      csv(...UNIT, line(raksha, 'troupe', 'Animateur', also), line(baloo, 'iama', 'Iama local', also), line(kaa, 'clan', 'Animateur', also), line(hathi, 'clan', 'Animateur', also)),
    );
    assert.deepEqual(await branches('Raksha', 'Baloo', 'Kaa', 'Hathi'), ['eclaireurs', 'iama', 'route', 'staff']);
  });

  test('an account is told the totem Desk gives its member, for the greeting of the home page: not the louveteau totem, and none without one or when it is linked to no member', async () => {
    const { call, admin, tokens } = await startUnit(servers);
    const totem = async (token) => (await call('/api/me', { token })).data.user.totem;
    assert.deepEqual([await totem(tokens.Baloo), await totem(tokens.Mowgli), await totem(admin)], ['Ours brun', null, null]);
  });

  test('an account is told the day and the month its member was born, for the home page to dress for their birthday: not the year, and nothing when it is linked to no member', async () => {
    const { call, admin, tokens } = await startUnit(servers);
    const birthday = async (token) => (await call('/api/me', { token })).data.user.birthday;
    assert.deepEqual([await birthday(tokens.Baloo), await birthday(tokens.Mowgli), await birthday(admin)], ['05-06', '03-04', null]);
  });

  test('an animateur invited by name has the account they open with the code linked to them, and is invited once', async () => {
    const { call, register, admin, importDesk, sections, people } = await start();
    await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'meute', 'Animateur'), line(kaa, 'meute', 'Animateur')), true);
    const meute = (await sections())[0].id;
    const byName = async () => Object.fromEntries((await people(meute)).map((p) => [p.firstName, p]));
    const { Mowgli, Baloo, Kaa } = await byName();
    const invite = (personId) => call('/api/admin/invites', { method: 'POST', token: admin, body: { personId } });

    const scout = await invite(Mowgli.id);
    assert.deepEqual([scout.status, scout.data.error], [400, 'invite_not_a_leader']);
    const first = await invite(Baloo.id);
    assert.equal(first.status, 201);
    assert.deepEqual((await invite(Baloo.id)).data, first.data);
    const listed = (await call('/api/admin/people', { token: admin })).data.people.find((p) => p.id === Baloo.id);
    assert.deepEqual([listed.leader, listed.invited], [true, true]);
    assert.deepEqual(
      (await call('/api/admin/invites', { token: admin })).data.invites.map((i) => [i.code, i.personName]),
      [[first.data.code, 'Baloo Ours']],
    );

    const made = (await register({ email: 'baloo.ours@example.be', name: 'Baloo', inviteCode: first.data.code })).data;
    assert.deepEqual((await byName()).Baloo.user, { id: made.user.id, name: 'Baloo', signsIn: true });
    assert.equal((await call('/api/compta', { token: made.token })).data.linked, true);
    const again = await invite(Baloo.id);
    assert.deepEqual([again.status, again.data.error], [409, 'person_has_account']);

    // Kaa leaves the unit before using the code.
    const kaas = (await invite(Kaa.id)).data.code;
    await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'meute', 'Animateur')), true);
    const late = await register({ email: 'kaa@example.be', name: 'Kaa', inviteCode: kaas });
    assert.deepEqual([late.status, late.data.error], [400, 'invalid_invite']);
  });
});

describe('the members, a module', () => {
  const meute = { name: 'MEUTE FLEUR ROUGE', branch: 'louveteaux', deskCode: 'BH099L1', deskName: 'MEUTE FLEUR ROUGE', members: 3 };

  test('an animateur reads the members of the section they lead, each with their card, and of no other; a member led, or an account linked to no member, reads none', async () => {
    const { call, admin, sections, tokens } = await startUnit(servers);
    const baloos = (await call('/api/members', { token: tokens.Baloo })).data;
    assert.deepEqual(baloos.sections, [{ id: sections.louveteaux, ...meute }]);
    assert.deepEqual([baloos.delegates, baloos.canImport, baloos.linked], [null, false, true]);
    assert.deepEqual([baloos.lastDeskImport.people, baloos.lastDeskImport.by], [6, 'Akela']);

    const page = await call(`/api/members/sections/${sections.louveteaux}`, { token: tokens.Baloo });
    assert.equal(page.status, 200);
    assert.deepEqual(page.data.people.map((p) => [p.firstName, p.email, p.functions]), [
      ['Mowgli', 'mowgli@example.be', ['Scout']],
      ['Raksha', 'raksha@example.be', ['Animateur']],
      ['Baloo', 'baloo@example.be', ['Animateur responsable']],
    ]);
    for (const path of [`/api/members/sections/${sections.eclaireurs}`, `/api/members/sections/${sections.staff}`, '/api/members/delegates']) {
      assert.equal((await call(path, { token: tokens.Baloo })).status, 403, path);
    }

    const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const stranger = (await call('/api/auth/register', {
      method: 'POST',
      body: { email: 'shere@example.be', name: 'Shere', password: 'correct horse', inviteCode },
    })).data.token;
    for (const [token, linked] of [[tokens.Mowgli, true], [stranger, false]]) {
      const got = (await call('/api/members', { token })).data;
      assert.deepEqual([got.sections, got.delegates, got.canImport, got.linked], [[], null, false, linked]);
      assert.equal((await call(`/api/members/sections/${sections.louveteaux}`, { token })).status, 403);
    }
  });

  test('the unit staff and an administrator, even one linked to no member, read every section and the délégués', async () => {
    const { call, admin, sections, tokens, importDesk } = await startUnit(servers);
    await importDesk(csv(...UNIT, line(baloo, 'unit', 'Délégué')));
    for (const [token, linked] of [[tokens.Hathi, true], [admin, false]]) {
      const got = (await call('/api/members', { token })).data;
      assert.deepEqual(got.sections.map((s) => s.branch), ['louveteaux', 'eclaireurs', 'staff']);
      assert.deepEqual([got.delegates, got.canImport, got.linked], [1, true, linked]);
      for (const id of Object.values(sections)) assert.equal((await call(`/api/members/sections/${id}`, { token })).status, 200);
      const delegates = await call('/api/members/delegates', { token });
      assert.deepEqual(delegates.data.delegates.map((d) => d.firstName), ['Baloo']);
    }
  });

  test('a member searches among the members of the sections they read, each given with their whole card, their louveteau totem and what they are in each of their sections; among no one else', async () => {
    const { call, people, sections: ids, tokens, importDesk, designate } = await startUnit(servers);
    // Baloo is in the unit staff too, and Mowgli has a mother.
    await importDesk(csv(
      ...UNIT,
      line(baloo, 'unit', "Equipier d'unité"),
      line(mowgli, 'meute', 'Scout', contact('Mère', 'Louve', 'Raksha', { GSM: '0470 11 22 33' })),
    ));
    await designate('louveteaux', 'Baloo');
    const found = async (firstName) => (await call('/api/members', { token: tokens[firstName] })).data.people;
    const inMeute = await people('louveteaux');
    const asListed = (firstName, memberships) => {
      const { treasurer, patrol, leadsPatrol, sectionYear, ...card } = inMeute.find((p) => p.firstName === firstName);
      return { ...card, functions: memberships.flatMap((m) => m.functions), sections: memberships.map((m) => m.name), memberships };
    };
    const inThe = (branch, name, functions, treasurer) => ({ sectionId: ids[branch], name, branch, functions, patrol: null, leadsPatrol: false, sectionYear: null, treasurer });
    const [cub, animateur, lead, ...others] = await found('Raksha');
    assert.deepEqual(cub, asListed('Mowgli', [{ ...inThe('louveteaux', 'MEUTE FLEUR ROUGE', ['Scout'], false), sectionYear: { year: 3, byBirth: 3, of: 4 } }]));
    assert.deepEqual(cub.contacts.map((c) => [c.kind, c.firstName, c.mobile]), [['Mère', 'Raksha', '0470 11 22 33']]);
    assert.deepEqual([animateur.firstName, animateur.cubTotem], ['Raksha', { name: null, fixed: false }]);
    assert.deepEqual(lead, asListed('Baloo', [
      inThe('louveteaux', 'MEUTE FLEUR ROUGE', ['Animateur responsable'], true),
      inThe('staff', 'Staff d’unité', ["Equipier d'unité"], false),
    ]));
    assert.deepEqual(lead.cubTotem, { name: 'Akela', fixed: true });
    assert.deepEqual(others, []);

    assert.deepEqual((await found('Hathi')).map((p) => p.firstName), ['Hathi', 'Mowgli', 'Raksha', 'Baloo', 'Bagheera', 'Kaa']);
    assert.deepEqual((await found('Kaa')).map((p) => p.firstName), ['Kaa']);
    assert.deepEqual(await found('Mowgli'), []);
  });

  test('only the unit staff and the administrators import a Desk file, or see what importing it would do', async () => {
    const { call, admin, tokens, year } = await startUnit(servers);
    const withoutKaa = Buffer.from(csv(...UNIT.filter((l) => !l.includes('Python')))).toString('base64');
    const importAs = (token, apply) => call('/api/members/desk-import', { method: 'POST', token, body: { file: withoutKaa, yearId: year.id, apply } });
    for (const token of [tokens.Baloo, tokens.Mowgli]) {
      for (const apply of [false, true]) {
        const refused = await importAs(token, apply);
        assert.deepEqual([refused.status, refused.data.error], [403, 'forbidden']);
      }
    }
    assert.equal((await call('/api/members', { token: admin })).data.lastDeskImport.people, 6);

    const preview = await importAs(tokens.Bagheera, false);
    assert.deepEqual([preview.status, preview.data.leaving.map((p) => p.firstName)], [200, ['Kaa']]);
    const done = await importAs(tokens.Bagheera, true);
    assert.deepEqual([done.status, done.data.people], [200, 5]);
    assert.deepEqual((await call('/api/members', { token: admin })).data.lastDeskImport.by, 'Bagheera');
    assert.equal((await importAs(admin, true)).status, 200);
  });
});

describe('the members by scout year', () => {
  const next = async ({ call, admin }, startYear = 2027) =>
    (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear } })).data;
  const makeCurrent = ({ call, admin }, year) => call(`/api/admin/years/${year.id}/current`, { method: 'POST', token: admin, body: {} });
  const names = (people) => people.map((p) => p.firstName);

  test('a year imported for the first time is compared with the one before it: who arrives, who changes section, who leaves; the year before keeps its members', async () => {
    const s = await start();
    const { call, admin, year, importDesk } = s;
    await importDesk(csv(line(mowgli, 'meute'), line(baloo, 'meute', 'Animateur'), line(kaa, 'meute')), true);
    const later = await next(s);
    const file = csv(line(mowgli, 'troupe'), line(baloo, 'meute', 'Animateur responsable'), line(hathi, 'meute'));
    const preview = (await importDesk(file, false, 'utf8', later.id)).data;
    assert.equal(preview.comparedTo, 2026);
    assert.deepEqual(names(preview.arriving), ['Hathi']);
    // Baloo's function changes, not their section.
    assert.deepEqual(preview.moving, [
      { firstName: 'Mowgli', lastName: 'Jungle', totem: null, cubTotem: null, sections: ['LA TROUPE RANGERS'], from: ['MEUTE FLEUR ROUGE'] },
    ]);
    assert.deepEqual(names(preview.leaving), ['Kaa']);
    await importDesk(file, true, 'utf8', later.id);

    const read = async (yearId) => (await call(`/api/members?yearId=${yearId}`, { token: admin })).data;
    const inSections = (r) => r.people.map((p) => [p.firstName, p.sections, p.functions]);
    const before = await read(year.id);
    assert.deepEqual([before.year, before.years.map((y) => y.startYear), before.lastDeskImport.people], [year, [2027, 2026], 3]);
    assert.deepEqual(inSections(before), [
      ['Mowgli', ['MEUTE FLEUR ROUGE'], ['Scout']],
      ['Baloo', ['MEUTE FLEUR ROUGE'], ['Animateur']],
      ['Kaa', ['MEUTE FLEUR ROUGE'], ['Scout']],
    ]);
    const after = await read(later.id);
    assert.deepEqual(inSections(after), [
      ['Hathi', ['MEUTE FLEUR ROUGE'], ['Scout']],
      ['Mowgli', ['LA TROUPE RANGERS'], ['Scout']],
      ['Baloo', ['MEUTE FLEUR ROUGE'], ['Animateur responsable']],
    ]);
    const [meute] = after.sections;
    const page = async (yearId) => (await call(`/api/members/sections/${meute.id}?yearId=${yearId}`, { token: admin })).data;
    assert.deepEqual([names((await page(year.id)).people), names((await page(later.id)).people)], [['Mowgli', 'Baloo', 'Kaa'], ['Hathi', 'Baloo']]);
    assert.deepEqual(before.people.find((p) => p.firstName === 'Mowgli').id, after.people.find((p) => p.firstName === 'Mowgli').id);
    // Without a year asked for, the current one.
    assert.deepEqual((await call('/api/members', { token: admin })).data.year, year);
    assert.equal((await call('/api/members?yearId=999', { token: admin })).status, 404);
    // Imported again, a year is compared with itself.
    assert.deepEqual((await importDesk(file, false, 'utf8', later.id)).data.comparedTo, 2027);
  });

  test('an import is of one scout year: none, or one that does not exist, is refused', async () => {
    const { call, admin, importDesk } = await start();
    const file = csv(line(mowgli, 'meute'));
    assert.deepEqual((await importDesk(file, true, 'utf8', 999)).data, { error: 'invalid', field: 'yearId' });
    const without = await call('/api/members/desk-import', { method: 'POST', token: admin, body: { file: Buffer.from(file).toString('base64'), apply: true } });
    assert.deepEqual([without.status, without.data], [400, { error: 'invalid', field: 'yearId' }]);
  });

  test('a year before imported late leaves the details, the contacts and the families of a later one as they are', async () => {
    const s = await start();
    const { call, admin, year, importDesk } = s;
    const father = contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be' });
    await importDesk(csv(line(mowgli, 'meute', 'Scout', { EMail: 'new@example.be' }), line(mowgli, 'meute', 'Scout', father), line(kaa, 'meute')), true);
    const before = await next(s, 2025);
    await importDesk(
      csv(line(mowgli, 'meute', 'Scout', { EMail: 'old@example.be', SECTION: 'ANCIENNE MEUTE' }), line(kaa, 'meute', 'Scout', { EMail: 'old@example.be' }), line(raksha, 'meute')),
      true,
      'utf8',
      before.id,
    );
    const card = async (yearId) => (await call(`/api/members?yearId=${yearId}`, { token: admin })).data.people.find((p) => p.firstName === 'Mowgli');
    const [then, now] = [await card(before.id), await card(year.id)];
    for (const m of [then, now]) assert.deepEqual([m.email, m.contacts.map((c) => c.email)], ['new@example.be', ['shere@example.be']]);
    assert.deepEqual([names(then.family), names(now.family)], [['Kaa'], []]);
    assert.equal((await call('/api/members', { token: admin })).data.sections[0].deskName, 'MEUTE FLEUR ROUGE');
  });

  test('what an account may do follows the current year: an animateur who changes section reads the new one, in every year, and one who left the unit reads nothing more', async () => {
    const s = await startUnit(servers);
    const { call, admin, year, importDesk, sections, tokens, designate, compta } = s;
    await designate('louveteaux', 'Raksha');
    const later = await next(s);
    const refused = await makeCurrent(s, later);
    assert.deepEqual([refused.status, refused.data.error], [409, 'scout_year_without_members']);
    // Raksha goes to the troupe, Kaa leaves.
    const file = csv(...UNIT.filter((l) => !l.includes('Louve,') && !l.includes('Python')), line(raksha, 'troupe', 'Animateur'));
    await importDesk(file, later.id);
    const branches = async (firstName) => (await compta(firstName)).sections.map((x) => [x.branch, x.canWrite]);
    assert.deepEqual([await branches('Raksha'), await branches('Kaa')], [[['louveteaux', true]], [['eclaireurs', false]]], 'until the year is current');

    assert.equal((await makeCurrent(s, later)).status, 200);
    assert.deepEqual([await branches('Raksha'), await branches('Kaa')], [[['eclaireurs', false]], []]);
    const read = (who, branch, yearId) => call(`/api/members/sections/${sections[branch]}?yearId=${yearId}`, { token: tokens[who] });
    assert.deepEqual(names((await read('Raksha', 'eclaireurs', year.id)).data.people), ['Kaa']);
    assert.equal((await read('Raksha', 'louveteaux', year.id)).status, 403);
    assert.equal((await read('Kaa', 'eclaireurs', year.id)).status, 403);
    const users = (await call('/api/admin/users', { token: admin })).data.users;
    assert.deepEqual(users.filter((u) => ['Raksha', 'Kaa'].includes(u.name)).map((u) => [u.name, u.sections, u.active]), [
      ['Kaa', [], false],
      ['Raksha', ['LA TROUPE RANGERS'], true],
    ]);

    // Neither the current year nor one with members is deleted.
    const deleted = await call(`/api/admin/years/${year.id}`, { method: 'DELETE', token: admin });
    assert.deepEqual([deleted.status, deleted.data.error], [409, 'scout_year_in_use']);
  });

  test('importing the year to come changes neither the treasurers nor the pending invites of the current one', async () => {
    const s = await startUnit(servers);
    const { call, admin, importDesk, designate, people, compta } = s;
    await designate('louveteaux', 'Raksha');
    const chil = { 'ID Membre': '1000007', 'Membre : Nom': 'Milan', 'Membre : Prénom': 'Chil' };
    await importDesk(csv(...UNIT, line(chil, 'meute', 'Animateur')));
    const personId = (await people('louveteaux')).find((p) => p.firstName === 'Chil').id;
    const invite = (await call('/api/admin/invites', { method: 'POST', token: admin, body: { personId } })).data;
    const later = await next(s);
    await importDesk(csv(...UNIT.filter((l) => !l.includes('Louve,'))), later.id);
    assert.deepEqual((await compta('Raksha')).sections.map((x) => x.canWrite), [true]);
    assert.deepEqual((await call('/api/admin/invites', { token: admin })).data.invites.map((i) => i.code), [invite.code]);
  });
});

test('the members imported before the scout years counted are those of the current one, with their families, their délégués and the last import', () => {
  for (const [years, expected] of [
    ['INSERT INTO scout_years (id, start_year, is_current, created_at) VALUES (1, 2025, 0, 0), (2, 2026, 1, 0)', 2026],
    // Without any, the year the import falls in: 1 June 2026.
    ['', 2025],
  ]) {
    const db = new DatabaseSync(':memory:');
    db.exec('PRAGMA foreign_keys = ON');
    migrate(db, 54);
    db.exec(`${years};
      INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 1);
      INSERT INTO people (id, desk_id, last_name, first_name, family) VALUES (1, '1', 'Jungle', 'Mowgli', '1'), (2, '2', 'Ours', 'Baloo', '1');
      INSERT INTO memberships (person_id, section_id, function) VALUES (1, 1, 'Scout'), (2, 1, 'Animateur');
      INSERT INTO delegates (person_id, function) VALUES (2, 'Délégué');
      INSERT INTO contacts (person_id, kind) VALUES (1, 'Père');
      INSERT INTO treasurers (person_id, section_id) VALUES (2, 1);
      INSERT INTO desk_imports (imported_at, people) VALUES (${Date.UTC(2026, 5, 1)}, 2);`);
    migrate(db);
    const rows = (sql) => db.prepare(sql).all().map((r) => Object.values(r));
    const Y = 'JOIN scout_years y ON y.id = t.scout_year_id';
    assert.deepEqual(rows(`SELECT y.start_year, t.person_id, t.family FROM registrations t ${Y}`), [[expected, 1, '1'], [expected, 2, '1']]);
    assert.deepEqual(rows(`SELECT y.start_year, t.person_id, t.function FROM memberships t ${Y}`), [[expected, 1, 'Scout'], [expected, 2, 'Animateur']]);
    assert.deepEqual(rows(`SELECT y.start_year, t.person_id FROM delegates t ${Y}`), [[expected, 2]]);
    assert.deepEqual(rows(`SELECT y.start_year, t.people FROM desk_imports t ${Y}`), [[expected, 2]]);
    assert.deepEqual([rows('SELECT person_id FROM treasurers'), rows('SELECT person_id FROM contacts')], [[[2]], [[1]]]);
  }
});

test('the sections made before the Desk import stay, with their ids and branches', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 2);
  db.prepare("INSERT INTO sections (name, branch, created_at) VALUES ('Clan', 'route', 1)").run();
  migrate(db);
  assert.deepEqual({ ...db.prepare('SELECT id, name, branch, desk_code FROM sections').get() }, { id: 1, name: 'Clan', branch: 'route', desk_code: null });
});

test('the délégués imported into the unit staff before leave it for their role, the rest of the unit staff staying', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 8);
  db.prepare("INSERT INTO sections (id, name, branch, desk_code, created_at) VALUES (1, 'Staff d’unité', 'staff', 'BH099', 1)").run();
  const person = db.prepare("INSERT INTO people (id, desk_id, last_name, first_name) VALUES (?, ?, ?, 'X')");
  const member = db.prepare('INSERT INTO memberships (person_id, section_id, function) VALUES (?, 1, ?)');
  for (const [id, fn] of [[1, 'Délégué'], [2, 'Suppléant délégué'], [3, "Animateur d'unité"]]) {
    person.run(id, String(id), fn);
    member.run(id, fn);
  }
  migrate(db);
  assert.deepEqual(db.prepare('SELECT person_id, function FROM memberships').all().map((m) => [m.person_id, m.function]), [[3, "Animateur d'unité"]]);
  assert.deepEqual(db.prepare('SELECT person_id, function FROM delegates ORDER BY person_id').all().map((d) => [d.person_id, d.function]), [
    [1, 'Délégué'],
    [2, 'Suppléant délégué'],
  ]);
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

describe('sizaines and patrouilles', () => {
  const patrol = (name) => ({ 'Sizaine/Patrouillle': name });
  const ikki = { 'ID Membre': '1000007', 'Membre : Nom': 'Porc-épic', 'Membre : Prénom': 'Ikki' };
  /** The unit with a second cub, Ikki; [desk] gives the cubs' sizaines at an import. */
  async function withCubs() {
    const s = await startUnit(servers);
    const { call, tokens, sections, year } = s;
    const desk = (mowglis, ikkis) => s.importDesk(csv(line(mowgli, 'meute', 'Scout', patrol(mowglis)), line(ikki, 'meute', 'Scout', patrol(ikkis)), ...UNIT.slice(1)));
    const read = async (who = 'Baloo') => (await call(`/api/members/sections/${sections.louveteaux}`, { token: tokens[who] })).data.people;
    /** « Mowgli Bruns » for each cub. */
    const sizaines = async () => (await read()).filter((p) => p.functions.includes('Scout')).map((p) => `${p.firstName} ${p.patrol}`);
    const ids = async (...names) => (await read()).filter((p) => names.includes(p.firstName)).map((p) => p.id);
    /** Of the cubs, those who lead their sizaine. */
    const sizeniers = async () => (await read()).filter((p) => p.leadsPatrol).map((p) => p.firstName);
    const define = async (name, names, { from = null, who = 'Baloo', section = sections.louveteaux, leaders = [] } = {}) =>
      call(`/api/members/sections/${section}/patrols`, { method: 'PATCH', token: who === 'Akela' ? s.admin : tokens[who], body: { yearId: year.id, from, name, personIds: await ids(...names), leaderIds: await ids(...leaders) } });
    return { ...s, desk, read, sizaines, sizeniers, ids, define };
  }

  test('an import gives each cub and each scout the one Desk has for them, shown before it is applied and wherever they are listed; an animateur has none', async () => {
    const { desk, sizaines, read, call, admin, importDesk, sections, tokens } = await withCubs();
    const preview = (await importDesk(csv(line(mowgli, 'meute', 'Scout', patrol('Bruns')), ...UNIT.slice(1)))).data;
    assert.deepEqual(
      preview.sections.find((s) => s.branch === 'louveteaux').people.map((p) => [p.firstName, p.patrol]),
      [['Mowgli', 'Bruns'], ['Raksha', null], ['Baloo', null]],
    );
    await desk('Bruns', '');
    assert.deepEqual(await sizaines(), ['Mowgli Bruns', 'Ikki null']);
    assert.equal((await read()).find((p) => p.firstName === 'Baloo').patrol, null);
    const registry = (await call('/api/members', { token: admin })).data.people.find((p) => p.firstName === 'Mowgli');
    assert.equal(registry.memberships[0].patrol, 'Bruns');

    const camp = (await call('/api/camps', { method: 'POST', token: tokens.Baloo, body: { name: 'Camp', place: '', address: '', fromDay: '2027-07-01', toDay: '2027-07-02', sectionIds: [sections.louveteaux] } })).data.id;
    const members = (await call(`/api/camps/${camp}/members`, { token: tokens.Baloo })).data.members;
    assert.deepEqual(members.filter((m) => !m.leader).map((m) => [m.name, m.patrol]), [['Ikki Porc-épic', null], ['Mowgli Jungle', 'Bruns']]);
  });

  test('the animateurs of the section, the unit staff and the administrators define one of its animés, rename it, move an animé to another and dissolve it; nobody else does', async () => {
    const { define, sizaines, ids, call, tokens, year, sections } = await withCubs();
    assert.equal((await define('Bruns', ['Mowgli'])).status, 200);
    assert.deepEqual(await sizaines(), ['Mowgli Bruns']);
    assert.equal((await define('Gris', ['Mowgli'], { from: 'Bruns', who: 'Hathi' })).status, 200);
    assert.deepEqual(await sizaines(), ['Mowgli Gris']);
    assert.equal((await define('Gris', [], { from: 'Gris', who: 'Akela' })).status, 200);
    assert.deepEqual(await sizaines(), ['Mowgli null']);

    for (const who of ['Kaa', 'Mowgli']) assert.equal((await define('Bruns', ['Mowgli'], { who })).status, 403, who);
    assert.equal((await define('Bruns', [], { who: 'Hathi', section: sections.staff })).status, 404);
    const refused = await define('Bruns', ['Baloo']);
    assert.deepEqual([refused.status, refused.data.field], [400, 'personIds']);
    assert.equal((await define(' ', ['Mowgli'])).data.field, 'name');
    const elsewhere = await call(`/api/members/sections/${sections.eclaireurs}/patrols`, { method: 'PATCH', token: tokens.Kaa, body: { yearId: year.id, from: null, name: 'Aigles', personIds: await ids('Mowgli'), leaderIds: [] } });
    assert.equal(elsewhere.data.field, 'personIds');
  });

  test('from the member’s page, an animé is put in one of the section, in a new one or in none, the others staying where they are', async () => {
    const { desk, sizaines, ids, call, tokens, year, sections } = await withCubs();
    await desk('Bruns', 'Gris');
    const [mowgliId] = await ids('Mowgli');
    const put = (patrol, { who = 'Baloo', id = mowgliId } = {}) =>
      call(`/api/members/sections/${sections.louveteaux}/people/${id}/patrol`, { method: 'PATCH', token: tokens[who], body: { yearId: year.id, patrol, leads: false } });
    assert.equal((await put('gris')).status, 200);
    assert.deepEqual(await sizaines(), ['Mowgli Gris', 'Ikki Gris'], 'typed otherwise, it is the same one');
    await put('Blancs', { who: 'Hathi' });
    assert.deepEqual(await sizaines(), ['Mowgli Blancs', 'Ikki Gris']);
    await put(null);
    assert.deepEqual(await sizaines(), ['Mowgli null', 'Ikki Gris']);
    await desk('Bruns', 'Gris');
    assert.deepEqual(await sizaines(), ['Mowgli null', 'Ikki Gris'], 'kept by the next import');

    for (const who of ['Kaa', 'Mowgli']) assert.equal((await put('Gris', { who })).status, 403, who);
    assert.equal((await put('Gris', { id: (await ids('Baloo'))[0] })).status, 404);
    assert.equal((await put(' ')).data.field, 'patrol');
  });

  test('two of a section do not have the same name; an animé put in one leaves the other', async () => {
    const { desk, define, sizaines } = await withCubs();
    await desk('Bruns', 'Gris');
    assert.equal((await define('BRUNS', ['Ikki'])).data.error, 'patrol_name_taken');
    assert.equal((await define('bruns', ['Ikki'], { from: 'Gris' })).data.error, 'patrol_name_taken');
    assert.equal((await define('Bruns', ['Mowgli', 'Ikki'], { from: 'Bruns' })).status, 200);
    assert.deepEqual(await sizaines(), ['Mowgli Bruns', 'Ikki Bruns']);
  });

  test('the next import keeps what was defined in the app, until Desk itself changes; emptied there, Desk takes away its own alone', async () => {
    const { desk, define, sizaines } = await withCubs();
    await desk('Bruns', '');
    await define('Gris', ['Mowgli', 'Ikki']);
    await desk('Bruns', '');
    assert.deepEqual(await sizaines(), ['Mowgli Gris', 'Ikki Gris'], 'Desk says the same as before');
    await desk('Blancs', '');
    assert.deepEqual(await sizaines(), ['Mowgli Blancs', 'Ikki Gris'], 'Desk moved Mowgli');
    await desk('', '');
    assert.deepEqual(await sizaines(), ['Mowgli null', 'Ikki Gris'], 'Desk emptied its own');

    // Dissolved in the app, one of Desk's does not come back by itself.
    await desk('Noirs', '');
    await define('Noirs', [], { from: 'Noirs' });
    await desk('Noirs', '');
    assert.deepEqual(await sizaines(), ['Mowgli null', 'Ikki Gris']);
  });

  test('one has a sizenier, several or none, chosen among its animés; whoever leaves it leads it no more', async () => {
    const { desk, define, sizeniers, ids, call, admin, tokens, year, sections } = await withCubs();
    await desk('', '');
    assert.equal((await define('Bruns', ['Mowgli', 'Ikki'], { leaders: ['Mowgli', 'Ikki'] })).status, 200);
    assert.deepEqual(await sizeniers(), ['Mowgli', 'Ikki']);
    const registry = (await call('/api/members', { token: admin })).data.people;
    assert.deepEqual(registry.filter((p) => p.memberships.some((m) => m.leadsPatrol)).map((p) => p.firstName), ['Mowgli', 'Ikki']);

    await define('Loups bruns', ['Mowgli', 'Ikki'], { from: 'Bruns', leaders: ['Ikki'] });
    assert.deepEqual(await sizeniers(), ['Ikki']);
    const refused = await define('Loups bruns', ['Mowgli'], { from: 'Loups bruns', leaders: ['Ikki'] });
    assert.deepEqual([refused.status, refused.data.field], [400, 'leaderIds']);
    await define('Loups bruns', ['Mowgli'], { from: 'Loups bruns' });
    await define('Gris', ['Ikki']);
    assert.deepEqual(await sizeniers(), []);

    const [mowgliId] = await ids('Mowgli');
    const put = (patrol, leads) =>
      call(`/api/members/sections/${sections.louveteaux}/people/${mowgliId}/patrol`, { method: 'PATCH', token: tokens.Baloo, body: { yearId: year.id, patrol, leads } });
    assert.equal((await put('Gris', true)).status, 200);
    assert.deepEqual(await sizeniers(), ['Mowgli']);
    assert.equal((await put(null, true)).data.field, 'leads');
    await put(null, false);
    assert.deepEqual(await sizeniers(), []);
  });

  test('the next import keeps the sizeniers, but for one Desk moves to another sizaine', async () => {
    const { desk, define, sizaines, sizeniers } = await withCubs();
    await desk('Bruns', 'Gris');
    await define('Bruns', ['Mowgli'], { from: 'Bruns', leaders: ['Mowgli'] });
    await define('Gris', ['Ikki'], { from: 'Gris', leaders: ['Ikki'] });
    await desk('Bruns', 'Gris');
    assert.deepEqual(await sizeniers(), ['Mowgli', 'Ikki']);
    await desk('Gris', 'Gris');
    assert.deepEqual(await sizaines(), ['Mowgli Gris', 'Ikki Gris']);
    assert.deepEqual(await sizeniers(), ['Ikki']);
  });
});

describe('the year an animé is in, in their section', () => {
  const born = (id, firstName, birthDate) => ({ 'ID Membre': id, 'Membre : Nom': 'Test', 'Membre : Prénom': firstName, 'Date de naissance': birthDate });
  const poste = { Branche: 'Pionniers', SECTION: 'POSTE', Section: 'BH099P1' };
  const ribambelle = { Branche: 'Baladins', SECTION: 'RIBAMBELLE', Section: 'BH099B1' };

  /** The unit with [lines] more; [years]: « Mowgli 3 » for each animé of a section, as its page and the registry both give it. */
  async function withAnimes(...lines) {
    const s = await startUnit(servers);
    const file = csv(...UNIT, ...lines);
    await s.importDesk(file);
    const registry = async (yearId = s.year.id) => (await s.call(`/api/members?yearId=${yearId}`, { token: s.admin })).data;
    const { sections: listed } = await registry();
    const sections = Object.fromEntries(listed.map((x) => [x.branch, x.id]));
    const read = async (branch, yearId = s.year.id) =>
      (await s.call(`/api/members/sections/${sections[branch]}?yearId=${yearId}`, { token: s.admin })).data.people;
    const years = async (branch, yearId = s.year.id) => {
      const { people } = await registry(yearId);
      return (await read(branch, yearId)).filter((p) => p.functions.includes('Scout')).map((p) => {
        const { memberships } = people.find((x) => x.id === p.id);
        assert.deepEqual(memberships.find((m) => m.sectionId === sections[branch]).sectionYear, p.sectionYear);
        return `${p.firstName} ${p.sectionYear?.year}`;
      });
    };
    const put = async (firstName, sectionYear, { who = 'Baloo', branch = 'louveteaux', yearId = s.year.id } = {}) => {
      const { id } = (await read(branch)).find((p) => p.firstName === firstName);
      return s.call(`/api/members/sections/${sections[branch]}/people/${id}/section-year`, {
        method: 'PATCH', token: who === 'Akela' ? s.admin : s.tokens[who], body: { yearId, sectionYear },
      });
    };
    return { ...s, file, read, years, put };
  }

  test('depends on their birth year: two years as a baladin, four as a louveteau, four as an éclaireur and two as a pionnier; none is given outside these ages or without a birth date, nor to an animateur', async () => {
    const { years, read } = await withAnimes(
      line(born('2000001', 'A', '2020-12-31'), 'meute', 'Scout', ribambelle),
      line(born('2000002', 'B', '2019-01-01'), 'meute', 'Scout', ribambelle),
      line(born('2000003', 'C', '2018-12-31'), 'meute'),
      line(born('2000004', 'D', '2015-01-01'), 'meute'),
      line(born('2000005', 'E', '2019-01-01'), 'meute'),
      line(born('2000006', 'F', '2014-12-31'), 'meute'),
      line(born('2000007', 'G', ''), 'meute'),
      line(born('2000008', 'H', '2014-12-31'), 'troupe'),
      line(born('2000009', 'I', '2011-01-01'), 'troupe'),
      line(born('2000010', 'J', '2010-12-31'), 'meute', 'Scout', poste),
      line(born('2000011', 'K', '2009-01-01'), 'meute', 'Scout', poste),
      line(born('2000012', 'L', '2008-01-01'), 'clan'),
    );
    assert.deepEqual(await years('baladins'), ['A 1', 'B 2']);
    assert.deepEqual(await years('louveteaux'), ['Mowgli 3', 'C 1', 'D 4', 'E null', 'F null', 'G null']);
    assert.deepEqual(await years('eclaireurs'), ['H 1', 'I 4']);
    assert.deepEqual(await years('pionniers'), ['J 1', 'K 2']);
    assert.deepEqual(await years('route'), ['L undefined']);
    assert.equal((await read('louveteaux')).find((p) => p.firstName === 'Baloo').sectionYear, null);
  });

  test('is changed by the animateurs of the section, the unit staff and the administrators, and kept by the next import; nobody else changes it', async () => {
    const { years, put, read, importDesk, file } = await withAnimes(line(born('2000001', 'Ikki', ''), 'meute'));
    assert.equal((await put('Mowgli', 2)).status, 200);
    assert.equal((await put('Ikki', 4, { who: 'Hathi' })).status, 200);
    assert.deepEqual(await years('louveteaux'), ['Mowgli 2', 'Ikki 4']);
    await importDesk(file);
    assert.deepEqual(await years('louveteaux'), ['Mowgli 2', 'Ikki 4']);
    assert.deepEqual((await read('louveteaux')).find((p) => p.firstName === 'Mowgli').sectionYear, { year: 2, byBirth: 3, of: 4 });
    assert.equal((await put('Mowgli', 1, { who: 'Akela' })).status, 200);
    assert.deepEqual(await years('louveteaux'), ['Mowgli 1', 'Ikki 4']);

    for (const who of ['Kaa', 'Mowgli']) assert.equal((await put('Mowgli', 2, { who })).status, 403, who);
    assert.equal((await put('Baloo', 2)).status, 404);
    assert.equal((await put('Hathi', 2, { who: 'Hathi', branch: 'staff' })).status, 404);
    for (const n of [0, 5]) assert.equal((await put('Mowgli', n)).data.field, 'sectionYear');
  });

  test('once changed, the next scout years count from it, in the next branch too, and those before keep theirs; back to the one of the birth year, they follow the rule again', async () => {
    const { years, put, call, admin, importDesk, file } = await withAnimes(line(born('2000001', 'Ikki', '2015-05-05'), 'meute'));
    const add = async (startYear) => (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear } })).data.id;
    const [before, next] = [await add(2025), await add(2027)];
    await importDesk(file, before);
    // Ikki, a year behind the others of their age, goes to the troupe a year later than Desk's birth date says.
    await put('Ikki', 3);
    await put('Mowgli', 4);
    await importDesk(csv(...UNIT.slice(1), line(mowgli, 'troupe'), line(born('2000001', 'Ikki', '2015-05-05'), 'meute')), next);
    assert.deepEqual(await years('louveteaux', before), ['Mowgli 2', 'Ikki 3']);
    assert.deepEqual(await years('louveteaux', next), ['Ikki 4']);
    assert.deepEqual(await years('eclaireurs', next), ['Mowgli 1']);

    await put('Ikki', 4);
    assert.deepEqual(await years('louveteaux'), ['Mowgli 4', 'Ikki 4']);
    assert.deepEqual(await years('louveteaux', next), ['Ikki null']);
  });
});
