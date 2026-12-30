import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { line, csv } from './desk-file.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const POSTE = { Branche: 'Pionniers', SECTION: 'POSTE DES AIGLES', Section: 'BH099P1' };
const CLAN = { Branche: 'Route', SECTION: 'CLAN DES CIMES', Section: 'BH099R1' };
const chil = { 'ID Membre': '1000007', 'Membre : Nom': 'Milan', 'Membre : Prénom': 'Chil' };
const rama = { 'ID Membre': '1000008', 'Membre : Nom': 'Buffle', 'Membre : Prénom': 'Rama', Totem: 'Bison placide' };
const ikki = { 'ID Membre': '1000009', 'Membre : Nom': 'Porc-épic', 'Membre : Prénom': 'Ikki' };
const mang = { 'ID Membre': '1000010', 'Membre : Nom': 'Chauve-souris', 'Membre : Prénom': 'Mang' };

/**
 * The unit, where Baloo and Raksha lead the meute, Kaa the troupe, Hathi and Bagheera are the unit
 * staff and Mowgli a cub, with a poste that Chil leads, where Rama and Ikki are pionniers, and Mang
 * of the Route; the bodies are those the app sends.
 */
async function withTrainings() {
  const s = await startUnit(servers);
  const { call, admin, tokens } = s;
  await s.importDesk(csv(...UNIT, line(chil, 'poste', 'Animateur responsable', POSTE), line(rama, 'poste', 'Scout', POSTE), line(ikki, 'poste', 'Scout', POSTE), line(mang, 'clan', 'Animateur', CLAN)));
  const sections = Object.fromEntries((await call('/api/members', { token: admin })).data.sections.map((sec) => [sec.branch, sec.id]));
  const everyone = (await Promise.all(Object.values(sections).map((id) => call(`/api/members/sections/${id}`, { token: admin })))).flatMap((res) => res.data.people);
  const ids = Object.fromEntries(everyone.map((p) => [p.firstName, p.id]));
  for (const firstName of ['Chil', 'Mang']) {
    const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const made = await call('/api/auth/register', { method: 'POST', body: { email: `${firstName.toLowerCase()}@example.be`, name: firstName, password: 'correct horse', inviteCode } });
    tokens[firstName] = made.data.token;
    await call(`/api/admin/people/${ids[firstName]}`, { method: 'PATCH', token: admin, body: { userId: made.data.user.id } });
  }
  const as = (who, method, path, body) => call(path, { method, token: who === 'Akela' ? admin : tokens[who], body });
  const stepBody = (kind, day, fields = {}) => ({ kind, day, days: null, title: '', ...fields });
  const note = (who, whose, kind, day, fields) => as(who, 'POST', `/api/trainings/people/${ids[whose]}/steps`, stepBody(kind, day, fields));
  const page = async (who = 'Hathi') => (await as(who, 'GET', '/api/trainings')).data;
  /** A member's steps, and where their path of [track] stands. */
  const pathOf = async (whose, track = 'leader') => {
    const { steps, paths } = (await page('Hathi')).people.find((p) => p.id === ids[whose]);
    return { steps, tracks: paths.map((path) => path.track), ...paths.find((path) => path.track === track) };
  };
  /** « t1 2024-11-01 » for each step of a path. */
  const noted = async (whose) => (await pathOf(whose)).steps.map((step) => `${step.kind} ${step.day}`);
  return { ...s, sections, ids, as, stepBody, note, page, pathOf, noted };
}

