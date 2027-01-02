import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { openDb, migrate } from '../server/db.js';
import { line, csv, mowgli, kaa, raksha } from './desk-file.js';
import { UNIT, startUnit } from './unit.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const start = () => startUnit(servers);

const shown = (c) => c.sections.map((s) => [s.branch, s.canWrite]);

describe('Compta: who reads and who keeps which books', () => {
  test('an animateur reads their section’s books and its treasurers keep them; a cub and another section’s animateurs see none', async () => {
    const { designate, compta, people, year } = await start();
    assert.equal((await designate('louveteaux', 'Baloo')).status, 200);
    assert.equal((await people('louveteaux')).find((p) => p.firstName === 'Baloo').treasurer, true);

    assert.deepEqual(shown(await compta('Baloo')), [['louveteaux', true]]);
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
    assert.deepEqual(shown(await compta('Kaa')), [['eclaireurs', false]]);
    assert.deepEqual(await compta('Mowgli'), { years: [year], activities: [], sections: [], unitTreasurer: false, unitStaff: false, linked: true, driveLinked: false });
  });

  test('an account is told whether it is of the unit staff, for its home page: neither a section’s animateur nor an administrator linked to no member is', async () => {
    const { call, admin, tokens } = await start();
    const unitStaff = async (token) => (await call('/api/me', { token })).data.user.unitStaff;
    assert.deepEqual(
      [await unitStaff(tokens.Hathi), await unitStaff(tokens.Bagheera), await unitStaff(tokens.Baloo), await unitStaff(tokens.Mowgli), await unitStaff(admin)],
      [true, true, false, false, false],
    );
  });

  test('an account linked to no member sees no section, an administrator’s too, and is told it is linked to none', async () => {
    const { call, admin, year } = await start();
    assert.deepEqual((await call('/api/compta', { token: admin })).data, { years: [year], activities: [], sections: [], unitTreasurer: false, unitStaff: false, linked: false, driveLinked: false });
  });

  test('a délégué reads their own section’s books only: the role does not put them in the unit staff', async () => {
    const { compta, importDesk } = await start();
    await importDesk(csv(...UNIT, line(raksha, 'unit', 'Délégué', { 'Fonction principale': 'false' })));
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
  });

  test('the unit staff reads every section’s books, its own first then the others by age, and keeps only its own as treasurer', async () => {
    const { designate, compta } = await start();
    await designate('staff', 'Hathi');
    assert.deepEqual(shown(await compta('Hathi')), [['staff', true], ['louveteaux', false], ['eclaireurs', false]]);
    assert.deepEqual(shown(await compta('Bagheera')), [['staff', false], ['louveteaux', false], ['eclaireurs', false]]);
    assert.deepEqual((await compta('Bagheera')).sections.map((s) => s.member), [true, false, false]);
    assert.deepEqual((await compta('Kaa')).sections.map((s) => s.member), [true]);
  });

  test('a member of two sections reads first the one they keep the books of, whatever its age', async () => {
    const { designate, compta, importDesk } = await start();
    await importDesk(csv(...UNIT, line(raksha, 'troupe', 'Animateur', { 'Fonction principale': 'false' })));
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false], ['eclaireurs', false]]);
    await designate('eclaireurs', 'Raksha');
    assert.deepEqual(shown(await compta('Raksha')), [['eclaireurs', true], ['louveteaux', false]]);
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
    const others = UNIT.filter((l) => !l.startsWith(raksha['ID Membre']));
    await importDesk(csv(...others, line(raksha, 'meute', 'Scout')));
    assert.deepEqual(shown(await compta('Raksha')), []);
    await importDesk(csv(...UNIT));
    assert.deepEqual(shown(await compta('Raksha')), [['louveteaux', false]]);
  });
});

describe('Compta: bank accounts', () => {
  const meuteAccount = { name: 'Compte de la meute', holder: 'Unité scoute 99e', iban: 'be68 5390 0754 7034', openingBalance: 0 };

  // A section's page lists its bank accounts, whatever the scout year.
  async function withAccounts() {
    const s = await start();
    const { year } = s;
    const page = async (who, branch) =>
      (await s.call(`/api/compta/sections/${s.sections[branch]}/years/${year.id}/entries`, { token: s.tokens[who] })).data;
    return { ...s, page };
  }

  test('a unit staff treasurer records a section’s bank account, which all its readers see, the Compta saying which sections have one', async () => {
    const { call, sections, designate, compta, page, tokens } = await withAccounts();
    await designate('staff', 'Hathi');
    assert.equal((await compta('Hathi')).unitTreasurer, true);
    const made = await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
      method: 'POST',
      token: tokens.Hathi,
      body: meuteAccount,
    });
    assert.equal(made.status, 201);
    assert.deepEqual(made.data, {
      id: made.data.id,
      name: 'Compte de la meute',
      holder: 'Unité scoute 99e',
      iban: 'BE68539007547034',
      isDefault: true,
      openingBalance: 0,
    });

    for (const who of ['Raksha', 'Bagheera', 'Hathi']) {
      const meute = await page(who, 'louveteaux');
      assert.deepEqual(meute.bankAccounts, [made.data], who);
      assert.equal(meute.unitTreasurer, who === 'Hathi', who);
    }
    assert.deepEqual((await page('Kaa', 'eclaireurs')).bankAccounts, []);
    assert.deepEqual((await compta('Hathi')).sections.map((s) => [s.branch, s.hasBankAccount]), [['staff', false], ['louveteaux', true], ['eclaireurs', false]]);

    const edited = await call(`/api/compta/bank-accounts/${made.data.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Meute', holder: 'Meute Fleur Rouge', iban: 'BE71 0961 2345 6769', openingBalance: -2550 },
    });
    assert.deepEqual(edited.data, {
      id: made.data.id,
      name: 'Meute',
      holder: 'Meute Fleur Rouge',
      iban: 'BE71096123456769',
      isDefault: true,
      openingBalance: -2550,
    });
    assert.equal((await call(`/api/compta/bank-accounts/${made.data.id}`, { method: 'DELETE', token: tokens.Hathi })).status, 200);
    assert.deepEqual((await page('Raksha', 'louveteaux')).bankAccounts, []);
  });

  test('a section’s treasurer and the rest of the unit staff cannot record bank accounts', async () => {
    const { call, sections, designate, compta, tokens } = await start();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    for (const who of ['Baloo', 'Bagheera']) {
      assert.equal((await compta(who)).unitTreasurer, false, who);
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
    const wrong = await add('louveteaux', { ...meuteAccount, iban: 'BE68 5390 0754 7035' });
    assert.deepEqual([wrong.status, wrong.data], [400, { error: 'invalid', field: 'iban' }]);
    await add('louveteaux', meuteAccount);
    const again = await add('eclaireurs', { ...meuteAccount, name: 'Troupe', iban: 'BE68539007547034' });
    assert.deepEqual([again.status, again.data.error], [409, 'iban_taken']);
  });

  test('a bank account names its holder, in 70 characters at most', async () => {
    const { call, sections, designate, tokens } = await start();
    await designate('staff', 'Hathi');
    const add = (body) => call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, { method: 'POST', token: tokens.Hathi, body });
    for (const holder of [undefined, null, ' ', 'x'.repeat(71)]) {
      const tried = await add({ ...meuteAccount, holder });
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field: 'holder' }], String(holder));
    }
    assert.equal((await add({ ...meuteAccount, holder: 'x'.repeat(70) })).status, 201);
  });
});

describe('Compta: activities by scout year and section', () => {
  async function withYear() {
    const s = await start();
    const { year } = s;
    const forSection = (who, branch, name, yearId = year.id) =>
      s.call(`/api/compta/sections/${s.sections[branch]}/activities`, { method: 'POST', token: s.tokens[who], body: { yearId, name } });
    const common = (who, name, branches) =>
      s.call('/api/compta/activities', {
        method: 'POST',
        token: s.tokens[who],
        body: { yearId: year.id, name, sectionIds: branches.map((b) => s.sections[b]) },
      });
    const listed = async (who) => (await s.compta(who)).activities.map((a) => [a.name, a.common, a.canEdit]);
    return { ...s, year, forSection, common, listed };
  }

  test('the scout years are listed in the Compta, from the latest', async () => {
    const { call, admin, compta, year } = await withYear();
    await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } });
    assert.deepEqual((await compta('Raksha')).years.map((y) => y.startYear), [2027, 2026]);
    assert.deepEqual((await compta('Raksha')).years[1], { id: year.id, startYear: 2026, current: true });
  });

  test('a section’s treasurer defines its activities for a scout year, which its animateurs read; another section’s do not see them', async () => {
    const { designate, forSection, listed, year, sections, compta } = await withYear();
    await designate('louveteaux', 'Baloo');
    const made = await forSection('Baloo', 'louveteaux', '  Week-end de meute ');
    assert.equal(made.status, 201);
    assert.deepEqual(made.data, { id: made.data.id, yearId: year.id, name: 'Week-end de meute', common: false, sectionIds: [sections.louveteaux], closedSectionIds: [] });

    assert.deepEqual(await listed('Baloo'), [['Week-end de meute', false, true]]);
    assert.deepEqual(await listed('Raksha'), [['Week-end de meute', false, false]]);
    assert.deepEqual(await listed('Kaa'), []);
    assert.deepEqual(await listed('Bagheera'), [['Week-end de meute', false, false]]);
    assert.deepEqual((await compta('Mowgli')).activities, []);
  });

  test('only a section’s treasurer defines, renames or deletes its activities', async () => {
    const { call, designate, forSection, tokens } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    for (const who of ['Raksha', 'Kaa', 'Hathi']) {
      assert.deepEqual((await forSection(who, 'louveteaux', 'Camp')).data, { error: 'forbidden' }, who);
    }
    const { id } = (await forSection('Baloo', 'louveteaux', 'Camp')).data;
    const renamed = await call(`/api/compta/activities/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { name: 'Grand camp' } });
    assert.equal(renamed.data.name, 'Grand camp');
    const byOther = await call(`/api/compta/activities/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'Camp' } });
    assert.deepEqual([byOther.status, byOther.data.error], [403, 'forbidden']);
    assert.equal((await call(`/api/compta/activities/${id}`, { method: 'DELETE', token: tokens.Raksha })).status, 403);
    assert.equal((await call(`/api/compta/activities/${id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
  });

  test('a unit staff treasurer enters a common activity for the sections they choose, which only they change', async () => {
    const { call, designate, common, listed, tokens, sections } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    assert.equal((await common('Baloo', 'Souper d’unité', ['louveteaux'])).status, 403);
    assert.equal((await common('Bagheera', 'Souper d’unité', ['louveteaux'])).status, 403);
    const made = await common('Hathi', 'Souper d’unité', ['louveteaux', 'staff']);
    assert.equal(made.status, 201);
    assert.equal(made.data.common, true);

    assert.deepEqual(await listed('Baloo'), [['Souper d’unité', true, false]]);
    assert.deepEqual(await listed('Kaa'), []);
    assert.deepEqual(await listed('Hathi'), [['Souper d’unité', true, true]]);
    const byBaloo = await call(`/api/compta/activities/${made.data.id}`, { method: 'DELETE', token: tokens.Baloo });
    assert.equal(byBaloo.status, 403);

    const moved = await call(`/api/compta/activities/${made.data.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.eclaireurs] },
    });
    assert.deepEqual(moved.data.sectionIds, [sections.louveteaux, sections.eclaireurs]);
    assert.deepEqual(await listed('Kaa'), [['Souper d’unité', true, false]]);
    const none = await call(`/api/compta/activities/${made.data.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Souper d’unité', sectionIds: [] },
    });
    assert.deepEqual(none.data, { error: 'invalid', field: 'sectionIds' });
  });

  test('a section lists two activities of the same name only in different scout years', async () => {
    const { call, admin, designate, forSection, common } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('eclaireurs', 'Kaa');
    await designate('staff', 'Hathi');
    await forSection('Baloo', 'louveteaux', 'Camp');
    assert.equal((await forSection('Kaa', 'eclaireurs', 'camp')).status, 201);
    const again = await forSection('Baloo', 'louveteaux', 'CAMP');
    assert.deepEqual([again.status, again.data.error], [409, 'activity_name_taken']);
    assert.equal((await common('Hathi', 'Camp', ['staff', 'eclaireurs'])).status, 409);
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    assert.equal((await forSection('Baloo', 'louveteaux', 'Camp', next.id)).status, 201);
    assert.deepEqual((await forSection('Baloo', 'louveteaux', 'Camp', 999)).data, { error: 'invalid', field: 'yearId' });
  });

  test('a scout year with activities is not deleted; a deleted section takes its own activities with it', async () => {
    const { call, admin, designate, forSection, common, year, sections, listed } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    await forSection('Baloo', 'louveteaux', 'Camp');
    await common('Hathi', 'Souper d’unité', ['louveteaux', 'staff']);
    const years = (await call('/api/admin/years', { token: admin })).data.years;
    assert.deepEqual(years, [{ id: year.id, startYear: 2026, current: true, activities: 2, members: 6 }]);
    const refused = await call(`/api/admin/years/${year.id}`, { method: 'DELETE', token: admin });
    assert.deepEqual([refused.status, refused.data.error], [409, 'scout_year_in_use']);

    await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.deepEqual(await listed('Hathi'), [['Souper d’unité', true, true]]);
  });

  test('a unit staff treasurer copies the common activities of one scout year to another, with their sections, those already there kept', async () => {
    const { call, admin, designate, common, forSection, year, sections, tokens, compta } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    await common('Hathi', 'Souper d’unité', ['louveteaux', 'staff']);
    await common('Hathi', 'Week-end d’unité', ['louveteaux', 'eclaireurs', 'staff']);
    await forSection('Baloo', 'louveteaux', 'Camp');
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    await forSection('Baloo', 'louveteaux', 'Souper d’unité', next.id);

    const copy = (who, body) => call('/api/compta/activities/copy', { method: 'POST', token: tokens[who], body });
    assert.equal((await copy('Baloo', { fromYearId: year.id, toYearId: next.id })).status, 403);
    const done = await copy('Hathi', { fromYearId: year.id, toYearId: next.id });
    assert.deepEqual(done.data, { copied: ['Week-end d’unité'], kept: ['Souper d’unité'] });
    const inNext = (await compta('Hathi')).activities.filter((a) => a.yearId === next.id);
    assert.deepEqual(
      inNext.map((a) => [a.name, a.common, a.sectionIds]),
      [
        ['Souper d’unité', false, [sections.louveteaux]],
        ['Week-end d’unité', true, [sections.louveteaux, sections.eclaireurs, sections.staff]],
      ],
    );

    const again = await copy('Hathi', { fromYearId: year.id, toYearId: next.id });
    assert.deepEqual(again.data, { copied: [], kept: ['Souper d’unité', 'Week-end d’unité'] });
    const same = await copy('Hathi', { fromYearId: year.id, toYearId: year.id });
    assert.deepEqual(same.data, { error: 'invalid', field: 'toYearId' });
  });

  test('a section’s treasurer puts its activities of the year in order, the common ones too, for that section and year only; one added since comes last', async () => {
    const { call, admin, designate, forSection, common, year, sections, tokens } = await withYear();
    await designate('louveteaux', 'Baloo');
    await designate('eclaireurs', 'Kaa');
    await designate('staff', 'Hathi');
    const supper = (await common('Hathi', 'Souper d’unité', ['louveteaux', 'eclaireurs'])).data;
    const camp = (await forSection('Baloo', 'louveteaux', 'Camp')).data;
    const hike = (await forSection('Baloo', 'louveteaux', 'Hike')).data;
    const ofTroupe = (await forSection('Kaa', 'eclaireurs', 'Camp')).data;
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    for (const name of ['Hike', 'Camp']) await forSection('Baloo', 'louveteaux', name, next.id);

    const listed = async (who, branch, yearId = year.id) =>
      (await call(`/api/compta/sections/${sections[branch]}/years/${yearId}/entries`, { token: tokens[who] })).data.activities.map((a) => a.name);
    const order = (who, activityIds) =>
      call(`/api/compta/sections/${sections.louveteaux}/years/${year.id}/activities/order`, { method: 'PATCH', token: tokens[who], body: { activityIds } });
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Camp', 'Hike', 'Souper d’unité']);

    assert.equal((await order('Baloo', [supper.id, hike.id, camp.id])).status, 200);
    assert.deepEqual(await listed('Raksha', 'louveteaux'), ['Souper d’unité', 'Hike', 'Camp']);
    assert.deepEqual(await listed('Kaa', 'eclaireurs'), ['Camp', 'Souper d’unité']);
    assert.deepEqual(await listed('Baloo', 'louveteaux', next.id), ['Camp', 'Hike']);

    await forSection('Baloo', 'louveteaux', 'Bivouac');
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Souper d’unité', 'Hike', 'Camp', 'Bivouac']);

    for (const who of ['Raksha', 'Kaa', 'Hathi']) assert.equal((await order(who, [camp.id, hike.id])).status, 403, who);
    for (const ids of [[camp.id, camp.id], [camp.id, ofTroupe.id], [], undefined]) {
      assert.deepEqual((await order('Baloo', ids)).data, { error: 'invalid', field: 'activityIds' });
    }
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Souper d’unité', 'Hike', 'Camp', 'Bivouac']);
  });
});

