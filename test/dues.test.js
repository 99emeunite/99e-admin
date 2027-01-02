import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';
import { startUnit, UNIT } from './unit.js';
import { contact, csv, line, mowgli, raksha } from './desk-file.js';
import { fakeSmtp } from './fake-smtp.js';
import { qrPng } from '../server/qr.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const person = (id, lastName, firstName) => ({ 'ID Membre': id, 'Membre : Nom': lastName, 'Membre : Prénom': firstName });
const gris = person('1000010', 'Jungle', 'Gris');
const akru = person('1000011', 'Jungle', 'Akru');
const chil = person('1000007', 'Milan', 'Chil');
const rann = person('1000008', 'Milan', 'Rann');
const mang = person('1000009', 'Chauve-souris', 'Mang');
const ikki = person('1000012', 'Milan', 'Ikki');

// Mowgli, Gris and Akru are three cubs and scouts of one family, at Mowgli's address with Raksha,
// their animatrice; Chil and Rann are two scouts of another, sharing an e-mail address with Ikki,
// their brother in the clan; Mang is a scout alone. Hathi keeps the unit staff's books. [contacts]
// are more lines of the Desk export.
async function withUnit(config = {}, contacts = []) {
  const s = await startUnit(servers, config);
  const { call, admin, importDesk, sections, tokens, designate } = s;
  await importDesk(
    csv(
      ...UNIT.filter((l) => !l.startsWith(raksha['ID Membre'])),
      line(raksha, 'meute', 'Animateur', { Numéro: '1' }),
      line(gris, 'meute', 'Scout', { Numéro: '1' }),
      line(akru, 'troupe', 'Scout', { Numéro: '1' }),
      line(chil, 'troupe'),
      line(rann, 'meute', 'Scout', { EMail: 'chil@example.be' }),
      line(ikki, 'clan', 'Scout', { EMail: 'chil@example.be', Numéro: '7' }),
      line(mang, 'troupe'),
      ...contacts,
    ),
  );
  await designate('staff', 'Hathi');
  const { year } = s;
  const activity = (await call(`/api/compta/sections/${sections.staff}/activities`, {
    method: 'POST',
    token: tokens.Hathi,
    body: { yearId: year.id, name: 'Cotisations' },
  })).data;
  const category = (await call('/api/compta/categories', { method: 'POST', token: tokens.Hathi, body: { kind: 'income', name: 'Cotisations' } })).data;
  const dues = (who, yearId = year.id) => call(`/api/dues/years/${yearId}`, { token: tokens[who] });
  // As the app sends them.
  const setRates = (rates, who = 'Hathi', yearId = year.id) => call(`/api/dues/years/${yearId}/rates`, { method: 'PATCH', token: tokens[who], body: rates });
  const generate = (body, who = 'Hathi', yearId = year.id) =>
    call(`/api/dues/years/${yearId}/generate`, {
      method: 'POST',
      token: tokens[who],
      body: { date: '2026-10-01', activityId: activity.id, categoryId: category.id, ...body },
    });
  const books = async () => (await call(`/api/compta/sections/${sections.staff}/years/${year.id}/entries`, { token: tokens.Hathi })).data;
  /** Each member's name and amount, by family. */
  const amounts = (read) => read.families.map((f) => f.members.map((m) => `${m.firstName} ${m.amount}`));
  const idOf = (read, firstName) => read.families.flatMap((f) => f.members).find((m) => m.firstName === firstName).id;
  return { ...s, year, activity, category, dues, setRates, generate, books, amounts, idOf };
}