describe('Formations: the training path of the animateurs', () => {
  test('the animateurs, the Route, the unit staff and the administrators read the path of every animateur of the unit, section by section; a cub reads none', async () => {
    const { page, note, ids, sections } = await withTrainings();
    assert.equal((await note('Baloo', 'Baloo', 't1', '2024-11-01')).status, 201);

    const read = await page('Kaa');
    assert.deepEqual([read.reads, read.linked, read.me], [true, true, ids.Kaa]);
    assert.match(read.today, /^\d{4}-\d{2}-\d{2}$/);
    assert.deepEqual(
      read.sections.map((s) => [s.id, s.leaderIds, s.piDays]),
      [
        [sections.louveteaux, [ids.Baloo, ids.Raksha], null],
        [sections.eclaireurs, [ids.Kaa], null],
        [sections.pionniers, [ids.Chil], { notes: false, noted: [], pionniers: [] }],
        [sections.route, [ids.Mang], null],
        [sections.staff, [ids.Hathi, ids.Bagheera], null],
      ],
    );
    assert.deepEqual(read.sections.map((s) => s.track), ['leader', 'leader', 'leader', 'leader', 'unit']);
    assert.deepEqual(read.people.map((p) => [p.name, p.canWrite]).sort(), [
      ['Bagheera Panthère', false],
      ['Baloo Ours', false],
      ['Chil Milan', false],
      ['Hathi Éléphant', false],
      ['Kaa Python', true],
      ['Mang Chauve-souris', false],
      ['Raksha Louve', false],
    ]);
    assert.deepEqual(
      read.people.find((p) => p.id === ids.Baloo),
      {
        id: ids.Baloo,
        name: 'Baloo Ours',
        totem: 'Ours brun',
        cubTotem: 'Akela',
        canWrite: false,
        steps: [{ id: 1, kind: 't1', day: '2024-11-01', days: null, title: null }],
        paths: [{ track: 'leader', missing: ['t2', 't3', 'tu', 'tu', 'camp'], brevetBy: '2027-11-01', completedOn: null }],
      },
    );

    for (const who of ['Mang', 'Bagheera', 'Akela']) assert.equal((await page(who)).people.length, 7, who);
    const [staff, akela] = [await page('Bagheera'), await page('Akela')];
    assert.equal(staff.people.every((p) => p.canWrite), true);
    assert.deepEqual([akela.people.every((p) => p.canWrite), akela.linked, akela.me], [true, false, null]);
    assert.deepEqual(await page('Mowgli'), { reads: false, linked: true, today: read.today, me: null, sections: [], people: [] });
  });

  test('whoever leads a section comes first in it, as the « Animateur d’unité » does in the unit staff, even after others by name; the others follow by name, each with their totem and, in the meute, their louveteau totem', async () => {
    const { page, ids, sections, call, admin, importDesk } = await withTrainings();
    const raksha = { 'ID Membre': '1000004', 'Membre : Nom': 'Louve', 'Membre : Prénom': 'Raksha', Totem: 'Lynx' };
    const baloo = { 'ID Membre': '1000002', 'Membre : Nom': 'Ours', 'Membre : Prénom': 'Baloo', Totem: 'Ours brun' };
    await importDesk(csv(...UNIT.slice(3), line(baloo, 'meute', 'Animateur'), line(mang, 'meute', 'Animateur'), line(raksha, 'meute', 'Animateur'), line(raksha, 'meute', 'Animateur responsable')));
    assert.equal((await call(`/api/admin/people/${ids.Baloo}`, { method: 'PATCH', token: admin, body: { cubTotem: 'Baloo le sage' } })).status, 200);

    const read = await page('Kaa');
    const of = (id) => read.sections.find((s) => s.id === id);
    assert.deepEqual([of(sections.louveteaux).leaderIds, of(sections.louveteaux).inChargeIds], [[ids.Raksha, ids.Baloo, ids.Mang], [ids.Raksha]]);
    assert.deepEqual([of(sections.staff).leaderIds, of(sections.staff).inChargeIds], [[ids.Hathi, ids.Bagheera], [ids.Hathi]]);
    const totems = Object.fromEntries(read.people.map((p) => [p.name, [p.totem, p.cubTotem]]));
    assert.deepEqual(totems['Raksha Louve'], ['Lynx', 'Akela']);
    assert.deepEqual(totems['Baloo Ours'], ['Ours brun', 'Baloo le sage']);
    assert.deepEqual(totems['Mang Chauve-souris'], [null, null]);
    assert.deepEqual(totems['Bagheera Panthère'], [null, null]);
  });

  test('each animateur notes the steps of their own path, the unit staff and the administrators those of anyone; nobody else notes them, and a cub has no path', async () => {
    const { note, noted, as, stepBody } = await withTrainings();
    assert.equal((await note('Raksha', 'Raksha', 't1', '2025-02-14')).status, 201);
    assert.equal((await note('Hathi', 'Raksha', 't2', '2025-11-08')).status, 201);
    assert.equal((await note('Akela', 'Raksha', 'tu', '2025-10-04')).status, 201);
    assert.equal((await note('Mang', 'Mang', 't3', '2019-04-06')).status, 201);
    assert.deepEqual(await noted('Raksha'), ['t1 2025-02-14', 'tu 2025-10-04', 't2 2025-11-08']);

    assert.equal((await note('Baloo', 'Raksha', 't3', '2026-04-04')).status, 403);
    assert.equal((await note('Mowgli', 'Mowgli', 't1', '2026-04-04')).status, 403);
    assert.equal((await note('Hathi', 'Mowgli', 't1', '2026-04-04')).status, 404);
    assert.equal((await as('Hathi', 'POST', '/api/trainings/people/999/steps', stepBody('t1', '2026-04-04'))).status, 404);

    assert.equal((await as('Baloo', 'PATCH', '/api/trainings/steps/1', stepBody('t1', '2025-02-15'))).status, 403);
    assert.equal((await as('Baloo', 'DELETE', '/api/trainings/steps/1')).status, 403);
    assert.equal((await as('Raksha', 'PATCH', '/api/trainings/steps/1', stepBody('t1', '2025-02-15'))).status, 200);
    assert.equal((await as('Hathi', 'PATCH', '/api/trainings/steps/3', stepBody('camp', '2025-07-01', { days: 10 }))).status, 200);
    assert.equal((await as('Raksha', 'DELETE', '/api/trainings/steps/2')).status, 200);
    assert.deepEqual(await noted('Raksha'), ['t1 2025-02-15', 'camp 2025-07-01']);
    assert.equal((await as('Raksha', 'DELETE', '/api/trainings/steps/2')).status, 404);
  });

  test('a path is a T1, a T2, a T3, two TU and a camp of 10 days, or two of 6 to 9 days: what is still missing is told, and a step to come counts for nothing yet', async () => {
    const { note, pathOf } = await withTrainings();
    const missing = async (whose) => (await pathOf(whose)).missing;
    assert.deepEqual(await missing('Kaa'), ['t1', 't2', 't3', 'tu', 'tu', 'camp']);

    await note('Kaa', 'Kaa', 't1', '2023-11-01');
    await note('Kaa', 'Kaa', 'tu', '2023-10-07');
    await note('Kaa', 'Kaa', 'camp', '2024-07-01', { days: 9 });
    await note('Kaa', 'Kaa', 't2', '2099-02-13');
    assert.deepEqual(await missing('Kaa'), ['t2', 't3', 'tu', 'second_camp']);

    await note('Kaa', 'Kaa', 'camp', '2025-07-01', { days: 6 });
    await note('Kaa', 'Kaa', 'tu', '2024-10-05');
    await note('Kaa', 'Kaa', 't3', '2025-04-11');
    const path = await pathOf('Kaa');
    assert.deepEqual([path.missing, path.completedOn], [['t2'], null]);

    await note('Baloo', 'Baloo', 't1', '2023-11-01');
    await note('Baloo', 'Baloo', 'camp', '2024-07-01', { days: 10 });
    assert.deepEqual(await missing('Baloo'), ['t2', 't3', 'tu', 'tu']);
  });

  test('the brevet asks for the whole path within three years of the T1 or of the pi-days, and nothing after an equivalence; the day the path was whole is told', async () => {
    const { note, pathOf } = await withTrainings();
    const whole = async (who, start, startDay) => {
      await note(who, who, start, startDay);
      for (const [kind, day, fields] of [['t2', '2024-02-09'], ['tu', '2023-10-07'], ['tu', '2024-10-05'], ['tu', '2026-10-03'], ['camp', '2024-07-01', { days: 12 }], ['camp', '2025-07-01', { days: 12 }], ['t3', '2025-04-11']]) {
        await note(who, who, kind, day, fields);
      }
      const { missing, brevetBy, completedOn } = await pathOf(who);
      return [missing, brevetBy, completedOn];
    };
    assert.deepEqual(await whole('Baloo', 't1', '2023-11-01'), [[], '2026-11-01', '2025-04-11']);
    assert.deepEqual(await whole('Raksha', 'pi_days', '2020-02-29'), [[], '2023-02-28', '2025-04-11']);
    assert.deepEqual(await whole('Kaa', 'equivalence', '2025-09-01'), [[], null, '2025-09-01']);
    assert.equal((await pathOf('Chil')).brevetBy, null);
  });

  test('a T1, pi-days or an equivalence, a T2, a T3, the brevet and the bûchettes are noted once in a path; a TU, a camp and another training as often as followed', async () => {
    const { note, noted, as, stepBody } = await withTrainings();
    for (const kind of ['t1', 't2', 't3', 'brevet', 'buchettes']) assert.equal((await note('Baloo', 'Baloo', kind, '2024-03-01')).status, 201, kind);
    for (const kind of ['t1', 'pi_days', 'equivalence', 't2', 't3', 'brevet', 'buchettes']) {
      const twice = await note('Baloo', 'Baloo', kind, '2025-03-01');
      assert.deepEqual([twice.status, twice.data.error], [409, 'training_step_noted'], kind);
    }
    assert.equal((await as('Baloo', 'PATCH', '/api/trainings/steps/2', stepBody('t3', '2024-03-01'))).status, 409);
    assert.equal((await as('Baloo', 'PATCH', '/api/trainings/steps/1', stepBody('pi_days', '2023-11-10'))).status, 200);

    for (const [kind, fields] of [['tu', {}], ['camp', { days: 7 }], ['other', { title: 'Scoutopia' }]]) {
      assert.equal((await note('Baloo', 'Baloo', kind, '2025-05-01', fields)).status, 201, kind);
      assert.equal((await note('Baloo', 'Baloo', kind, '2026-05-01', fields)).status, 201, kind);
    }
    assert.deepEqual((await noted('Baloo')).slice(0, 2), ['pi_days 2023-11-10', 't2 2024-03-01']);
  });

  test('a step has a day; a camp counts from 6 days on, and lasts two months at most; another training has a name', async () => {
    const { note, pathOf } = await withTrainings();
    for (const [kind, day, fields, field] of [
      ['t4', '2025-05-01', {}, 'kind'],
      ['t1', '2025-02-30', {}, 'day'],
      ['t1', '', {}, 'day'],
      ['camp', '2025-07-01', {}, 'days'],
      ['camp', '2025-07-01', { days: 5 }, 'days'],
      ['camp', '2025-07-01', { days: 63 }, 'days'],
      ['camp', '2025-07-01', { days: 7.5 }, 'days'],
      ['other', '2025-05-01', {}, 'title'],
      ['other', '2025-05-01', { title: 'x'.repeat(101) }, 'title'],
    ]) {
      const refused = await note('Baloo', 'Baloo', kind, day, fields);
      assert.deepEqual([refused.status, refused.data.field], [400, field], JSON.stringify([kind, day, fields]));
    }
    await note('Baloo', 'Baloo', 'camp', '2025-07-01', { days: 62 });
    await note('Baloo', 'Baloo', 'other', '2025-05-01', { title: ' Scoutopia ' });
    await note('Baloo', 'Baloo', 't1', '2025-05-01', { days: 3, title: 'T1' });
    assert.deepEqual(
      (await pathOf('Baloo')).steps.map((s) => [s.kind, s.days, s.title]),
      [['other', null, 'Scoutopia'], ['t1', null, null], ['camp', 62, null]],
    );
  });

  test('the animateurs of the pionniers and the unit staff note the pi-days of a pionnier, and nothing else of a path; the other animateurs read them, and the pionnier become an animateur starts their path from them', async () => {
    const { note, page, pathOf, as, stepBody, importDesk, ids, sections } = await withTrainings();
    const piDaysOf = async (who) => (await page(who)).sections.find((s) => s.id === sections.pionniers).piDays;
    assert.deepEqual(await piDaysOf('Chil'), { notes: true, noted: [], pionniers: [{ id: ids.Ikki, name: 'Ikki Porc-épic', totem: null }, { id: ids.Rama, name: 'Rama Buffle', totem: 'Bison placide' }] });

    assert.equal((await note('Chil', 'Rama', 'pi_days', '2026-11-07')).status, 201);
    assert.equal((await note('Kaa', 'Ikki', 'pi_days', '2026-11-07')).status, 403);
    assert.equal((await note('Hathi', 'Ikki', 'pi_days', '2026-11-07')).status, 201);
    assert.equal((await note('Chil', 'Rama', 'pi_days', '2026-11-08')).status, 409);
    assert.deepEqual([(await note('Chil', 'Rama', 't2', '2026-11-07')).status, (await note('Hathi', 'Rama', 't2', '2026-11-07')).status], [400, 400]);
    assert.equal((await as('Kaa', 'DELETE', '/api/trainings/steps/1')).status, 403);
    assert.equal((await as('Kaa', 'PATCH', '/api/trainings/steps/1', stepBody('pi_days', '2026-11-14'))).status, 403);
    assert.equal((await as('Chil', 'PATCH', '/api/trainings/steps/1', stepBody('t1', '2026-11-14'))).status, 400);
    assert.equal((await as('Chil', 'PATCH', '/api/trainings/steps/1', stepBody('pi_days', '2026-11-14'))).status, 200);
    assert.equal((await as('Chil', 'DELETE', '/api/trainings/steps/2')).status, 200);

    const noted = { id: 1, personId: ids.Rama, name: 'Rama Buffle', totem: 'Bison placide', day: '2026-11-14' };
    assert.deepEqual(await piDaysOf('Chil'), { notes: true, noted: [noted], pionniers: [{ id: ids.Ikki, name: 'Ikki Porc-épic', totem: null }] });
    assert.deepEqual(await piDaysOf('Hathi'), { notes: true, noted: [noted], pionniers: [{ id: ids.Ikki, name: 'Ikki Porc-épic', totem: null }] });
    assert.deepEqual(await piDaysOf('Kaa'), { notes: false, noted: [noted], pionniers: [] });
    assert.equal((await page('Kaa')).people.some((p) => p.id === ids.Rama), false);

    await importDesk(csv(...UNIT, line(chil, 'poste', 'Animateur responsable', POSTE), line(rama, 'meute', 'Animateur')));
    const path = await pathOf('Rama');
    assert.deepEqual([path.steps.map((s) => `${s.kind} ${s.day}`), path.missing, path.brevetBy], [['pi_days 2026-11-14'], ['t2', 't3', 'tu', 'tu', 'camp'], '2029-11-14']);
  });

  test('the unit staff has a path of its own, which leads to no brevet: a Bon to go day, a JANU, four relais and, more, a second JANU or two relais; a step to come counts for nothing yet', async () => {
    const { note, pathOf } = await withTrainings();
    const stands = async (whose) => {
      const { tracks, missing, brevetBy, completedOn } = await pathOf(whose, 'unit');
      return [tracks, missing, brevetBy, completedOn];
    };
    assert.deepEqual(await stands('Hathi'), [['unit'], ['bon_to_go', 'janu', 'relais', 'relais', 'relais', 'relais', 'more'], null, null]);

    assert.equal((await note('Hathi', 'Hathi', 'bon_to_go', '2024-10-12')).status, 201);
    assert.equal((await note('Hathi', 'Hathi', 'bon_to_go', '2025-10-11')).status, 409);
    await note('Hathi', 'Hathi', 'janu', '2025-03-15');
    await note('Hathi', 'Hathi', 'janu', '2099-03-14');
    for (const day of ['2024-11-20', '2025-01-22', '2025-04-23']) await note('Bagheera', 'Hathi', 'relais', day);
    assert.deepEqual(await stands('Hathi'), [['unit'], ['relais', 'more'], null, null]);
    await note('Hathi', 'Hathi', 'relais', '2025-06-18');
    await note('Hathi', 'Hathi', 'relais', '2025-10-22');
    assert.deepEqual(await stands('Hathi'), [['unit'], ['more_relais'], null, null]);
    await note('Hathi', 'Hathi', 'relais', '2025-12-10');
    assert.deepEqual(await stands('Hathi'), [['unit'], [], null, '2025-12-10']);

    for (const [kind, day] of [['janu', '2024-03-16'], ['janu', '2025-03-15'], ['relais', '2024-01-24'], ['relais', '2024-04-24'], ['relais', '2024-06-19'], ['relais', '2024-10-23'], ['bon_to_go', '2023-10-14']]) {
      await note('Bagheera', 'Bagheera', kind, day);
    }
    assert.deepEqual(await stands('Bagheera'), [['unit'], [], null, '2025-03-15']);
    assert.equal((await pathOf('Baloo')).tracks.join(), 'leader');
  });

  test('whoever is of the unit staff and leads a section too has both paths, as has whoever has a step of the other one noted', async () => {
    const { note, pathOf, importDesk } = await withTrainings();
    await note('Hathi', 'Hathi', 't1', '2015-11-01');
    await note('Hathi', 'Hathi', 'buchettes', '2018-09-22');
    await note('Akela', 'Baloo', 'janu', '2026-03-14');
    assert.deepEqual((await pathOf('Hathi')).tracks, ['leader', 'unit']);
    assert.deepEqual((await pathOf('Hathi')).missing, ['t2', 't3', 'tu', 'tu', 'camp']);
    assert.deepEqual((await pathOf('Baloo', 'unit')).missing, ['bon_to_go', 'relais', 'relais', 'relais', 'relais', 'more']);
    assert.deepEqual((await pathOf('Bagheera')).tracks, ['unit']);

    await importDesk(csv(...UNIT, line({ 'ID Membre': '1000006', 'Membre : Nom': 'Panthère', 'Membre : Prénom': 'Bagheera' }, 'troupe', 'Animateur')));
    assert.deepEqual((await pathOf('Bagheera')).tracks, ['leader', 'unit']);
  });
});