describe('Compta: the order of the common activities', () => {
  async function withCommon() {
    const s = await start();
    const { call, tokens, sections, year, designate } = s;
    await designate('louveteaux', 'Baloo');
    await designate('eclaireurs', 'Kaa');
    await designate('staff', 'Hathi');
    const add = async (who, path, body) => (await call(`/api/compta/${path}`, { method: 'POST', token: tokens[who], body: { yearId: year.id, ...body } })).data;
    const both = [sections.louveteaux, sections.eclaireurs];
    const hike = await add('Hathi', 'activities', { name: 'Hike d’unité', sectionIds: both });
    const supper = await add('Hathi', 'activities', { name: 'Souper d’unité', sectionIds: both });
    const camp = await add('Baloo', `sections/${sections.louveteaux}/activities`, { name: 'Camp' });
    const listed = async (who, branch, yearId = year.id) =>
      (await call(`/api/compta/sections/${sections[branch]}/years/${yearId}/entries`, { token: tokens[who] })).data.activities.map((a) => a.name);
    const order = (who, activityIds) => call(`/api/compta/years/${year.id}/activities/order`, { method: 'PATCH', token: tokens[who], body: { activityIds } });
    return { ...s, add, hike, supper, camp, listed, order };
  }

  test('a unit staff treasurer orders the common activities of a year: a section has them so, before its own, until its treasurer orders them all', async () => {
    const { call, tokens, sections, year, compta, add, hike, supper, camp, listed, order } = await withCommon();
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Camp', 'Hike d’unité', 'Souper d’unité']);

    assert.equal((await order('Hathi', [supper.id, hike.id])).status, 200);
    assert.deepEqual((await compta('Hathi')).activities.filter((a) => a.common).map((a) => a.name), ['Souper d’unité', 'Hike d’unité']);
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Souper d’unité', 'Hike d’unité', 'Camp']);
    assert.deepEqual(await listed('Kaa', 'eclaireurs'), ['Souper d’unité', 'Hike d’unité']);

    await call(`/api/compta/sections/${sections.louveteaux}/years/${year.id}/activities/order`, { method: 'PATCH', token: tokens.Baloo, body: { activityIds: [camp.id, supper.id, hike.id] } });
    await order('Hathi', [hike.id, supper.id]);
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Camp', 'Souper d’unité', 'Hike d’unité']);
    assert.deepEqual(await listed('Kaa', 'eclaireurs'), ['Hike d’unité', 'Souper d’unité']);

    await add('Hathi', 'activities', { name: 'Fête d’unité', sectionIds: [sections.louveteaux, sections.eclaireurs] });
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Camp', 'Souper d’unité', 'Hike d’unité', 'Fête d’unité']);
    assert.deepEqual(await listed('Kaa', 'eclaireurs'), ['Hike d’unité', 'Souper d’unité', 'Fête d’unité']);
  });

  test('only a unit staff treasurer orders the common activities, and only those of the year', async () => {
    const { hike, supper, camp, listed, order } = await withCommon();
    for (const who of ['Baloo', 'Raksha', 'Bagheera']) assert.equal((await order(who, [supper.id, hike.id])).status, 403, who);
    for (const ids of [[supper.id, camp.id], [supper.id, supper.id], [], undefined]) {
      assert.deepEqual((await order('Hathi', ids)).data, { error: 'invalid', field: 'activityIds' });
    }
    assert.deepEqual(await listed('Kaa', 'eclaireurs'), ['Hike d’unité', 'Souper d’unité']);
  });

  test('the common activities copied to another year keep their order, and so does one split into one per section', async () => {
    const { call, admin, tokens, sections, year, hike, supper, listed, order } = await withCommon();
    await order('Hathi', [supper.id, hike.id]);
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    const copied = await call('/api/compta/activities/copy', { method: 'POST', token: tokens.Hathi, body: { fromYearId: year.id, toYearId: next.id } });
    assert.deepEqual(copied.data, { copied: ['Souper d’unité', 'Hike d’unité'], kept: [] });
    assert.deepEqual(await listed('Kaa', 'eclaireurs', next.id), ['Souper d’unité', 'Hike d’unité']);

    const entered = await call(`/api/compta/sections/${sections.louveteaux}/entries`, {
      method: 'POST',
      token: tokens.Baloo,
      body: {
        kind: 'expense',
        date: '2026-10-03',
        amount: 4250,
        activityId: supper.id,
        categories: [{ categoryId: null, amount: 4250 }],
        description: 'Courses du souper',
        counterpartyId: null,
        repaidOn: null,
        bankAccountId: null,
      },
    });
    assert.equal(entered.status, 201);
    assert.equal((await call(`/api/compta/activities/${supper.id}/split`, { method: 'POST', token: tokens.Hathi, body: {} })).status, 200);
    assert.deepEqual(await listed('Baloo', 'louveteaux'), ['Souper d’unité', 'Hike d’unité', 'Camp']);
  });
});