describe('Cotisations', () => {
  test('the unit staff previews what each member owes for a year: 120 € for an animé alone in the unit, 110 € each for two of a family, 100 € each from three, 50 € for an animateur, 25 € for a member of the Route, who does not count among their family’s animés', async () => {
    const { call, tokens, dues, amounts, year } = await withUnit();
    const read = await dues('Bagheera');
    assert.equal(read.status, 200);
    assert.deepEqual(read.data.year, { id: year.id, startYear: 2026, current: true });
    assert.deepEqual(read.data.rates, { one: 12000, two: 11000, three: 10000, leader: 5000, route: 2500, solidarity: 1000 });
    assert.equal(read.data.ratesFrom, null, 'the unit’s amounts: none entered yet');
    // By surname, a family where its first member comes.
    assert.deepEqual(amounts(read.data), [
      ['Mang 12000'],
      ['Hathi 5000'],
      ['Akru 10000', 'Gris 10000', 'Mowgli 10000', 'Raksha 5000'],
      ['Chil 11000', 'Ikki 2500', 'Rann 11000'],
      ['Baloo 5000'],
      ['Bagheera 5000'],
      ['Kaa 5000'],
    ]);
    const jungle = read.data.families[2];
    assert.equal(jungle.animes, 3);
    const milan = read.data.families[3];
    assert.equal(milan.animes, 2, 'Ikki is of the Route');
    assert.deepEqual(milan.members.map((m) => [m.firstName, m.leader, m.route]), [['Chil', false, false], ['Ikki', false, true], ['Rann', false, false]]);
    assert.equal(jungle.members.find((m) => m.firstName === 'Raksha').route, false);
    assert.equal(jungle.key, '1000001');
    assert.deepEqual(
      jungle.members.map((m) => [m.firstName, m.lastName, m.sections, m.leader, m.dues]),
      [
        ['Akru', 'Jungle', ['LA TROUPE RANGERS'], false, []],
        ['Gris', 'Jungle', ['MEUTE FLEUR ROUGE'], false, []],
        ['Mowgli', 'Jungle', ['MEUTE FLEUR ROUGE'], false, []],
        ['Raksha', 'Louve', ['MEUTE FLEUR ROUGE'], true, []],
      ],
    );
    assert.equal(read.data.families[0].key, null, 'Mang is alone');
    assert.equal(read.data.canEdit, false, 'Bagheera keeps no books');
    assert.equal(read.data.books, null);

    const hathi = (await dues('Hathi')).data;
    assert.equal(hathi.canEdit, true);
    assert.equal(hathi.books.branch, 'staff');
    assert.deepEqual(hathi.activities.map((a) => a.name), ['Cotisations']);
    assert.deepEqual(hathi.categories.map((c) => c.name), ['Cotisations']);

    for (const who of ['Baloo', 'Raksha', 'Kaa', 'Mowgli']) assert.equal((await dues(who)).status, 403, who);
    assert.equal((await dues('Hathi', 999)).status, 404);
    const module = async (who) => (await call('/api/dues', { token: tokens[who] })).data;
    assert.deepEqual((await module('Bagheera')).years.map((y) => y.startYear), [2026]);
    assert.deepEqual([(await module('Bagheera')).unitStaff, (await module('Baloo')).unitStaff], [true, false]);
  });

  test('a member of the Route owes its amount and is no animateur, whatever their function there, in Desk’s « Route » or its « Iama locaux », unless they lead another section', async () => {
    const { call, importDesk, tokens, year } = await startUnit(servers);
    await importDesk(
      csv(
        ...UNIT,
        line(ikki, 'clan', 'Animateur'),
        line(mang, 'clan', 'Animateur responsable'),
        line(chil, 'clan', 'Animateur'),
        line(chil, 'troupe', 'Animateur'),
        line(rann, 'iama', 'Iama local'),
        line(gris, 'iama', 'Animateur'),
        line(akru, 'iama', 'Iama local'),
        line(akru, 'troupe', 'Animateur'),
      ),
    );
    const read = (await call(`/api/dues/years/${year.id}`, { token: tokens.Hathi })).data;
    const members = read.families.flatMap((f) => f.members);
    assert.deepEqual(
      ['Ikki', 'Mang', 'Chil', 'Rann', 'Gris', 'Akru'].map((n) => members.find((m) => m.firstName === n)).map((m) => [m.firstName, m.amount, m.leader, m.route]),
      [
        ['Ikki', 2500, false, true],
        ['Mang', 2500, false, true],
        ['Chil', 5000, true, false],
        ['Rann', 2500, false, true],
        ['Gris', 2500, false, true],
        ['Akru', 5000, true, false],
      ],
    );
  });

  test('a year’s dues are those of its members: their section, their function and their family that year', async () => {
    const { call, admin, importDesk, dues, year } = await withUnit();
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    assert.deepEqual((await dues('Hathi', next.id)).data.families, [], 'not imported yet');
    // Akru has left, Gris has become an animateur: Mowgli is the only animé of the family.
    await importDesk(csv(...UNIT, line(gris, 'troupe', 'Animateur', { Numéro: '1' })), next.id);
    const owed = async (yearId) =>
      (await dues('Hathi', yearId)).data.families
        .flatMap((f) => f.members)
        .filter((m) => ['Mowgli', 'Gris', 'Akru'].includes(m.firstName))
        .map((m) => [m.firstName, m.sections, m.amount]);
    assert.deepEqual(await owed(next.id), [
      ['Gris', ['LA TROUPE RANGERS'], 5000],
      ['Mowgli', ['MEUTE FLEUR ROUGE'], 12000],
    ]);
    assert.deepEqual(await owed(year.id), [
      ['Akru', ['LA TROUPE RANGERS'], 10000],
      ['Gris', ['MEUTE FLEUR ROUGE'], 10000],
      ['Mowgli', ['MEUTE FLEUR ROUGE'], 10000],
    ]);
  });

  test('each member of the preview has their totem, and in a meute’s staff their louveteau totem, for a search to find them by either', async () => {
    const { call, admin, dues, idOf } = await withUnit();
    const named = (read, firstName) => {
      const m = read.families.flatMap((f) => f.members).find((m) => m.firstName === firstName);
      return [m.totem, m.cubTotem];
    };
    const before = (await dues('Hathi')).data;
    assert.deepEqual(named(before, 'Baloo'), ['Ours brun', 'Akela'], 'the animateur responsable of the meute');
    assert.deepEqual(named(before, 'Raksha'), [null, null], 'no louveteau totem entered yet');
    assert.deepEqual(named(before, 'Mowgli'), [null, null]);
    // As the members module sends it.
    await call(`/api/admin/people/${idOf(before, 'Raksha')}`, { method: 'PATCH', token: admin, body: { cubTotem: 'Raksha' } });
    assert.deepEqual(named((await dues('Hathi')).data, 'Raksha'), [null, 'Raksha']);
  });

  test('the unit treasurer changes a year’s amounts; a year without its own has the latest year’s before it, or the unit’s', async () => {
    const { call, admin, setRates, dues, amounts, year } = await withUnit();
    const rates = { one: 13000, two: 12000, three: 11000, leader: 6000, route: 3000, solidarity: 1500 };
    const set = await setRates(rates);
    assert.equal(set.status, 200);
    assert.deepEqual([set.data.rates, set.data.ratesFrom], [rates, 2026]);
    assert.deepEqual(amounts(set.data).slice(0, 4), [['Mang 13000'], ['Hathi 6000'], ['Akru 11000', 'Gris 11000', 'Mowgli 11000', 'Raksha 6000'], ['Chil 12000', 'Ikki 3000', 'Rann 12000']]);

    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    const before = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2025 } })).data;
    assert.deepEqual([(await dues('Hathi', next.id)).data.rates, (await dues('Hathi', next.id)).data.ratesFrom], [rates, 2026]);
    assert.equal((await dues('Hathi', before.id)).data.ratesFrom, null);
    await setRates({ ...rates, leader: 7000 }, 'Hathi', next.id);
    assert.equal((await dues('Hathi', year.id)).data.rates.leader, 6000, 'another year’s amounts do not change');

    assert.equal((await setRates(rates, 'Bagheera')).status, 403);
    for (const field of ['one', 'two', 'three', 'leader', 'route', 'solidarity']) {
      for (const wrong of [0, -100, 12.5, '120', null]) {
        const refused = await setRates({ ...rates, [field]: wrong });
        assert.deepEqual([refused.status, refused.data.field], [400, field], `${field} ${wrong}`);
      }
    }
    assert.equal((await setRates(rates, 'Hathi', 999)).status, 404);
  });

  test('the unit treasurer generates the dues of the members chosen: each an income of the unit staff’s books, of the amount the rule gives, due by the member, once a year', async () => {
    const { call, tokens, sections, generate, dues, books, idOf, category, activity } = await withUnit();
    const account = (await call(`/api/compta/sections/${sections.staff}/bank-accounts`, {
      method: 'POST',
      token: tokens.Hathi,
      body: { name: 'Compte de l’unité', holder: 'Unité scoute 99e', iban: 'BE68 5390 0754 7034', openingBalance: 0 },
    })).data;
    const read = (await dues('Hathi')).data;
    const chosen = ['Mowgli', 'Gris', 'Chil', 'Mang', 'Raksha'].map((n) => idOf(read, n));
    const made = await generate({ personIds: chosen });
    assert.equal(made.status, 201);
    assert.equal(made.data.ratesFrom, 2026, 'the year keeps the amounts it was generated with');

    const entries = (await books()).entries;
    assert.deepEqual(
      entries.map((e) => [e.counterpartyName, e.amount, e.description, e.categories, e.kind, e.date, e.repaidOn, e.bankAccountId, e.activityId]).sort(),
      [
        ['Chil Milan', 11000, 'Cotisation 2026-2027 - Chil Milan (2)', [{ categoryId: category.id, amount: 11000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Gris Jungle', 10000, 'Cotisation 2026-2027 - Gris Jungle (3)', [{ categoryId: category.id, amount: 10000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Mang Chauve-souris', 12000, 'Cotisation 2026-2027 - Mang Chauve-souris (1)', [{ categoryId: category.id, amount: 12000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Mowgli Jungle', 10000, 'Cotisation 2026-2027 - Mowgli Jungle (3)', [{ categoryId: category.id, amount: 10000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Raksha Louve', 5000, 'Cotisation 2026-2027 - Raksha Louve (Animateur)', [{ categoryId: category.id, amount: 5000 }], 'income', '2026-10-01', null, account.id, activity.id],
      ],
    );
    assert.equal(new Set(entries.map((e) => e.batchId)).size, 1, 'shown together');
    const mowgli = made.data.families[2].members.find((m) => m.firstName === 'Mowgli');
    const mowgliEntry = entries.find((e) => e.counterpartyName === 'Mowgli Jungle');
    assert.deepEqual(mowgli.dues, [{ entryId: mowgliEntry.id, amount: 10000, repaidOn: null }]);

    const again = await generate({ personIds: [idOf(read, 'Mowgli')] });
    assert.deepEqual([again.status, again.data.field], [400, 'personIds'], 'Mowgli has his due');
    const rest = made.data.families.flatMap((f) => f.members).filter((m) => !m.dues.length).map((m) => m.id);
    assert.equal(rest.length, 7);
    assert.equal((await generate({ personIds: rest, categoryId: null })).status, 201);
    const all = (await books()).entries;
    assert.equal(all.length, 12);
    assert.deepEqual(
      all.filter((e) => e.counterpartyName === 'Ikki Milan').map((e) => [e.amount, e.description]),
      [[2500, 'Cotisation 2026-2027 - Ikki Milan (Route)']],
    );
    const hathi = all.find((e) => e.counterpartyName.startsWith('Hathi '));
    assert.equal(hathi.description, `Cotisation 2026-2027 - ${hathi.counterpartyName} (SU)`, 'of the unit staff');

    // Deleted from the books, the due is to generate again.
    await call(`/api/compta/entries/${mowgliEntry.id}`, { method: 'DELETE', token: tokens.Hathi });
    const after = (await dues('Hathi')).data.families.flatMap((f) => f.members);
    assert.deepEqual(after.filter((m) => !m.dues.length).map((m) => m.firstName), ['Mowgli']);
    assert.equal((await generate({ personIds: [idOf(read, 'Mowgli')] })).status, 201);
  });

  test('the dues are generated into an open activity of the year in the unit staff’s books, by its treasurer alone', async () => {
    const { call, admin, tokens, sections, generate, dues, idOf, activity, year } = await withUnit();
    const mowgli = idOf((await dues('Hathi')).data, 'Mowgli');
    assert.equal((await generate({ personIds: [mowgli] }, 'Bagheera')).status, 403);
    await call('/api/compta/categories', { method: 'POST', token: tokens.Hathi, body: { kind: 'expense', name: 'Assurances' } });
    const expenseCategory = (await call('/api/compta/categories', { token: tokens.Hathi })).data.categories.find((c) => c.kind === 'expense');
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    const nextActivity = (await call(`/api/compta/sections/${sections.staff}/activities`, {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: next.id, name: 'Cotisations' },
    })).data;
    const camp = (await call(`/api/compta/sections/${sections.staff}/activities`, { method: 'POST', token: tokens.Hathi, body: { yearId: year.id, name: 'Camp' } })).data;
    for (const [body, field] of [
      [{ personIds: [mowgli], activityId: nextActivity.id }, 'activityId'],
      [{ personIds: [mowgli], activityId: 999 }, 'activityId'],
      [{ personIds: [mowgli], categoryId: expenseCategory.id }, 'categoryId'],
      [{ personIds: [mowgli], date: '2026-02-30' }, 'date'],
      [{ personIds: [] }, 'personIds'],
      [{ personIds: [mowgli, mowgli] }, 'personIds'],
      [{ personIds: [999] }, 'personIds'],
    ]) {
      const refused = await generate(body);
      assert.deepEqual([refused.status, refused.data.field], [400, field], JSON.stringify(body));
    }
    await call(`/api/compta/sections/${sections.staff}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Hathi, body: { closed: true } });
    assert.equal((await generate({ personIds: [mowgli] })).data.error, 'activity_closed');
    assert.deepEqual((await dues('Hathi')).data.activities.map((a) => a.name), ['Camp']);
    assert.equal((await generate({ personIds: [mowgli], activityId: camp.id })).status, 201);
  });

  test('the activities of the unit staff’s books are offered in the order its treasurer put them in, in the Compta', async () => {
    const { call, tokens, sections, year, activity, dues } = await withUnit();
    const camp = (await call(`/api/compta/sections/${sections.staff}/activities`, { method: 'POST', token: tokens.Hathi, body: { yearId: year.id, name: 'Camp' } })).data;
    const listed = async () => (await dues('Hathi')).data.activities.map((a) => a.name);
    assert.deepEqual(await listed(), ['Camp', 'Cotisations']);
    await call(`/api/compta/sections/${sections.staff}/years/${year.id}/activities/order`, { method: 'PATCH', token: tokens.Hathi, body: { activityIds: [activity.id, camp.id] } });
    assert.deepEqual(await listed(), ['Cotisations', 'Camp']);
  });
});

/** The unit's dues with Mowgli's parents in Desk, the dues of all generated, and the unit's bank account. */
async function withEmails({ account = true, smtp = true } = {}) {
  const server = smtp ? await fakeSmtp() : null;
  if (server) servers.push(server);
  const s = await withUnit(server ? { smtpHost: '127.0.0.1', smtpPort: server.port, mailFrom: '99e unité <compta@99e.example>' } : {}, [
    line(mowgli, 'meute', 'Scout', contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be' })),
    line(mowgli, 'meute', 'Scout', contact('Mère', 'Louve', 'Maman', { EMail: 'maman@example.be' })),
    line(mowgli, 'meute', 'Scout', contact('Autre', 'Ours', 'Tonton', { EMail: 'tonton@example.be' })),
    line(gris, 'meute', 'Scout', contact('Père', 'Jungle', 'Shere')),
    line(akru, 'troupe', 'Scout', contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be' })),
    line(akru, 'troupe', 'Scout', contact('Mère', 'Louve', 'Maman', { EMail: 'SHERE@example.be' })),
    line(ikki, 'clan', 'Scout', contact('Père', 'Milan', 'Chilpère', { EMail: 'pere@example.be' })),
    line(raksha, 'meute', 'Animateur', contact('Mère', 'Louve', 'Mamie', { EMail: 'mamie@example.be' })),
  ]);
  if (account) {
    await s.call(`/api/compta/sections/${s.sections.staff}/bank-accounts`, {
      method: 'POST',
      token: s.tokens.Hathi,
      body: { name: 'Compte de l’unité', holder: 'Unité scoute 99e', iban: 'BE68 5390 0754 7034', openingBalance: 0 },
    });
  }
  const read = (await s.dues('Hathi')).data;
  const id = (firstName) => s.idOf(read, firstName);
  const member = async (firstName) => (await s.dues('Hathi')).data.families.flatMap((f) => f.members).find((m) => m.firstName === firstName);
  const path = (firstName, kind) => `/api/dues/years/${s.year.id}/members/${id(firstName)}/emails/${kind}`;
  return {
    ...s,
    smtp: server,
    id,
    member,
    charge: (...names) => s.generate({ personIds: names.map(id) }),
    preview: (firstName, who = 'Hathi', kind = 'dues') => s.call(path(firstName, kind), { token: s.tokens[who] }),
    // As the app sends it: without a body.
    send: (firstName, who = 'Hathi', kind = 'dues') => s.call(path(firstName, kind), { method: 'POST', token: s.tokens[who] }),
    template: (who = 'Hathi', kind = 'dues') => s.call(`/api/dues/templates/${kind}`, { token: s.tokens[who] }),
    solidarity: (firstName, body, who = 'Hathi') =>
      s.call(`/api/dues/years/${s.year.id}/members/${id(firstName)}/solidarity`, { method: 'POST', token: s.tokens[who], body: { date: '2026-10-05', amount: 1000, ...body } }),
    write: (body, who = 'Hathi', kind = 'dues') => s.call(`/api/dues/templates/${kind}`, { method: 'PATCH', token: s.tokens[who], body }),
  };
}

const epcOf = (amount, communication) => ['BCD', '002', '1', 'SCT', '', 'Unité scoute 99e', 'BE68539007547034', amount, '', '', communication].join('\n');

// Not \b, for which an accented letter ends a word: « hâte » would hold « te ».
const TU = /(?<!\p{L})(tu|te|toi|ta|ton|tes)(?!\p{L})/iu;
const VOUS = /(?<!\p{L})(vous|votre|vos|\p{L}+ez)(?!\p{L})/iu;

describe('Cotisations: the e-mails', () => {
  test('one e-mail per member: an animé’s goes to both parents, an animateur’s, a member of the Route’s and the unit staff’s to the member', async () => {
    const { smtp, charge, send, member } = await withEmails();
    const names = ['Mowgli', 'Raksha', 'Ikki', 'Hathi', 'Gris', 'Akru'];
    await charge(...names);
    assert.equal((await member('Mowgli')).emailedAt, null);
    for (const n of names) assert.equal((await send(n)).status, 201, n);
    assert.deepEqual(
      smtp.messages.map((m) => m.to),
      [
        ['shere@example.be', 'maman@example.be'],
        ['raksha@example.be'],
        ['chil@example.be'],
        ['hathi@example.be'],
        // No parent's address in Desk: the animé's own.
        ['gris@example.be'],
        // Both parents at one address.
        ['SHERE@example.be'],
      ],
    );
    assert.deepEqual(
      smtp.messages.map((m) => m.text.split('\r\n')[0]),
      ['Chers parents,', 'Bonjour Raksha,', 'Bonjour Ikki,', 'Bonjour Hathi,', 'Chers parents,', 'Chers parents,'],
    );
    assert.equal(smtp.messages[0].headers['Reply-To'], undefined);
    assert.equal(typeof (await member('Mowgli')).emailedAt, 'number');
  });

  test('the e-mail has a payment QR code of the dues, and another of the solidarity amount of the year', async () => {
    const { smtp, charge, preview, send, setRates } = await withEmails();
    await charge('Mowgli');
    const dues = epcOf('EUR100.00', 'Cotisation 2026-2027 - Jungle Mowgli');
    const solidarity = (amount) => epcOf(amount, 'Solidarite 2026-2027 - Jungle Mowgli');
    const read = (await preview('Mowgli')).data;
    assert.deepEqual(read.to, ['shere@example.be', 'maman@example.be']);
    assert.equal(read.subject, 'Cotisation 2026-2027 : Mowgli Jungle');
    assert.match(read.text, /\nCotisation 2026-2027 de Mowgli Jungle \(MEUTE FLEUR ROUGE\) : 100,00\s€\n/);
    assert.match(read.text, /\nBE68 5390 0754 7034, au nom de « Unité scoute 99e »\nCommunication : « Cotisation 2026-2027 - Jungle Mowgli »\n/);
    assert.doesNotMatch(read.text, /[{}*]/);
    assert.deepEqual(read.qrs.map((q) => q.qr), [dues, solidarity('EUR10.00')]);

    await setRates({ one: 12000, two: 11000, three: 10000, leader: 5000, route: 2500, solidarity: 1500 });
    await send('Mowgli');
    const [{ html, images }] = smtp.messages;
    assert.deepEqual(images.map((i) => i.cid), ['<qr-cotisation@paiement>', '<qr-solidaire@paiement>']);
    assert.ok(images[0].png.equals(qrPng(dues)));
    assert.ok(images[1].png.equals(qrPng(solidarity('EUR15.00'))));
    assert.match(html, /<p><img src="cid:qr-cotisation@paiement"[^>]*><\/p>/);
    assert.match(html, /<p><img src="cid:qr-solidaire@paiement"[^>]*><\/p>/);
    assert.match(html, /<strong>15,00\s€<\/strong>/);
    assert.doesNotMatch(html, /[{}*]/);
  });

  test('an animé’s parents read « vous », and an animateur, a member of the Route or of the unit staff « tu », each in a text the unit treasurer changes apart', async () => {
    const { smtp, charge, send, template, write } = await withEmails();
    const themselves = ['Raksha', 'Ikki', 'Hathi'];
    await charge('Mowgli', ...themselves);
    for (const kind of ['dues', 'dues_reminder']) {
      smtp.messages.length = 0;
      for (const name of ['Mowgli', ...themselves]) await send(name, 'Hathi', kind);
      const [toParents, ...toThemselves] = smtp.messages.map((m) => m.text);
      assert.match(toParents, VOUS);
      assert.doesNotMatch(toParents, TU);
      assert.equal(toThemselves.length, 3);
      for (const text of toThemselves) {
        assert.match(text, /ta cotisation 2026-2027/i);
        assert.doesNotMatch(text, VOUS);
        assert.doesNotMatch(text, /[{}*]/);
      }

      const parents = (await template('Hathi', kind)).data;
      await write({ subject: 'Salut {prénom}', body: '{QR cotisation}' }, 'Hathi', `${kind}_themself`);
      assert.deepEqual((await template('Hathi', kind)).data, parents);
      const before = smtp.messages[0].subject;
      await send('Mowgli', 'Hathi', kind);
      await send('Raksha', 'Hathi', kind);
      assert.deepEqual(smtp.messages.slice(-2).map((m) => m.subject), [before, 'Salut Raksha']);
    }
    assert.equal((await send('Raksha', 'Hathi', 'dues_themself')).status, 404);
  });

  test('the unit treasurer changes the text of the e-mails, which keeps the payment QR code and only fields that exist', async () => {
    const { smtp, charge, send, ...emails } = await withEmails();
    const template = () => emails.template('Hathi', 'dues_themself');
    const write = (body) => emails.write(body, 'Hathi', 'dues_themself');
    await charge('Raksha');
    const original = (await template()).data;
    assert.deepEqual({ subject: original.subject, body: original.body }, original.default);
    const saved = await write({ subject: 'À payer : {montant}', body: 'Chère <{prénom}>,\nmerci **{nom}** & co\n\n{QR cotisation}' });
    assert.equal(saved.status, 200);
    assert.deepEqual((await template()).data, saved.data);
    assert.deepEqual(saved.data.default, original.default);
    await send('Raksha');
    const [{ subject, text, html, images }] = smtp.messages;
    assert.match(subject, /^À payer : 50,00\s€$/);
    assert.match(text, /^Chère <Raksha>,\r\nmerci Louve & co\r\n\r\n\[QR code de paiement : 50,00\s€\]\r\n$/);
    assert.match(html, /<p>Chère &lt;Raksha&gt;,<br>merci <strong>Louve<\/strong> &amp; co<\/p>/);
    assert.equal(images.length, 1, 'no solidarity amount in this text');

    // « é » as two characters, as some keyboards type it.
    assert.equal((await write({ subject: 'Cotisation', body: '{pre\u0301nom} {QR cotisation}' })).status, 200);
    const unknown = await write({ subject: 'Cotisation {QR solidaire}', body: '{QR cotisation} {montant du}' });
    assert.deepEqual([unknown.status, unknown.data.error, unknown.data.fields], [400, 'dues_template_fields', ['QR solidaire', 'montant du']]);
    assert.equal((await write({ subject: 'Cotisation', body: 'Sans QR code' })).data.error, 'dues_template_qr');
    assert.deepEqual((await write({ subject: ' ', body: '{QR cotisation}' })).data.field, 'subject');
  });

  test('no e-mail for dues not generated or already paid, nor without a bank account to pay into', async () => {
    const { call, tokens, smtp, charge, send, member } = await withEmails();
    assert.equal((await send('Mowgli')).data.error, 'dues_nothing_due');
    await charge('Mowgli');
    const [{ entryId }] = (await member('Mowgli')).dues;
    await call(`/api/compta/entries/${entryId}/repaid`, { method: 'PATCH', token: tokens.Hathi, body: { repaidOn: '2026-10-20' } });
    assert.equal((await send('Mowgli')).data.error, 'dues_nothing_due');
    assert.deepEqual(smtp.messages, []);

    const unpayable = await withEmails({ account: false });
    await unpayable.charge('Mowgli');
    assert.deepEqual([(await unpayable.send('Mowgli')).status, (await unpayable.send('Mowgli')).data.error], [409, 'dues_no_account']);

    const silent = await withEmails({ smtp: false });
    await silent.charge('Mowgli');
    assert.equal((await silent.dues('Hathi')).data.mail, false);
    assert.equal((await silent.send('Mowgli')).data.error, 'mail_off');
  });

  test('the e-mails and their text are the unit treasurer’s alone', async () => {
    const { charge, preview, send, template, write } = await withEmails();
    await charge('Mowgli');
    for (const who of ['Bagheera', 'Baloo', 'Mowgli']) {
      const statuses = [await preview('Mowgli', who), await send('Mowgli', who), await template(who), await write({ subject: 'a', body: '{QR cotisation}' }, who)].map((r) => r.status);
      assert.deepEqual(statuses, [403, 403, 403, 403], who);
    }
  });

  test('a reminder has a text of its own, which the unit treasurer changes without changing the first e-mail’s, and a member reads when each was last sent', async () => {
    const { smtp, charge, send, template, write, member } = await withEmails();
    await charge('Mowgli');
    await send('Mowgli');
    const first = await member('Mowgli');
    assert.equal(first.remindedAt, null);
    const dues = (await template()).data;
    const reminder = (await template('Hathi', 'dues_reminder')).data;
    assert.notEqual(reminder.body, dues.body);
    assert.equal((await send('Mowgli', 'Hathi', 'dues_reminder')).status, 201);
    const read = await member('Mowgli');
    assert.deepEqual([read.emailedAt, typeof read.remindedAt], [first.emailedAt, 'number']);

    await write({ subject: 'Encore {montant}', body: '{QR cotisation}' }, 'Hathi', 'dues_reminder');
    assert.deepEqual((await template()).data, dues);
    await send('Mowgli', 'Hathi', 'dues_reminder');
    assert.deepEqual(smtp.messages.map((m) => m.to), Array(3).fill(['shere@example.be', 'maman@example.be']));
    assert.equal(smtp.messages[1].subject, 'Rappel : cotisation 2026-2027 de Mowgli Jungle');
    assert.match(smtp.messages[1].text, /\r\nIl reste à régler : 100,00\s€\r\n/);
    assert.doesNotMatch(smtp.messages[1].text, /[{}*]/);
    assert.equal(smtp.messages[1].images.length, 2);
    assert.match(smtp.messages[2].subject, /^Encore 100,00\s€$/);

    assert.equal((await template('Hathi', 'other')).status, 404);
    assert.equal((await send('Mowgli', 'Hathi', 'constructor')).status, 404);
    assert.equal((await template('Bagheera', 'dues_reminder')).status, 403);
  });
});

describe('Cotisations: the amount of one member', () => {
  const amountOf = (s) => (firstName, amount, who = 'Hathi') =>
    s.call(`/api/dues/years/${s.year.id}/members/${s.id(firstName)}/amount`, { method: 'PATCH', token: s.tokens[who], body: { amount } });

  test('the unit treasurer sets what one member owes for the year: their dues are generated with it, whatever the rates become, and the family’s others keep the rule’s', async () => {
    const s = await withEmails({ smtp: false });
    const setAmount = amountOf(s);
    const set = await setAmount('Mowgli', 6000);
    assert.equal(set.status, 200);
    const read = await s.member('Mowgli');
    assert.deepEqual([read.amount, read.ownAmount], [10000, 6000]);
    assert.equal((await s.member('Gris')).ownAmount, null);
    const next = (await s.call('/api/admin/years', { method: 'POST', token: s.admin, body: { startYear: 2027 } })).data;
    await s.importDesk(csv(...UNIT), next.id);
    const later = (await s.dues('Hathi', next.id)).data.families.flatMap((f) => f.members).find((m) => m.firstName === 'Mowgli');
    assert.equal(later.ownAmount, null, 'another year follows the rule');

    await s.setRates({ one: 13000, two: 12000, three: 11000, leader: 5000, route: 2500, solidarity: 1000 });
    await s.charge('Mowgli', 'Gris');
    const entries = (await s.books()).entries;
    const of = (name) => entries.filter((e) => e.counterpartyName === name).map((e) => [e.amount, e.categories.map((c) => c.amount)]);
    assert.deepEqual([of('Mowgli Jungle'), of('Gris Jungle')], [[[6000, [6000]]], [[11000, [11000]]]]);
  });

  test('dues generated and not paid yet take the new amount, in the books and in the e-mail; the rule’s amount puts the member back under the rule', async () => {
    const s = await withEmails();
    const setAmount = amountOf(s);
    await s.charge('Mowgli');
    assert.equal((await setAmount('Mowgli', 4050)).status, 200);
    const [entry] = (await s.books()).entries;
    assert.deepEqual([entry.amount, entry.categories], [4050, [{ categoryId: s.category.id, amount: 4050 }]]);
    assert.equal((await s.preview('Mowgli')).data.qrs[0].qr, epcOf('EUR40.50', 'Cotisation 2026-2027 - Jungle Mowgli'));

    await setAmount('Mowgli', 10000);
    const back = await s.member('Mowgli');
    assert.deepEqual([back.ownAmount, back.dues.map((d) => d.amount)], [null, [10000]]);
  });

  test('the amount of dues already paid, split between categories or of a closed activity does not change', async () => {
    const s = await withEmails({ smtp: false });
    const setAmount = amountOf(s);
    await s.charge('Mowgli', 'Gris', 'Akru');
    const [{ entryId: paid }] = (await s.member('Mowgli')).dues;
    await s.call(`/api/compta/entries/${paid}/repaid`, { method: 'PATCH', token: s.tokens.Hathi, body: { repaidOn: '2026-10-20' } });
    assert.deepEqual([(await setAmount('Mowgli', 6000)).status, (await setAmount('Mowgli', 6000)).data.error], [409, 'dues_paid']);

    const [{ entryId: split }] = (await s.member('Gris')).dues;
    const { activityId, date, description, counterpartyId, bankAccountId } = (await s.books()).entries.find((e) => e.id === split);
    const edited = await s.call(`/api/compta/entries/${split}`, {
      method: 'PATCH',
      token: s.tokens.Hathi,
      body: {
        activityId, date, description, counterpartyId, bankAccountId, amount: 10000, repaidOn: null,
        categories: [{ categoryId: s.category.id, amount: 7000 }, { categoryId: null, amount: 3000 }],
      },
    });
    assert.equal(edited.status, 200);
    assert.equal((await setAmount('Gris', 6000)).data.error, 'dues_split');

    await s.call(`/api/compta/sections/${s.sections.staff}/activities/${s.activity.id}/closed`, { method: 'PATCH', token: s.tokens.Hathi, body: { closed: true } });
    assert.equal((await setAmount('Akru', 6000)).data.error, 'activity_closed');
    for (const n of ['Mowgli', 'Gris', 'Akru']) {
      const m = await s.member(n);
      assert.deepEqual([m.ownAmount, m.dues[0].amount], [null, 10000], n);
    }
  });

  test('a member set to 0 € owes nothing: no dues are generated for them, those not paid yet leave the books, and an amount set again makes them due', async () => {
    const s = await withEmails();
    const setAmount = amountOf(s);
    assert.equal((await setAmount('Mowgli', 0)).status, 200);
    assert.equal((await s.member('Mowgli')).ownAmount, 0);
    const refused = await s.charge('Mowgli', 'Gris');
    assert.deepEqual([refused.status, refused.data.field], [400, 'personIds']);
    assert.deepEqual((await s.books()).entries, []);

    await s.charge('Gris', 'Akru');
    assert.equal((await setAmount('Gris', 0)).status, 200);
    assert.deepEqual((await s.member('Gris')).dues, []);
    assert.deepEqual((await s.books()).entries.map((e) => e.counterpartyName), ['Akru Jungle']);
    assert.equal((await s.preview('Gris')).data.error, 'dues_nothing_due');

    await setAmount('Gris', 3000);
    assert.equal((await s.charge('Gris')).status, 201);
    assert.deepEqual((await s.member('Gris')).dues.map((d) => d.amount), [3000]);
  });

  test('one member’s amount is not below zero, and the unit treasurer’s alone to set', async () => {
    const s = await withEmails({ smtp: false });
    const setAmount = amountOf(s);
    for (const wrong of [-100, 9.5, '60', null]) {
      const refused = await setAmount('Mowgli', wrong);
      assert.deepEqual([refused.status, refused.data.field], [400, 'amount'], `${wrong}`);
    }
    for (const who of ['Bagheera', 'Baloo', 'Mowgli']) assert.equal((await setAmount('Mowgli', 6000, who)).status, 403, who);
    const unknown = await s.call(`/api/dues/years/${s.year.id}/members/999/amount`, { method: 'PATCH', token: s.tokens.Hathi, body: { amount: 6000 } });
    assert.equal(unknown.status, 404);
  });
});

describe('Cotisations: the payments', () => {
  test('what a member pays in solidarity is an income already paid of the unit staff’s books, beside their dues; the year has the total, less what is deleted', async () => {
    const { call, tokens, dues, charge, solidarity, member, books, category, activity } = await withEmails({ smtp: false });
    const total = async (who = 'Bagheera') => (await dues(who)).data.solidarityPaid;
    assert.equal(await total(), 0);
    assert.equal((await solidarity('Mowgli')).data.error, 'dues_not_generated');
    await charge('Mowgli', 'Raksha');
    assert.equal((await solidarity('Mowgli')).status, 201);
    const paid = await solidarity('Raksha', { amount: 2550, date: '2026-10-06' });
    assert.equal(paid.data.solidarityPaid, 3550);
    assert.equal(await total(), 3550);

    const { dues: [due], solidarity: [gift] } = await member('Mowgli');
    assert.equal(due.repaidOn, null, 'their dues are still to pay');
    assert.deepEqual([gift.amount, gift.paidOn], [1000, '2026-10-05']);
    const entry = (await books()).entries.find((e) => e.id === gift.entryId);
    assert.deepEqual(
      [entry.kind, entry.counterpartyName, entry.amount, entry.description, entry.date, entry.repaidOn, entry.activityId, entry.categories],
      ['income', 'Mowgli Jungle', 1000, 'Solidarité 2026-2027', '2026-10-05', '2026-10-05', activity.id, [{ categoryId: category.id, amount: 1000 }]],
    );
    await call(`/api/compta/entries/${gift.entryId}`, { method: 'DELETE', token: tokens.Hathi });
    assert.equal(await total(), 2550);
    assert.deepEqual((await member('Mowgli')).solidarity, []);
  });

  test('a solidarity payment has a day and an amount, and is recorded by the unit treasurer alone, in an activity still open', async () => {
    const { call, tokens, sections, charge, solidarity, activity } = await withEmails({ smtp: false });
    await charge('Mowgli');
    for (const [body, field] of [[{ amount: 0 }, 'amount'], [{ amount: 9.5 }, 'amount'], [{ date: '2026-02-30' }, 'date']]) {
      const refused = await solidarity('Mowgli', body);
      assert.deepEqual([refused.status, refused.data.field], [400, field]);
    }
    for (const who of ['Bagheera', 'Baloo', 'Mowgli']) assert.equal((await solidarity('Mowgli', {}, who)).status, 403, who);
    await call(`/api/compta/sections/${sections.staff}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Hathi, body: { closed: true } });
    assert.equal((await solidarity('Mowgli')).data.error, 'activity_closed');
  });
});

test('the amounts set for one member before it could be 0 € stay', () => {
  const db = new DatabaseSync(':memory:');
  migrate(db, 41);
  db.exec(`INSERT INTO scout_years (id, start_year, created_at) VALUES (1, 2026, 0);
           INSERT INTO people (id, desk_id, first_name, last_name) VALUES (2, '1', 'Mowgli', 'Jungle');
           INSERT INTO dues_amounts (scout_year_id, person_id, amount) VALUES (1, 2, 6000)`);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT * FROM dues_amounts').all().map((a) => Object.values(a)), [[1, 2, 6000]]);
});

test('the text the unit treasurer wrote for the e-mail before there was a reminder stays the e-mail’s', () => {
  const db = new DatabaseSync(':memory:');
  migrate(db, 38);
  db.exec("INSERT INTO dues_template (id, subject, body, updated_at) VALUES (1, 'À payer', '{QR cotisation}', 5)");
  migrate(db);
  assert.deepEqual(db.prepare('SELECT kind, subject, body, updated_at FROM email_templates').all().map((t) => Object.values(t)), [['dues', 'À payer', '{QR cotisation}', 5]]);
});
