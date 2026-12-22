import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { csv, line, raksha } from './desk-file.js';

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
// their brother in the clan; Mang is a scout alone. Hathi keeps the unit staff's books.
async function withUnit() {
  const s = await startUnit(servers);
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
    ),
  );
  await designate('staff', 'Hathi');
  const year = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2026 } })).data;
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
    assert.deepEqual(read.data.rates, { one: 12000, two: 11000, three: 10000, leader: 5000, route: 2500 });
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
    const { call, admin, importDesk, tokens } = await startUnit(servers);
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
    const year = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2026 } })).data;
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
    const rates = { one: 13000, two: 12000, three: 11000, leader: 6000, route: 3000 };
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
    for (const field of ['one', 'two', 'three', 'leader', 'route']) {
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
        ['Chil Milan', 11000, 'Cotisation 2026-2027 : 2 animés de la famille', [{ categoryId: category.id, amount: 11000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Gris Jungle', 10000, 'Cotisation 2026-2027 : 3 animés de la famille', [{ categoryId: category.id, amount: 10000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Mang Chauve-souris', 12000, 'Cotisation 2026-2027', [{ categoryId: category.id, amount: 12000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Mowgli Jungle', 10000, 'Cotisation 2026-2027 : 3 animés de la famille', [{ categoryId: category.id, amount: 10000 }], 'income', '2026-10-01', null, account.id, activity.id],
        ['Raksha Louve', 5000, 'Cotisation 2026-2027 : animateur', [{ categoryId: category.id, amount: 5000 }], 'income', '2026-10-01', null, account.id, activity.id],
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
      [[2500, 'Cotisation 2026-2027 : Route']],
    );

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
});