describe('Compta: categories of expenses and of income', () => {
  const add = (call, token, kind, name) => call('/api/compta/categories', { method: 'POST', token, body: { kind, name } });
  const listed = async (call, token) =>
    (await call('/api/compta/categories', { token })).data.categories.map((c) => [c.kind, c.name]);

  test('a unit staff treasurer defines the unit’s categories of expenses and of income, which every member reads', async () => {
    const { call, designate, tokens } = await start();
    await designate('staff', 'Hathi');
    const food = await add(call, tokens.Hathi, 'expense', '  Nourriture / boissons ');
    assert.equal(food.status, 201);
    assert.deepEqual(food.data, { id: food.data.id, kind: 'expense', name: 'Nourriture / boissons' });
    await add(call, tokens.Hathi, 'expense', 'assurance');
    await add(call, tokens.Hathi, 'income', 'Cotisations');

    for (const who of ['Hathi', 'Raksha', 'Mowgli']) {
      assert.deepEqual(
        await listed(call, tokens[who]),
        [['expense', 'assurance'], ['income', 'Cotisations'], ['expense', 'Nourriture / boissons']],
        who,
      );
    }
    assert.equal((await call('/api/compta/categories', { token: tokens.Hathi })).data.unitTreasurer, true);
    assert.equal((await call('/api/compta/categories', { token: tokens.Raksha })).data.unitTreasurer, false);
  });

  test('a unit staff treasurer renames and deletes a category; a section’s treasurer and the rest of the unit staff cannot', async () => {
    const { call, designate, tokens } = await start();
    await designate('staff', 'Hathi');
    await designate('louveteaux', 'Baloo');
    for (const who of ['Baloo', 'Bagheera']) {
      assert.deepEqual((await add(call, tokens[who], 'expense', 'Assurance')).data, { error: 'forbidden' }, who);
    }
    const { id } = (await add(call, tokens.Hathi, 'expense', 'Assurance')).data;
    const byBaloo = await call(`/api/compta/categories/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { name: 'Assurances' } });
    assert.equal(byBaloo.status, 403);
    assert.equal((await call(`/api/compta/categories/${id}`, { method: 'DELETE', token: tokens.Bagheera })).status, 403);

    const renamed = await call(`/api/compta/categories/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'Assurances' } });
    assert.deepEqual(renamed.data, { id, kind: 'expense', name: 'Assurances' });
    assert.equal((await call(`/api/compta/categories/${id}`, { method: 'DELETE', token: tokens.Hathi })).status, 200);
    assert.deepEqual(await listed(call, tokens.Hathi), []);
    assert.equal((await call(`/api/compta/categories/${id}`, { method: 'DELETE', token: tokens.Hathi })).status, 404);
  });

  test('a list holds a name once, whatever its capitals, but the same name may be both an expense and an income', async () => {
    const { call, designate, tokens } = await start();
    await designate('staff', 'Hathi');
    await add(call, tokens.Hathi, 'expense', 'Divers');
    const again = await add(call, tokens.Hathi, 'expense', 'DIVERS');
    assert.deepEqual([again.status, again.data.error], [409, 'category_name_taken']);
    assert.equal((await add(call, tokens.Hathi, 'income', 'Divers')).status, 201);

    const { id } = (await add(call, tokens.Hathi, 'expense', 'Matériel d’animation')).data;
    const clash = await call(`/api/compta/categories/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'divers' } });
    assert.deepEqual([clash.status, clash.data.error], [409, 'category_name_taken']);
    const recased = await call(`/api/compta/categories/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'matériel d’animation' } });
    assert.equal(recased.data.name, 'matériel d’animation');

    assert.deepEqual((await add(call, tokens.Hathi, 'gift', 'Dons')).data, { error: 'invalid', field: 'kind' });
    assert.deepEqual((await add(call, tokens.Hathi, 'income', '  ')).data, { error: 'invalid', field: 'name' });
  });
});

describe('Compta: a section’s expenses and income', () => {
  async function withBooks() {
    const s = await start();
    await s.designate('louveteaux', 'Baloo');
    await s.designate('staff', 'Hathi');
    const { year } = s;
    const camp = (await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities`, {
      method: 'POST',
      token: s.tokens.Baloo,
      body: { yearId: year.id, name: 'Camp' },
    })).data;
    const category = async (kind, name) =>
      (await s.call('/api/compta/categories', { method: 'POST', token: s.tokens.Hathi, body: { kind, name } })).data;
    const food = await category('expense', 'Nourriture / boissons');
    const tickets = await category('expense', 'Ticket d’entrée');
    const dues = await category('income', 'Cotisations');
    // As the app sends it.
    const expense = {
      kind: 'expense',
      date: '2026-10-03',
      amount: 4250,
      activityId: camp.id,
      categories: [{ categoryId: null, amount: 4250 }],
      description: 'Courses du samedi',
      counterpartyId: null,
      repaidOn: null,
      bankAccountId: null,
    };
    const enter = (who, body, branch = 'louveteaux') =>
      s.call(`/api/compta/sections/${s.sections[branch]}/entries`, { method: 'POST', token: s.tokens[who], body });
    const books = (who, branch = 'louveteaux', yearId = year.id) =>
      s.call(`/api/compta/sections/${s.sections[branch]}/years/${yearId}/entries`, { token: s.tokens[who] });
    return { ...s, year, camp, food, tickets, dues, expense, enter, books };
  }

  test('a section’s treasurer enters an expense, its category « Autre » being none of the unit’s, which the section’s readers see', async () => {
    const { enter, books, expense, camp, sections, year } = await withBooks();
    const made = await enter('Baloo', expense);
    assert.equal(made.status, 201);
    const { kind, ...fields } = expense;
    const entry = { id: made.data.id, sectionId: sections.louveteaux, kind, ...fields, counterpartyName: null, personId: null, partyId: null, dueOn: null, batchId: null, receipts: 0, receiptIds: [] };
    assert.deepEqual(made.data, entry);

    for (const who of ['Baloo', 'Raksha', 'Hathi']) {
      const { data } = await books(who);
      assert.deepEqual(data.entries, [entry], who);
      assert.equal(data.canWrite, who === 'Baloo', who);
      assert.deepEqual(data.activities.map((a) => a.id), [camp.id]);
      assert.deepEqual([data.section.id, data.year], [sections.louveteaux, { id: year.id, startYear: 2026, current: true }]);
    }
    assert.equal((await books('Kaa')).status, 403);
  });

  test('the Compta gives each section’s income and expenses of each scout year, to all its readers', async () => {
    const { call, admin, enter, expense, compta, sections, tokens, year } = await withBooks();
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    const nextCamp = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, {
      method: 'POST',
      token: tokens.Baloo,
      body: { yearId: next.id, name: 'Camp' },
    })).data;
    await enter('Baloo', expense);
    await enter('Baloo', { ...expense, amount: 750, categories: [{ categoryId: null, amount: 750 }] });
    await enter('Baloo', { ...expense, kind: 'income', amount: 12000, categories: [{ categoryId: null, amount: 12000 }] });
    await enter('Baloo', { ...expense, activityId: nextCamp.id, date: '2027-10-02' });

    const meute = [
      { yearId: next.id, income: 0, expenses: 4250 },
      { yearId: year.id, income: 12000, expenses: 5000 },
    ];
    const none = [
      { yearId: next.id, income: 0, expenses: 0 },
      { yearId: year.id, income: 0, expenses: 0 },
    ];
    for (const who of ['Baloo', 'Raksha']) assert.deepEqual((await compta(who)).sections.map((s) => s.totals), [meute], who);
    assert.deepEqual((await compta('Hathi')).sections.map((s) => [s.branch, s.totals]), [['staff', none], ['louveteaux', meute], ['eclaireurs', none]]);
  });

  test('an expense split among several categories has their amounts add up to its own', async () => {
    const { enter, books, expense, food, tickets, dues } = await withBooks();
    const split = { ...expense, categories: [{ categoryId: food.id, amount: 3000 }, { categoryId: tickets.id, amount: 1250 }] };
    assert.equal((await enter('Baloo', split)).status, 201);
    assert.deepEqual((await books('Baloo')).data.entries[0].categories, split.categories);

    for (const categories of [
      [{ categoryId: food.id, amount: 3000 }, { categoryId: tickets.id, amount: 1000 }],
      [{ categoryId: food.id, amount: 3000 }, { categoryId: food.id, amount: 1250 }],
      [{ categoryId: dues.id, amount: 4250 }],
      [{ categoryId: null, amount: 4250 }, { categoryId: food.id, amount: 0 }],
      [],
    ]) {
      assert.deepEqual((await enter('Baloo', { ...expense, categories })).data, { error: 'invalid', field: 'categories' }, JSON.stringify(categories));
    }
  });

  test('an expense advanced by a creditor, a member or someone from outside, says when they were repaid; without one, no repayment date', async () => {
    const { call, enter, books, expense, tokens, people } = await withBooks();
    const raksha = (await people('louveteaux')).find((p) => p.firstName === 'Raksha');
    const creditor = (body, who = 'Baloo') => call('/api/compta/counterparties', { method: 'POST', token: tokens[who], body });
    const member = await creditor({ kind: 'expense', personId: raksha.id, name: 'Raksha Louve', email: 'raksha@example.be', iban: 'be71 0961 2345 6769' });
    assert.equal(member.status, 201);
    assert.deepEqual(member.data, { id: member.data.id, kind: 'expense', personId: raksha.id, name: 'Raksha Louve', email: 'raksha@example.be', iban: 'BE71096123456769' });
    const outside = await creditor({ kind: 'expense', personId: null, name: 'Boulangerie Dupont', email: null, iban: null });
    assert.equal(outside.status, 201);

    const advanced = await enter('Baloo', { ...expense, counterpartyId: member.data.id });
    assert.deepEqual([advanced.data.counterpartyId, advanced.data.counterpartyName, advanced.data.repaidOn], [member.data.id, 'Raksha Louve', null]);
    const repaid = await call(`/api/compta/entries/${advanced.data.id}`, {
      method: 'PATCH',
      token: tokens.Baloo,
      body: { ...expense, counterpartyId: member.data.id, repaidOn: '2026-10-10' },
    });
    assert.equal(repaid.data.repaidOn, '2026-10-10');
    const read = (await books('Raksha')).data;
    assert.deepEqual([read.entries[0].counterpartyName, read.entries[0].repaidOn], ['Raksha Louve', '2026-10-10']);
    assert.deepEqual(read.counterparties, [], 'their e-mail addresses and accounts are the treasurers’');
    assert.deepEqual(
      (await books('Baloo')).data.counterparties.filter((c) => c.kind === 'expense').map((c) => [c.name, c.id !== null]),
      [['Boulangerie Dupont', true], ['Raksha Louve', true], ['Baloo Ours', false]],
    );

    assert.deepEqual((await enter('Baloo', { ...expense, repaidOn: '2026-10-10' })).data, { error: 'invalid', field: 'repaidOn' });
    assert.deepEqual((await enter('Baloo', { ...expense, counterpartyId: 999 })).data, { error: 'invalid', field: 'counterpartyId' });
  });

  test('a member is one creditor and one debtor at most; a creditor has a name, and maybe a valid e-mail address and IBAN; any treasurer keeps them', async () => {
    const { call, tokens, people } = await withBooks();
    const raksha = (await people('louveteaux')).find((p) => p.firstName === 'Raksha');
    const creditor = (body, who = 'Baloo') => call('/api/compta/counterparties', { method: 'POST', token: tokens[who], body });
    const valid = { kind: 'expense', personId: null, name: 'Akela', email: null, iban: null };
    assert.equal((await creditor(valid, 'Raksha')).status, 403);
    assert.equal((await creditor(valid, 'Hathi')).status, 201);
    assert.equal((await creditor({ ...valid, personId: raksha.id })).status, 201);
    assert.deepEqual((await creditor({ ...valid, personId: raksha.id })).data, { error: 'counterparty_taken' });
    assert.equal((await creditor({ ...valid, kind: 'income', personId: raksha.id })).status, 201, 'a debtor too');
    for (const [field, value] of [['kind', 'gift'], ['name', ' '], ['email', 'raksha'], ['iban', 'BE68 5390 0754 7035'], ['personId', 999]]) {
      assert.deepEqual((await creditor({ ...valid, [field]: value })).data, { error: 'invalid', field }, field);
    }
    const { id } = (await creditor(valid)).data;
    const edited = await call(`/api/compta/counterparties/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { name: 'Akela', email: 'akela@example.be', iban: 'BE68539007547034' } });
    assert.deepEqual(edited.data, { id, kind: 'expense', personId: null, name: 'Akela', email: 'akela@example.be', iban: 'BE68539007547034' });
    assert.equal((await call(`/api/compta/counterparties/${id}`, { method: 'PATCH', token: tokens.Raksha, body: { name: 'Akela', email: null, iban: null } })).status, 403);

    assert.equal((await call('/api/compta/people', { token: tokens.Raksha })).status, 403);
    const listed = (await call('/api/compta/people', { token: tokens.Baloo })).data.people;
    assert.ok(listed.some((p) => p.id === raksha.id && p.email === raksha.email));
  });

  test('an entry is paid or received in cash or through one of its section’s bank accounts; its first account is its default until another is chosen', async () => {
    const { call, enter, books, expense, sections, tokens } = await withBooks();
    const account = async (branch, name, iban) =>
      (await call(`/api/compta/sections/${sections[branch]}/bank-accounts`, { method: 'POST', token: tokens.Hathi, body: { name, holder: 'Unité scoute 99e', iban, openingBalance: 0 } })).data;
    const current = await account('louveteaux', 'Compte courant', 'BE68539007547034');
    const savings = await account('louveteaux', 'Épargne', 'BE71096123456769');
    const troupe = await account('eclaireurs', 'Troupe', 'BE62510007547061');
    assert.deepEqual([current.isDefault, savings.isDefault, troupe.isDefault], [true, false, true]);

    assert.equal((await call(`/api/compta/bank-accounts/${savings.id}/default`, { method: 'POST', token: tokens.Baloo })).status, 403);
    assert.equal((await call(`/api/compta/bank-accounts/${savings.id}/default`, { method: 'POST', token: tokens.Hathi })).status, 200);
    assert.deepEqual((await books('Baloo')).data.bankAccounts.map((a) => [a.id, a.isDefault]), [[current.id, false], [savings.id, true]]);

    const paid = await enter('Baloo', { ...expense, bankAccountId: savings.id });
    assert.equal(paid.data.bankAccountId, savings.id);
    assert.deepEqual((await enter('Baloo', { ...expense, bankAccountId: troupe.id })).data, { error: 'invalid', field: 'bankAccountId' });
    const used = await call(`/api/compta/bank-accounts/${savings.id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual([used.status, used.data.error], [409, 'bank_account_in_use']);

    await call(`/api/compta/entries/${paid.data.id}`, { method: 'DELETE', token: tokens.Baloo });
    assert.equal((await call(`/api/compta/bank-accounts/${savings.id}`, { method: 'DELETE', token: tokens.Hathi })).status, 200);
    assert.deepEqual((await books('Baloo')).data.bankAccounts.map((a) => [a.name, a.isDefault]), [['Compte courant', true]]);
  });

  test('the books give what the cash and each account hold, today or at the end of a year over, an advanced expense or a due income counting once repaid', async () => {
    const { call, enter, books, expense, dues, sections, tokens, admin } = await withBooks();
    const account = async (name, iban) =>
      (await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, { method: 'POST', token: tokens.Hathi, body: { name, holder: 'Unité scoute 99e', iban, openingBalance: 0 } })).data;
    const current = await account('Compte courant', 'BE68539007547034');
    const camp = await account('Compte camp', 'BE71096123456769');
    const counterparty = async (kind) =>
      (await call('/api/compta/counterparties', { method: 'POST', token: tokens.Baloo, body: { kind, personId: null, name: 'Akela', email: null, iban: null } })).data.id;
    const creditor = await counterparty('expense');
    const debtor = await counterparty('income');
    const income = { ...expense, kind: 'income', amount: 10000, categories: [{ categoryId: dues.id, amount: 10000 }], bankAccountId: current.id };
    const move = (date, amount, fromAccountId, toAccountId) =>
      call(`/api/compta/sections/${sections.louveteaux}/transfers`, {
        method: 'POST',
        token: tokens.Baloo,
        body: { date, amount, fromAccountId, toAccountId, description: null },
      });

    await enter('Baloo', expense);
    await enter('Baloo', income);
    await enter('Baloo', { ...expense, amount: 700, categories: [{ categoryId: null, amount: 700 }], counterpartyId: creditor, bankAccountId: camp.id });
    await enter('Baloo', { ...expense, amount: 1000, categories: [{ categoryId: null, amount: 1000 }], counterpartyId: creditor, repaidOn: '2026-10-10', bankAccountId: camp.id });
    await enter('Baloo', { ...income, counterpartyId: debtor });
    await move('2026-08-15', 300, null, current.id);
    await move('2026-11-01', 2000, null, current.id);

    const { data } = await books('Raksha');
    assert.equal(data.balancesOn, new Date().toISOString().slice(0, 10));
    assert.deepEqual(data.balances, [
      { bankAccountId: null, amount: -4250 - 300 - 2000 },
      { bankAccountId: camp.id, amount: -1000 },
      { bankAccountId: current.id, amount: 10000 + 300 + 2000 },
    ], 'the cash, then the accounts by name');
    const before = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2025 } })).data;
    const earlier = (await books('Raksha', 'louveteaux', before.id)).data;
    assert.equal(earlier.balancesOn, '2026-08-31');
    assert.deepEqual(earlier.balances.map((b) => b.amount), [-300, 0, 300]);

    const cash = (who, body) => call(`/api/compta/sections/${sections.louveteaux}/cash`, { method: 'PATCH', token: tokens[who], body });
    assert.deepEqual((await cash('Hathi', { openingBalance: 15000 })).data, { openingBalance: 15000 });
    await call(`/api/compta/bank-accounts/${camp.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Compte camp', holder: 'Unité scoute 99e', iban: 'BE71096123456769', openingBalance: -2500 },
    });
    const opened = (await books('Raksha', 'louveteaux', before.id)).data;
    assert.equal(opened.cashOpeningBalance, 15000);
    assert.deepEqual(opened.balances.map((b) => b.amount), [15000 - 300, -2500, 300], 'from what they held before the first operation');
  });

  test('only the unit staff’s treasurers set what a section’s cash held at first, in cents, below zero too', async () => {
    const { call, sections, tokens } = await withBooks();
    const cash = (who, openingBalance) =>
      call(`/api/compta/sections/${sections.louveteaux}/cash`, { method: 'PATCH', token: tokens[who], body: { openingBalance } });
    for (const who of ['Baloo', 'Raksha']) assert.equal((await cash(who, 100)).status, 403, who);
    assert.equal((await cash('Hathi', -100)).status, 200);
    for (const value of [1.5, '100', null]) {
      assert.deepEqual((await cash('Hathi', value)).data, { error: 'invalid', field: 'openingBalance' }, String(value));
    }
  });

  test('a section’s treasurer deposits its cash, withdraws it or moves it between its bank accounts; the books of the scout year its date falls in list it', async () => {
    const { call, books, sections, tokens, admin } = await withBooks();
    const account = async (branch, name, iban) =>
      (await call(`/api/compta/sections/${sections[branch]}/bank-accounts`, { method: 'POST', token: tokens.Hathi, body: { name, holder: 'Unité scoute 99e', iban, openingBalance: 0 } })).data;
    const current = await account('louveteaux', 'Compte courant', 'BE68539007547034');
    const camp = await account('louveteaux', 'Compte camp', 'BE71096123456769');
    const troupe = await account('eclaireurs', 'Troupe', 'BE62510007547061');
    const move = (body, who = 'Baloo') =>
      call(`/api/compta/sections/${sections.louveteaux}/transfers`, { method: 'POST', token: tokens[who], body });
    // As the app sends it.
    const deposit = { date: '2026-10-05', amount: 12000, fromAccountId: null, toAccountId: current.id, description: 'Cotisations en espèces' };

    const made = await move(deposit);
    assert.equal(made.status, 201);
    assert.deepEqual(made.data, { id: made.data.id, sectionId: sections.louveteaux, ...deposit });
    const withdrawal = (await move({ ...deposit, date: '2027-08-31', fromAccountId: camp.id, toAccountId: null, description: ' ' })).data;
    assert.equal(withdrawal.description, null, 'its description may be left out');
    const between = (await move({ ...deposit, date: '2026-09-01', fromAccountId: current.id, toAccountId: camp.id, description: null })).data;
    await move({ ...deposit, date: '2027-09-01' });
    for (const who of ['Baloo', 'Raksha', 'Hathi']) {
      assert.deepEqual((await books(who)).data.transfers.map((t) => t.id), [withdrawal.id, made.data.id, between.id], who);
    }

    for (const who of ['Raksha', 'Hathi']) assert.equal((await move(deposit, who)).status, 403, who);
    for (const [field, value] of [
      ['date', '2026-02-30'],
      ['amount', 0],
      ['fromAccountId', troupe.id],
      ['toAccountId', troupe.id],
      ['toAccountId', null],
      ['description', 'x'.repeat(201)],
    ]) {
      assert.deepEqual((await move({ ...deposit, [field]: value })).data, { error: 'invalid', field }, `${field} ${value}`);
    }
    assert.deepEqual((await move({ ...deposit, fromAccountId: current.id })).data, { error: 'invalid', field: 'toAccountId' }, 'from an account to itself');

    const changed = await call(`/api/compta/transfers/${made.data.id}`, { method: 'PATCH', token: tokens.Baloo, body: { ...deposit, amount: 15000, toAccountId: camp.id } });
    assert.deepEqual([changed.data.amount, changed.data.toAccountId], [15000, camp.id]);
    assert.equal((await call(`/api/compta/transfers/${made.data.id}`, { method: 'PATCH', token: tokens.Raksha, body: deposit })).status, 403);
    const used = await call(`/api/compta/bank-accounts/${camp.id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual([used.status, used.data.error], [409, 'bank_account_in_use']);
    const section = await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.deepEqual([section.status, section.data.error], [409, 'section_has_entries']);
    assert.equal((await call(`/api/compta/transfers/${made.data.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 403);
    assert.equal((await call(`/api/compta/transfers/${made.data.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.equal((await call(`/api/compta/transfers/${made.data.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 404);
  });

  test('a section’s treasurer charges an income to each member of the section chosen, due by them, one not yet a debtor becoming one', async () => {
    const { call, tokens, books, expense, dues, people, sections } = await withBooks();
    const meute = await people('louveteaux');
    const id = (firstName) => meute.find((p) => p.firstName === firstName).id;
    const meuteOf = { sectionName: 'MEUTE FLEUR ROUGE' };
    assert.deepEqual((await books('Baloo')).data.members.filter((m) => m.sectionName === meuteOf.sectionName), [
      { id: id('Baloo'), name: 'Baloo Ours', ...meuteOf, leader: true, patrol: null },
      { id: id('Mowgli'), name: 'Mowgli Jungle', ...meuteOf, leader: false, patrol: null },
      { id: id('Raksha'), name: 'Raksha Louve', ...meuteOf, leader: true, patrol: null },
    ], 'its own');
    assert.deepEqual((await books('Raksha')).data.members, [], 'not a treasurer');

    const raksha = (
      await call('/api/compta/counterparties', {
        method: 'POST',
        token: tokens.Baloo,
        body: { kind: 'income', personId: id('Raksha'), name: 'Raksha L.', email: null, iban: null },
      })
    ).data;
    // As the app sends it.
    const { kind, ...fields } = expense;
    const income = { ...fields, date: '2026-11-02', amount: 3500, description: 'Acompte camp', categories: [{ categoryId: dues.id, amount: 3500 }] };
    const charge = (body, who = 'Baloo') => call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, { method: 'POST', token: tokens[who], body });
    const made = await charge({ ...income, personIds: [id('Mowgli'), id('Raksha')] });
    assert.equal(made.status, 201);
    assert.deepEqual(
      made.data.entries.map((e) => [e.kind, e.amount, e.description, e.counterpartyName, e.repaidOn]),
      [
        ['income', 3500, 'Acompte camp', 'Mowgli Jungle', null],
        ['income', 3500, 'Acompte camp', 'Raksha L.', null],
      ],
    );
    const { counterparties, entries } = (await books('Baloo')).data;
    const mowgli = counterparties.find((c) => c.personId === id('Mowgli'));
    assert.deepEqual([mowgli.kind, mowgli.name], ['income', 'Mowgli Jungle']);
    assert.equal(made.data.entries[1].counterpartyId, raksha.id, 'the debtor already there');
    const [first, second] = made.data.entries;
    assert.deepEqual([first.batchId, second.batchId], [first.id, first.id], 'charged together');
    const repaid = await call(`/api/compta/entries/${second.id}`, {
      method: 'PATCH',
      token: tokens.Baloo,
      body: { ...income, counterpartyId: raksha.id, repaidOn: '2026-11-20' },
    });
    assert.deepEqual([repaid.data.repaidOn, repaid.data.batchId], ['2026-11-20', first.id], 'still with the others once repaid');
    assert.equal(entries.length, 2);

    for (const personIds of [[], [id('Mowgli'), id('Mowgli')], undefined]) {
      assert.deepEqual((await charge({ ...income, personIds })).data, { error: 'invalid', field: 'personIds' }, JSON.stringify(personIds));
    }
    assert.deepEqual((await charge({ ...income, counterpartyId: raksha.id, personIds: [id('Mowgli')] })).data, { error: 'invalid', field: 'counterpartyId' });
    assert.equal((await charge({ ...income, personIds: [id('Mowgli')] }, 'Raksha')).status, 403);
    assert.equal((await books('Baloo')).data.entries.length, 2);
  });

  test('a section’s treasurer charges an income to the animateurs of the other sections too, the Route and the unit staff included, but not to their animés', async () => {
    const { call, tokens, importDesk, books, expense, people, sections } = await withBooks();
    const person = (id, firstName, lastName) => ({ 'ID Membre': id, 'Membre : Nom': lastName, 'Membre : Prénom': firstName });
    await importDesk(
      csv(...UNIT, line(person('1000021', 'Shanti', 'Village'), 'troupe'), line(person('1000022', 'Chil', 'Milan'), 'clan', 'Scout')),
    );
    assert.deepEqual(
      (await books('Baloo')).data.members.map((m) => [m.name, m.sectionName, m.leader]),
      [
        ['Baloo Ours', 'MEUTE FLEUR ROUGE', true],
        ['Mowgli Jungle', 'MEUTE FLEUR ROUGE', false],
        ['Raksha Louve', 'MEUTE FLEUR ROUGE', true],
        ['Kaa Python', 'LA TROUPE RANGERS', true],
        ['Chil Milan', 'CLAN DES CIMES', true],
        ['Bagheera Panthère', 'Staff d’unité', true],
        ['Hathi Éléphant', 'Staff d’unité', true],
      ],
    );

    const id = async (branch, firstName) => (await people(branch)).find((p) => p.firstName === firstName).id;
    // As the app sends it.
    const { kind, ...fields } = expense;
    const charge = (personIds) =>
      call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, { method: 'POST', token: tokens.Baloo, body: { ...fields, personIds } });
    const kaa = await id('eclaireurs', 'Kaa');
    assert.deepEqual((await charge([kaa, await id('eclaireurs', 'Shanti')])).data, { error: 'invalid', field: 'personIds' });
    const made = await charge([kaa, await id('staff', 'Hathi')]);
    assert.equal(made.status, 201);
    assert.deepEqual(made.data.entries.map((e) => e.counterpartyName), ['Kaa Python', 'Hathi Éléphant']);
  });

  test('a section’s members are its debtors and its animateurs its creditors, without an id until a treasurer chooses one, which lists it', async () => {
    const { call, tokens, books, people } = await withBooks();
    const meute = await people('louveteaux');
    const id = (firstName) => meute.find((p) => p.firstName === firstName).id;
    const listed = async () => (await books('Baloo')).data.counterparties.map((c) => [c.kind, c.name, c.id !== null]);
    assert.deepEqual(await listed(), [
      ['income', 'Baloo Ours', false],
      ['income', 'Mowgli Jungle', false],
      ['income', 'Raksha Louve', false],
      ['expense', 'Baloo Ours', false],
      ['expense', 'Raksha Louve', false],
    ]);
    assert.deepEqual(
      (await books('Baloo')).data.counterparties.find((c) => c.kind === 'income' && c.personId === id('Mowgli')),
      { id: null, kind: 'income', personId: id('Mowgli'), name: 'Mowgli Jungle', email: 'mowgli@example.be', iban: null },
    );

    // As the app sends it, once the treasurer chose Raksha.
    const made = await call('/api/compta/counterparties', {
      method: 'POST',
      token: tokens.Baloo,
      body: { kind: 'expense', personId: id('Raksha'), name: 'Raksha Louve', email: 'raksha@example.be', iban: null },
    });
    assert.equal(made.status, 201);
    assert.deepEqual(await listed(), [
      ['expense', 'Raksha Louve', true],
      ['income', 'Baloo Ours', false],
      ['income', 'Mowgli Jungle', false],
      ['income', 'Raksha Louve', false],
      ['expense', 'Baloo Ours', false],
    ]);
  });

  test('the books give the totem and the louveteau totem of those a treasurer may choose, and to a reader only of those in its entries', async () => {
    const { call, admin, tokens, enter, books, expense, people } = await withBooks();
    const meute = await people('louveteaux');
    const id = (firstName) => meute.find((p) => p.firstName === firstName).id;
    // As the members module sends it.
    await call(`/api/admin/people/${id('Raksha')}`, { method: 'PATCH', token: admin, body: { cubTotem: 'Chil' } });
    const raksha = (await call('/api/compta/counterparties', {
      method: 'POST',
      token: tokens.Baloo,
      body: { kind: 'expense', personId: id('Raksha'), name: 'Raksha Louve', email: null, iban: null },
    })).data;
    assert.equal((await enter('Baloo', { ...expense, counterpartyId: raksha.id })).data.personId, id('Raksha'));

    assert.deepEqual((await books('Baloo')).data.totems, { [id('Baloo')]: ['Ours brun', 'Akela'], [id('Raksha')]: ['Chil'] });
    const read = (await books('Raksha')).data;
    assert.equal(read.entries[0].personId, id('Raksha'));
    assert.deepEqual(read.totems, { [id('Raksha')]: ['Chil'] });

    const listed = (await call('/api/compta/people', { token: tokens.Baloo })).data.people;
    assert.deepEqual(
      ['Baloo', 'Raksha', 'Mowgli'].map((name) => listed.find((p) => p.firstName === name)).map((p) => [p.totem, p.cubTotem]),
      [['Ours brun', 'Akela'], [null, 'Chil'], [null, null]],
    );
  });

  test('every member of the unit is a debtor of the unit staff, which charges an income to any of them; its own members are its creditors', async () => {
    const { call, tokens, books, dues, people, sections, year } = await withBooks();
    const id = async (branch, firstName) => (await people(branch)).find((p) => p.firstName === firstName).id;
    const read = (await books('Hathi', 'staff')).data;
    assert.deepEqual(
      read.members.map((m) => [m.name, m.sectionName, m.leader]),
      [
        ['Baloo Ours', 'MEUTE FLEUR ROUGE', true],
        ['Mowgli Jungle', 'MEUTE FLEUR ROUGE', false],
        ['Raksha Louve', 'MEUTE FLEUR ROUGE', true],
        ['Kaa Python', 'LA TROUPE RANGERS', true],
        ['Bagheera Panthère', 'Staff d’unité', true],
        ['Hathi Éléphant', 'Staff d’unité', true],
      ],
    );
    assert.deepEqual(
      read.counterparties.filter((c) => c.kind === 'expense').map((c) => c.name),
      ['Bagheera Panthère', 'Hathi Éléphant'],
    );
    assert.equal(read.counterparties.filter((c) => c.kind === 'income').length, 6);

    const party = (
      await call(`/api/compta/sections/${sections.staff}/activities`, { method: 'POST', token: tokens.Hathi, body: { yearId: year.id, name: 'Souper' } })
    ).data;
    const charged = await call(`/api/compta/sections/${sections.staff}/member-incomes`, {
      method: 'POST',
      token: tokens.Hathi,
      body: {
        date: '2026-10-01',
        amount: 4000,
        activityId: party.id,
        categories: [{ categoryId: dues.id, amount: 4000 }],
        description: 'Cotisation',
        counterpartyId: null,
        repaidOn: null,
        bankAccountId: null,
        personIds: [await id('louveteaux', 'Mowgli'), await id('eclaireurs', 'Kaa')],
      },
    });
    assert.equal(charged.status, 201);
    assert.deepEqual(charged.data.entries.map((e) => e.counterpartyName), ['Mowgli Jungle', 'Kaa Python']);
  });

  test('the books hold every member of the Route and of the unit staff for an animateur', async () => {
    const { books, importDesk } = await withBooks();
    const also = { 'Fonction principale': 'false' };
    await importDesk(
      csv(...UNIT, line(mowgli, 'clan', 'Scout', also), line(mowgli, 'unit', 'Scout', also)),
    );
    const { members } = (await books('Hathi', 'staff')).data;
    assert.deepEqual(
      members.filter((m) => m.name === 'Mowgli Jungle').map((m) => [m.sectionName, m.leader]),
      [
        ['MEUTE FLEUR ROUGE', false],
        ['CLAN DES CIMES', true],
        ['Staff d’unité', true],
      ],
    );
  });

  test('the unit staff reads, for each family, what each of its members owes or is owed in the year, whatever their sections; no one else does', async () => {
    const { call, tokens, admin, importDesk, enter, expense, dues, people, sections, year, compta } = await withBooks();
    // Raksha lives at Mowgli's address, and Kaa gives Desk Mowgli's e-mail address.
    const others = UNIT.filter((l) => ![raksha, kaa].some((p) => l.startsWith(p['ID Membre'])));
    await importDesk(
      csv(
        ...others,
        line(raksha, 'meute', 'Animateur', { Numéro: '1' }),
        line(kaa, 'troupe', 'Animateur responsable', { EMail: 'mowgli@example.be' }),
      ),
    );
    const meute = await people('louveteaux');
    const id = (firstName) => meute.find((p) => p.firstName === firstName).id;
    // As the app sends them.
    const { kind, ...fields } = expense;
    const income = { ...fields, date: '2026-11-02', amount: 3500, description: 'Acompte camp', categories: [{ categoryId: dues.id, amount: 3500 }] };
    const charged = (
      await call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, {
        method: 'POST',
        token: tokens.Baloo,
        body: { ...income, personIds: [id('Mowgli'), id('Raksha')] },
      })
    ).data.entries;
    const paid = charged.find((e) => e.counterpartyName === 'Raksha Louve');
    await call(`/api/compta/entries/${paid.id}`, {
      method: 'PATCH',
      token: tokens.Baloo,
      body: { ...income, counterpartyId: paid.counterpartyId, repaidOn: '2026-11-20' },
    });
    const kaaId = (await people('eclaireurs')).find((p) => p.firstName === 'Kaa').id;
    const creditor = (
      await call('/api/compta/counterparties', {
        method: 'POST',
        token: tokens.Baloo,
        body: { kind: 'expense', personId: kaaId, name: 'Kaa Python', email: null, iban: null },
      })
    ).data;
    await enter('Baloo', { ...expense, amount: 1200, categories: [{ categoryId: null, amount: 1200 }], counterpartyId: creditor.id });

    const families = (who, yearId = year.id) => call(`/api/compta/years/${yearId}/families`, { token: tokens[who] });
    const read = await families('Bagheera');
    assert.equal(read.status, 200);
    assert.equal(read.data.year.id, year.id);
    assert.deepEqual(read.data.families.map((f) => f.key), [mowgli['ID Membre']], 'one family');
    // By surname: Jungle, Louve, Python.
    assert.deepEqual(
      read.data.families[0].members.map((m) => [
        m.firstName,
        m.lastName,
        m.sections,
        m.entries.map((e) => [e.kind, e.amount, e.description, e.repaidOn, e.sectionName, e.activityName]),
      ]),
      [
        ['Mowgli', 'Jungle', ['MEUTE FLEUR ROUGE'], [['income', 3500, 'Acompte camp', null, 'MEUTE FLEUR ROUGE', 'Camp']]],
        ['Raksha', 'Louve', ['MEUTE FLEUR ROUGE'], [['income', 3500, 'Acompte camp', '2026-11-20', 'MEUTE FLEUR ROUGE', 'Camp']]],
        ['Kaa', 'Python', ['LA TROUPE RANGERS'], [['expense', 1200, 'Courses du samedi', null, 'MEUTE FLEUR ROUGE', 'Camp']]],
      ],
    );
    assert.deepEqual([(await compta('Bagheera')).unitStaff, (await compta('Baloo')).unitStaff], [true, false]);

    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    assert.deepEqual((await families('Hathi', next.id)).data.families, [], 'no one registered yet');
    // That year Raksha has moved out, and the families of 2026-2027 stay as they were.
    await importDesk(csv(...others, line(raksha, 'meute', 'Animateur'), line(kaa, 'troupe', 'Animateur responsable', { EMail: 'mowgli@example.be' })), next.id);
    assert.deepEqual((await families('Hathi', next.id)).data.families[0].members.map((m) => [m.firstName, m.entries]), [['Mowgli', []], ['Kaa', []]]);
    assert.deepEqual((await families('Hathi')).data.families[0].members.map((m) => m.firstName), ['Mowgli', 'Raksha', 'Kaa']);
    assert.equal((await families('Hathi', 999)).status, 404);
    for (const who of ['Baloo', 'Raksha', 'Kaa', 'Mowgli']) assert.equal((await families(who)).status, 403, who);
  });

  test('a treasurer charges, for an activity of a scout year, those who were in the section that year', async () => {
    const { call, admin, tokens, importDesk, expense, dues, people, sections, year } = await withBooks();
    const meute = await people('louveteaux');
    const id = (firstName) => meute.find((p) => p.firstName === firstName).id;
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    // Mowgli goes up to the troupe.
    await importDesk(csv(...UNIT.filter((l) => !l.startsWith(mowgli['ID Membre'])), line(mowgli, 'troupe')), next.id);
    const camp = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: next.id, name: 'Camp' } })).data;
    const { kind, ...fields } = expense;
    const charge = (activityId, ...names) =>
      call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, {
        method: 'POST',
        token: tokens.Baloo,
        body: { ...fields, activityId, categories: [{ categoryId: dues.id, amount: fields.amount }], personIds: names.map(id) },
      });
    const refused = await charge(camp.id, 'Mowgli');
    assert.deepEqual([refused.status, refused.data], [400, { error: 'invalid', field: 'personIds' }]);
    assert.equal((await charge(camp.id, 'Raksha')).status, 201);
    assert.equal((await charge(expense.activityId, 'Mowgli')).status, 201);

    const page = async (yearId) => (await call(`/api/compta/sections/${sections.louveteaux}/years/${yearId}/entries`, { token: tokens.Baloo })).data;
    const ofMeute = async (yearId) => (await page(yearId)).members.filter((m) => m.sectionName === 'MEUTE FLEUR ROUGE').map((m) => m.name);
    assert.deepEqual(await ofMeute(year.id), ['Baloo Ours', 'Mowgli Jungle', 'Raksha Louve']);
    assert.deepEqual(await ofMeute(next.id), ['Baloo Ours', 'Raksha Louve']);
    const chosenAmong = async (query) =>
      (await call(`/api/compta/people${query}`, { token: tokens.Baloo })).data.people.find((p) => p.firstName === 'Mowgli').sections;
    assert.deepEqual([await chosenAmong(''), await chosenAmong(`?yearId=${next.id}`)], [['MEUTE FLEUR ROUGE'], ['LA TROUPE RANGERS']]);
  });

  test('a member who owes the section and advanced it an expense is one person in its books, as is someone from outside the unit under one name whatever its case', async () => {
    const { call, tokens, enter, expense, books, people, sections } = await withBooks();
    const raksha = (await people('louveteaux')).find((p) => p.firstName === 'Raksha');
    const add = async (body) => (await call('/api/compta/counterparties', { method: 'POST', token: tokens.Baloo, body })).data;
    const creditor = await add({ kind: 'expense', personId: raksha.id, name: 'Raksha Louve', email: null, iban: null });
    const shop = await add({ kind: 'expense', personId: null, name: 'Boulangerie Dupont', email: null, iban: null });
    const shopOwing = await add({ kind: 'income', personId: null, name: 'boulangerie dupont', email: null, iban: null });
    const town = await add({ kind: 'income', personId: null, name: 'Commune', email: null, iban: null });
    // As the app sends them.
    const { kind, ...fields } = expense;
    const income = { ...fields, kind: 'income', amount: 3500, categories: [{ categoryId: null, amount: 3500 }] };
    await call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, {
      method: 'POST',
      token: tokens.Baloo,
      body: { ...fields, amount: 3500, categories: [{ categoryId: null, amount: 3500 }], description: 'Camp', personIds: [raksha.id] },
    });
    await enter('Baloo', { ...expense, counterpartyId: creditor.id, description: 'Bricolage' });
    await enter('Baloo', { ...expense, counterpartyId: shop.id, description: 'Pain' });
    await enter('Baloo', { ...income, counterpartyId: shopOwing.id, description: 'Location' });
    await enter('Baloo', { ...income, counterpartyId: town.id, description: 'Subside' });
    await enter('Baloo', { ...expense, description: 'Courses' });

    const party = Object.fromEntries((await books('Raksha')).data.entries.map((e) => [e.description, e.partyId]));
    assert.deepEqual(party, { Camp: creditor.id, Bricolage: creditor.id, Pain: shop.id, Location: shop.id, Subside: town.id, Courses: null });
  });

  test('a person’s income and expenses of the year in every section one reads: across the unit for the unit staff, in their own for a section’s treasurer', async () => {
    const { call, tokens, admin, books, expense, people, sections, year } = await withBooks();
    assert.deepEqual([(await books('Hathi')).data.unitStaff, (await books('Baloo')).data.unitStaff], [true, false]);
    const mowgliId = (await people('louveteaux')).find((p) => p.firstName === 'Mowgli').id;
    const charge = async (branch, who, description) => {
      const activity = (
        await call(`/api/compta/sections/${sections[branch]}/activities`, { method: 'POST', token: tokens[who], body: { yearId: year.id, name: 'Souper' } })
      ).data;
      // As the app sends it.
      const { kind, ...fields } = expense;
      const body = { ...fields, activityId: activity.id, amount: 4000, categories: [{ categoryId: null, amount: 4000 }], description, personIds: [mowgliId] };
      return (await call(`/api/compta/sections/${sections[branch]}/member-incomes`, { method: 'POST', token: tokens[who], body })).data.entries[0];
    };
    const camp = await charge('louveteaux', 'Baloo', 'Souper de la meute');
    await charge('staff', 'Hathi', 'Souper d’unité');
    const read = (who, counterpartyId = camp.counterpartyId, yearId = year.id) =>
      call(`/api/compta/years/${yearId}/counterparties/${counterpartyId}/entries`, { token: tokens[who] });

    const unit = await read('Hathi');
    assert.equal(unit.status, 200);
    assert.deepEqual(
      unit.data.entries.map((e) => [e.description, e.sectionName, e.activityName, e.partyId]),
      [
        ['Souper d’unité', 'Staff d’unité', 'Souper', camp.counterpartyId],
        ['Souper de la meute', 'MEUTE FLEUR ROUGE', 'Souper', camp.counterpartyId],
      ],
    );
    assert.deepEqual((await read('Baloo')).data.entries.map((e) => e.description), ['Souper de la meute']);
    assert.deepEqual((await read('Kaa')).data.entries, []);
    assert.equal((await read('Hathi', 9999)).status, 404);
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    assert.deepEqual((await read('Hathi', camp.counterpartyId, next.id)).data.entries, []);
    assert.equal((await read('Hathi', camp.counterpartyId, 999)).status, 404);
  });

  test('an income goes in the income categories, may have a debtor but no creditor, and the section’s books of the year list both, the latest first', async () => {
    const { call, tokens, enter, books, expense, dues, food } = await withBooks();
    await enter('Baloo', expense);
    const income = { ...expense, kind: 'income', date: '2026-11-02', description: 'Cotisations de novembre', categories: [{ categoryId: dues.id, amount: 4250 }] };
    assert.equal((await enter('Baloo', income)).status, 201);
    assert.deepEqual((await books('Baloo')).data.entries.map((e) => [e.kind, e.date]), [['income', '2026-11-02'], ['expense', '2026-10-03']]);
    const wrongList = await enter('Baloo', { ...income, categories: [{ categoryId: food.id, amount: 4250 }] });
    assert.deepEqual(wrongList.data, { error: 'invalid', field: 'categories' });
    assert.deepEqual((await enter('Baloo', { ...income, kind: 'gift' })).data, { error: 'invalid', field: 'kind' });
    const counterparty = async (kind) =>
      (await call('/api/compta/counterparties', { method: 'POST', token: tokens.Baloo, body: { kind, personId: null, name: 'Akela', email: null, iban: null } })).data.id;
    const debtor = await counterparty('income');
    const owed = await enter('Baloo', { ...income, counterpartyId: debtor, repaidOn: '2026-11-20' });
    assert.deepEqual([owed.status, owed.data.counterpartyName, owed.data.repaidOn], [201, 'Akela', '2026-11-20'], 'an income’s debtor');
    assert.deepEqual((await enter('Baloo', { ...income, counterpartyId: await counterparty('expense') })).data, { error: 'invalid', field: 'counterpartyId' });
    assert.deepEqual((await enter('Baloo', { ...expense, counterpartyId: debtor })).data, { error: 'invalid', field: 'counterpartyId' });
  });

  test('an entry has a real date, an amount in cents, an activity of its section and a description', async () => {
    const { call, enter, expense, sections, tokens, year } = await withBooks();
    const troupeOnly = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: year.id, name: 'Souper d’unité', sectionIds: [sections.eclaireurs] },
    })).data;
    for (const [field, value] of [['date', '2026-02-30'], ['date', '03/10/2026'], ['amount', 0], ['amount', 12.5], ['activityId', troupeOnly.id], ['description', ' ']]) {
      assert.deepEqual((await enter('Baloo', { ...expense, [field]: value })).data, { error: 'invalid', field }, `${field} ${value}`);
    }
  });

  test('only the section’s treasurers enter, change or delete its entries', async () => {
    const { call, enter, books, expense, tokens } = await withBooks();
    for (const who of ['Raksha', 'Hathi', 'Kaa']) assert.deepEqual((await enter(who, expense)).data, { error: 'forbidden' }, who);
    const { id } = (await enter('Baloo', expense)).data;
    const byRaksha = await call(`/api/compta/entries/${id}`, { method: 'PATCH', token: tokens.Raksha, body: expense });
    assert.equal(byRaksha.status, 403);
    assert.equal((await call(`/api/compta/entries/${id}`, { method: 'DELETE', token: tokens.Hathi })).status, 403);

    const changed = await call(`/api/compta/entries/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { ...expense, kind: 'income', amount: 500, categories: [{ categoryId: null, amount: 500 }] } });
    assert.deepEqual([changed.data.kind, changed.data.amount], ['expense', 500]);
    assert.equal((await call(`/api/compta/entries/${id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.deepEqual((await books('Baloo')).data.entries, []);
  });

  test('a closed activity takes no new expense or income, and its entries are neither changed nor deleted; reopened, it takes them again', async () => {
    const { call, enter, books, expense, camp, sections, tokens, year, people } = await withBooks();
    const mowgli = (await people('louveteaux')).find((p) => p.firstName === 'Mowgli');
    const { id } = (await enter('Baloo', expense)).data;
    const other = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: year.id, name: 'Hike' } })).data;
    // As the app sends it.
    const close = (closed, who = 'Baloo') =>
      call(`/api/compta/sections/${sections.louveteaux}/activities/${camp.id}/closed`, { method: 'PATCH', token: tokens[who], body: { closed } });

    const closed = await close(true);
    assert.deepEqual([closed.status, closed.data], [200, { ...camp, closedSectionIds: [sections.louveteaux] }]);
    assert.deepEqual((await books('Raksha')).data.activities.map((a) => [a.name, a.closedSectionIds]), [['Camp', [sections.louveteaux]], ['Hike', []]]);
    const refused = (r) => [r.status, r.data.error];
    const { kind, ...fields } = expense;
    assert.deepEqual(refused(await enter('Baloo', expense)), [409, 'activity_closed']);
    assert.deepEqual(
      refused(await call(`/api/compta/sections/${sections.louveteaux}/member-incomes`, { method: 'POST', token: tokens.Baloo, body: { ...fields, personIds: [mowgli.id] } })),
      [409, 'activity_closed'],
    );
    assert.deepEqual(refused(await call(`/api/compta/entries/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { ...expense, amount: 500, categories: [{ categoryId: null, amount: 500 }] } })), [409, 'activity_closed']);
    assert.deepEqual(refused(await call(`/api/compta/entries/${id}`, { method: 'PATCH', token: tokens.Baloo, body: { ...expense, activityId: other.id } })), [409, 'activity_closed'], 'not out of it');
    assert.deepEqual(refused(await call(`/api/compta/entries/${id}`, { method: 'DELETE', token: tokens.Baloo })), [409, 'activity_closed']);
    const elsewhere = (await enter('Baloo', { ...expense, activityId: other.id })).data;
    assert.deepEqual(refused(await call(`/api/compta/entries/${elsewhere.id}`, { method: 'PATCH', token: tokens.Baloo, body: expense })), [409, 'activity_closed'], 'nor into it');
    assert.deepEqual((await books('Baloo')).data.entries.map((e) => [e.id, e.amount, e.activityId]), [[elsewhere.id, 4250, other.id], [id, 4250, camp.id]]);

    assert.deepEqual((await close(false)).data.closedSectionIds, []);
    assert.equal((await call(`/api/compta/entries/${id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.equal((await enter('Baloo', expense)).status, 201);
  });

  test('a section’s treasurer moves several expenses and incomes at once to another activity, and deletes several at once: all of them or none', async () => {
    const { call, enter, books, expense, camp, sections, tokens, year } = await withBooks();
    const addActivity = async (who, branch, name) =>
      (await call(`/api/compta/sections/${sections[branch]}/activities`, { method: 'POST', token: tokens[who], body: { yearId: year.id, name } })).data;
    const hike = await addActivity('Baloo', 'louveteaux', 'Hike');
    const party = await addActivity('Hathi', 'staff', 'Fête');
    const [a, b, c] = [
      (await enter('Baloo', expense)).data,
      (await enter('Baloo', { ...expense, kind: 'income' })).data,
      (await enter('Baloo', expense)).data,
    ];
    const theirs = (await enter('Hathi', { ...expense, activityId: party.id }, 'staff')).data;
    // As the app sends it.
    const move = (entryIds, activityId, who = 'Baloo') =>
      call(`/api/compta/sections/${sections.louveteaux}/entries/move`, { method: 'POST', token: tokens[who], body: { entryIds, activityId } });
    const remove = (entryIds, who = 'Baloo') =>
      call(`/api/compta/sections/${sections.louveteaux}/entries/delete`, { method: 'POST', token: tokens[who], body: { entryIds } });
    const listed = async () => (await books('Baloo')).data.entries.map((e) => [e.id, e.activityId]);
    const refused = (r) => [r.status, r.data.error];

    assert.equal((await move([a.id, b.id], hike.id)).status, 200);
    assert.deepEqual(await listed(), [[c.id, camp.id], [b.id, hike.id], [a.id, hike.id]]);
    assert.deepEqual((await books('Baloo')).data.entries.find((e) => e.id === a.id), { ...a, activityId: hike.id }, 'nothing else of it changes');

    for (const who of ['Raksha', 'Hathi']) {
      assert.deepEqual(refused(await move([c.id], hike.id, who)), [403, 'forbidden'], who);
      assert.deepEqual(refused(await remove([c.id], who)), [403, 'forbidden'], who);
    }
    assert.deepEqual((await move([c.id], party.id)).data, { error: 'invalid', field: 'activityId' }, 'not its section’s activity');
    assert.deepEqual(refused(await move([c.id, theirs.id], hike.id)), [404, 'not_found'], 'not its section’s entry');
    assert.deepEqual(refused(await remove([c.id, theirs.id])), [404, 'not_found']);
    for (const ids of [undefined, [], [c.id, c.id], ['1']]) assert.deepEqual((await remove(ids)).data, { error: 'invalid', field: 'entryIds' });

    const close = (closed) =>
      call(`/api/compta/sections/${sections.louveteaux}/activities/${hike.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed } });
    await close(true);
    assert.deepEqual(refused(await move([c.id], hike.id)), [409, 'activity_closed'], 'not into a closed activity');
    assert.deepEqual(refused(await move([a.id, c.id], camp.id)), [409, 'activity_closed'], 'nor out of it');
    assert.deepEqual(refused(await remove([c.id, a.id])), [409, 'activity_closed']);
    assert.deepEqual(await listed(), [[c.id, camp.id], [b.id, hike.id], [a.id, hike.id]]);

    await close(false);
    assert.equal((await remove([c.id, a.id])).status, 200);
    assert.deepEqual(await listed(), [[b.id, hike.id]]);
    assert.equal((await books('Hathi', 'staff')).data.entries.length, 1);
  });

  test('the debtors and creditors of a closed activity’s entries are still noted repaid, and not repaid', async () => {
    const { call, enter, books, expense, camp, sections, tokens } = await withBooks();
    const creditor = (await call('/api/compta/counterparties', {
      method: 'POST',
      token: tokens.Baloo,
      body: { kind: 'expense', personId: null, name: 'Boulangerie Dupont', email: null, iban: null },
    })).data;
    const advanced = (await enter('Baloo', { ...expense, counterpartyId: creditor.id })).data;
    const paid = (await enter('Baloo', expense)).data;
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${camp.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    // As the app sends it.
    const repaid = (entry, repaidOn, who = 'Baloo') => call(`/api/compta/entries/${entry.id}/repaid`, { method: 'PATCH', token: tokens[who], body: { repaidOn } });

    const done = await repaid(advanced, '2026-10-10');
    assert.deepEqual([done.status, done.data], [200, { ...advanced, repaidOn: '2026-10-10' }]);
    assert.equal((await books('Raksha')).data.entries.find((e) => e.id === advanced.id).repaidOn, '2026-10-10');
    assert.equal((await repaid(advanced, null)).data.repaidOn, null);

    assert.equal((await repaid(advanced, '2026-10-10', 'Raksha')).status, 403);
    assert.deepEqual((await repaid(paid, '2026-10-10')).data, { error: 'invalid', field: 'repaidOn' }, 'no creditor to repay');
    assert.deepEqual((await repaid(advanced, '10/10/2026')).data, { error: 'invalid', field: 'repaidOn' });
  });

  test('only a section’s treasurer closes or reopens an activity in it: a common one in their section only, its other sections’ staying open', async () => {
    const { call, enter, expense, camp, sections, tokens, year } = await withBooks();
    const close = (activity, branch, who, closed = true) =>
      call(`/api/compta/sections/${sections[branch]}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens[who], body: { closed } });
    for (const who of ['Raksha', 'Hathi', 'Kaa']) assert.equal((await close(camp, 'louveteaux', who)).status, 403, who);
    assert.deepEqual((await close(camp, 'louveteaux', 'Baloo', 'yes')).data, { error: 'invalid', field: 'closed' });
    assert.equal((await close(camp, 'staff', 'Hathi')).status, 404, 'not one of the staff’s');

    const common = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: year.id, name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.staff] },
    })).data;
    assert.equal((await close(common, 'louveteaux', 'Hathi')).status, 403, 'not the meute’s treasurer');
    assert.deepEqual((await close(common, 'louveteaux', 'Baloo')).data.closedSectionIds, [sections.louveteaux]);
    const inMeute = { ...expense, activityId: common.id };
    assert.equal((await enter('Baloo', inMeute)).status, 409);
    assert.equal((await enter('Hathi', inMeute, 'staff')).status, 201, 'the staff’s stays open');

    const renamed = await call(`/api/compta/activities/${common.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Souper de l’unité', sectionIds: [sections.louveteaux, sections.staff, sections.eclaireurs] },
    });
    assert.deepEqual(renamed.data.closedSectionIds, [sections.louveteaux], 'changing its sections keeps it closed where it was');
    assert.deepEqual((await close(common, 'louveteaux', 'Baloo', false)).data.closedSectionIds, []);
  });

  test('an activity, a category or a section with entries is not deleted, nor a section taken from a common activity it has entries in', async () => {
    const { call, enter, expense, camp, food, sections, tokens, admin, year } = await withBooks();
    const common = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: year.id, name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.staff] },
    })).data;
    await enter('Baloo', { ...expense, activityId: common.id, categories: [{ categoryId: food.id, amount: 4250 }] });
    await enter('Baloo', expense);

    const activity = await call(`/api/compta/activities/${camp.id}`, { method: 'DELETE', token: tokens.Baloo });
    assert.deepEqual([activity.status, activity.data.error], [409, 'activity_in_use']);
    const category = await call(`/api/compta/categories/${food.id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual([category.status, category.data.error], [409, 'category_in_use']);
    const moved = await call(`/api/compta/activities/${common.id}`, {
      method: 'PATCH',
      token: tokens.Hathi,
      body: { name: 'Souper d’unité', sectionIds: [sections.staff] },
    });
    assert.deepEqual([moved.status, moved.data.error], [409, 'activity_section_in_use']);
    const section = await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.deepEqual([section.status, section.data.error], [409, 'section_has_entries']);
  });

  test('a common activity with entries becomes, for each section that has some, one of its own, closed where it was, and leaves the others', async () => {
    const { call, designate, enter, books, compta, expense, camp, sections, tokens, year } = await withBooks();
    await designate('eclaireurs', 'Kaa');
    const supper = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: year.id, name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.eclaireurs, sections.staff] },
    })).data;
    const inMeute = (await enter('Baloo', { ...expense, activityId: supper.id })).data;
    const inTroupe = (await enter('Kaa', { ...expense, activityId: supper.id }, 'eclaireurs')).data;
    const inCamp = (await enter('Baloo', expense)).data;
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${supper.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    await call(`/api/compta/sections/${sections.louveteaux}/years/${year.id}/activities/order`, { method: 'PATCH', token: tokens.Baloo, body: { activityIds: [supper.id, camp.id] } });

    const used = (await compta('Hathi')).activities.map((a) => [a.name, new Set(a.usedSectionIds)]);
    assert.deepEqual(used, [['Camp', new Set([sections.louveteaux])], ['Souper d’unité', new Set([sections.louveteaux, sections.eclaireurs])]]);
    const refused = await call(`/api/compta/activities/${supper.id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual([refused.status, refused.data.error, new Set(refused.data.sectionIds)], [409, 'activity_in_use', new Set([sections.louveteaux, sections.eclaireurs])]);

    const split = (id, who) => call(`/api/compta/activities/${id}/split`, { method: 'POST', token: tokens[who], body: {} });
    for (const who of ['Baloo', 'Kaa', 'Bagheera']) assert.equal((await split(supper.id, who)).status, 403, who);
    assert.deepEqual((await split(camp.id, 'Baloo')).data, { error: 'invalid', field: 'id' }, 'a section’s own');
    assert.equal((await split(supper.id, 'Hathi')).status, 200);
    assert.equal((await split(supper.id, 'Hathi')).status, 404);

    const { activities } = await compta('Hathi');
    const own = (branch) => activities.find((a) => a.name === 'Souper d’unité' && a.sectionIds.includes(sections[branch]));
    assert.equal(activities.length, 3);
    assert.equal(own('staff'), undefined);
    for (const [branch, closedSectionIds] of [['louveteaux', [sections.louveteaux]], ['eclaireurs', []]]) {
      const { common, yearId, sectionIds, closedSectionIds: closed } = own(branch);
      assert.deepEqual({ common, yearId, sectionIds, closed }, { common: false, yearId: year.id, sectionIds: [sections[branch]], closed: closedSectionIds }, branch);
    }
    assert.deepEqual((await books('Baloo')).data.activities.map((a) => a.name), ['Souper d’unité', 'Camp'], 'where the section had put it');
    assert.deepEqual(new Set((await books('Baloo')).data.entries), new Set([{ ...inMeute, activityId: own('louveteaux').id }, inCamp]));
    assert.deepEqual((await books('Kaa', 'eclaireurs')).data.entries, [{ ...inTroupe, activityId: own('eclaireurs').id }]);
    assert.equal((await compta('Kaa')).activities.find((a) => a.name === 'Souper d’unité').canEdit, true, 'its treasurer’s to change');
  });
});

test('the « débiteur » of an expense entered before becomes its creditor; that of an income goes into its description; the first bank account of a section is its default', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 12);
  db.exec(`
    INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 1);
    INSERT INTO bank_accounts (id, section_id, name, iban, created_at) VALUES (1, 1, 'Courant', 'BE68539007547034', 1), (2, 1, 'Épargne', 'BE71096123456769', 1);
    INSERT INTO scout_years (id, start_year, created_at) VALUES (1, 2026, 1);
    INSERT INTO activities (id, scout_year_id, name, common, created_at) VALUES (1, 1, 'Camp', 0, 1);
    INSERT INTO entries (id, section_id, activity_id, kind, date, amount, description, debtor, repaid_on, created_at) VALUES
      (1, 1, 1, 'expense', '2026-10-03', 100, 'Courses', 'Raksha', '2026-10-10', 1),
      (2, 1, 1, 'expense', '2026-10-04', 100, 'Bricolage', 'Raksha', NULL, 1),
      (3, 1, 1, 'income', '2026-10-05', 100, 'Cotisation', 'Mowgli', '2026-10-06', 1),
      (4, 1, 1, 'expense', '2026-10-06', 100, 'Timbres', NULL, NULL, 1);
  `);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT id, person_id, name FROM counterparties').all().map((c) => ({ ...c })), [{ id: 1, person_id: null, name: 'Raksha' }]);
  assert.deepEqual(
    db.prepare('SELECT description, counterparty_id, repaid_on, bank_account_id FROM entries ORDER BY id').all().map((e) => Object.values(e)),
    [
      ['Courses', 1, '2026-10-10', null],
      ['Bricolage', 1, null, null],
      ['Cotisation (débiteur : Mowgli)', null, null, null],
      ['Timbres', null, null, null],
    ],
  );
  assert.deepEqual(db.prepare('SELECT id, is_default FROM bank_accounts ORDER BY id').all().map((a) => Object.values(a)), [[1, 1], [2, 0]]);
});

test('a counterparty of incomes only becomes a debtor, any other a creditor; one of both stays its expenses’ creditor and a copy of it its incomes’ debtor', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 14);
  db.exec(`
    INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 1);
    INSERT INTO people (id, desk_id, first_name, last_name) VALUES (1, 'd1', 'Raksha', 'Louve');
    INSERT INTO scout_years (id, start_year, created_at) VALUES (1, 2026, 1);
    INSERT INTO activities (id, scout_year_id, name, common, created_at) VALUES (1, 1, 'Camp', 0, 1);
    INSERT INTO counterparties (id, person_id, name, email, iban, created_at) VALUES
      (1, 1, 'Raksha', 'raksha@example.be', NULL, 1), (2, NULL, 'Mowgli', NULL, NULL, 1), (3, NULL, 'Boulangerie', NULL, NULL, 1);
    INSERT INTO entries (id, section_id, activity_id, kind, date, amount, description, counterparty_id, created_at) VALUES
      (1, 1, 1, 'expense', '2026-10-03', 100, 'Courses', 1, 1),
      (2, 1, 1, 'income', '2026-10-04', 100, 'Cotisation', 1, 1),
      (3, 1, 1, 'income', '2026-10-05', 100, 'Cotisation', 2, 1);
  `);
  migrate(db);
  assert.deepEqual(
    db.prepare('SELECT id, kind, person_id, name, email FROM counterparties ORDER BY id').all().map((c) => Object.values(c)),
    [
      [1, 'expense', 1, 'Raksha', 'raksha@example.be'],
      [2, 'income', null, 'Mowgli', null],
      [3, 'expense', null, 'Boulangerie', null],
      [4, 'income', 1, 'Raksha', 'raksha@example.be'],
    ],
  );
  assert.deepEqual(db.prepare('SELECT counterparty_id FROM entries ORDER BY id').all().map((e) => e.counterparty_id), [1, 4, 2]);
  assert.deepEqual(db.prepare('PRAGMA foreign_key_list(entries)').all().find((k) => k.from === 'counterparty_id').table, 'counterparties');
});

test('an activity closed before is closed in each of its sections', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 29);
  db.exec(`
    INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 1), (2, 'Troupe', 'eclaireurs', 1);
    INSERT INTO scout_years (id, start_year, created_at) VALUES (1, 2026, 1);
    INSERT INTO activities (id, scout_year_id, name, common, closed, created_at) VALUES (1, 1, 'Souper', 1, 1, 1), (2, 1, 'Camp', 0, 0, 1);
    INSERT INTO activity_sections (activity_id, section_id) VALUES (1, 1), (1, 2), (2, 1);
  `);
  migrate(db);
  assert.deepEqual(
    db.prepare('SELECT activity_id, section_id, closed FROM activity_sections ORDER BY activity_id, section_id').all().map((r) => Object.values(r)),
    [[1, 1, 1], [1, 2, 1], [2, 1, 0]],
  );
  assert.equal(db.prepare('PRAGMA table_info(activities)').all().some((c) => c.name === 'closed'), false);
});

test('the scout year today falls in becomes the current one, else the latest before it, else the first', () => {
  const now = new Date();
  const today = now.getUTCFullYear() - (now.getUTCMonth() < 8 ? 1 : 0);
  const current = (startYears) => {
    const db = new DatabaseSync(':memory:');
    db.exec('PRAGMA foreign_keys = ON');
    migrate(db, 30);
    for (const y of startYears) db.prepare('INSERT INTO scout_years (start_year, created_at) VALUES (?, 1)').run(y);
    migrate(db);
    return db.prepare('SELECT start_year FROM scout_years WHERE is_current').all().map((y) => y.start_year);
  };
  assert.deepEqual(current([today - 1, today, today + 1]), [today]);
  assert.deepEqual(current([today - 2, today - 1, today + 1]), [today - 1]);
  assert.deepEqual(current([today + 2, today + 1]), [today + 1]);
  assert.deepEqual(current([]), []);
});
