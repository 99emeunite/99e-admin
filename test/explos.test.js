import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { line, csv } from './desk-file.js';
import { addDays, belgianNow, frDay } from '../server/calendar.js';
import { scoutYearOf } from '../server/receipts.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const RIBAMBELLE = { Branche: 'Baladins', SECTION: 'RIBAMBELLE DES LUCIOLES', Section: 'BH099B1' };
const WAINGUNGA = { Branche: 'Louveteaux', SECTION: 'MEUTE WAINGUNGA', Section: 'BH099L2' };
const POSTE = { Branche: 'Pionniers', SECTION: 'POSTE DES AIGLES', Section: 'BH099P1' };
const CLAN = { Branche: 'Route', SECTION: 'CLAN DES CIMES', Section: 'BH099R1' };
const chil = { 'ID Membre': '1000007', 'Membre : Nom': 'Milan', 'Membre : Prénom': 'Chil' };
const rama = { 'ID Membre': '1000008', 'Membre : Nom': 'Buffle', 'Membre : Prénom': 'Rama', Totem: 'Bison placide', 'Date de naissance': '2010-05-01' };
const ikki = { 'ID Membre': '1000009', 'Membre : Nom': 'Porc-épic', 'Membre : Prénom': 'Ikki', 'Date de naissance': '2009-11-20' };
const mang = { 'ID Membre': '1000010', 'Membre : Nom': 'Chauve-souris', 'Membre : Prénom': 'Mang' };
const ferao = { 'ID Membre': '1000011', 'Membre : Nom': 'Pic', 'Membre : Prénom': 'Ferao' };
const phao = { 'ID Membre': '1000012', 'Membre : Nom': 'Loup', 'Membre : Prénom': 'Phao' };

const TODAY = belgianNow().slice(0, 10);
const [LAST_MONTH, LAST_WEEK, YESTERDAY, TOMORROW, NEXT_WEEK] = [-30, -7, -1, 1, 7].map((days) => addDays(TODAY, days));
// Three Sundays of one scout year and one of the next, whatever today is.
const [OCTOBER_4, OCTOBER_11, OCTOBER_18, NEXT_YEAR] = ['2098-10-05', '2098-10-12', '2098-10-19', '2099-10-04'];

/**
 * The unit, where Baloo and Raksha lead the meute, Kaa the troupe, Hathi and Bagheera are the unit
 * staff and Mowgli a cub, with a ribambelle that Ferao leads, a second meute that Phao leads, a
 * poste that Chil leads, where Rama, in his first year, and Ikki, in his second, are pionniers, and
 * Mang of the Route; the bodies are those the app sends.
 */
async function withExplos() {
  const s = await startUnit(servers);
  const { call, admin, tokens } = s;
  await s.importDesk(
    csv(
      ...UNIT,
      line(ferao, 'ribambelle', 'Animateur responsable', RIBAMBELLE),
      line(phao, 'waingunga', 'Animateur responsable', WAINGUNGA),
      line(chil, 'poste', 'Animateur responsable', POSTE),
      line(rama, 'poste', 'Scout', POSTE),
      line(ikki, 'poste', 'Scout', POSTE),
      line(mang, 'clan', 'Animateur', CLAN),
    ),
  );
  const listed = (await call('/api/members', { token: admin })).data.sections;
  const sectionId = (name) => listed.find((sec) => sec.name.toLowerCase().includes(name)).id;
  const sections = { ribambelle: sectionId('ribambelle'), meute: sectionId('fleur rouge'), waingunga: sectionId('waingunga'), troupe: sectionId('rangers'), poste: sectionId('poste') };
  const everyone = (await Promise.all(listed.map((sec) => call(`/api/members/sections/${sec.id}`, { token: admin })))).flatMap((res) => res.data.people);
  const ids = Object.fromEntries(everyone.map((p) => [p.firstName, p.id]));
  for (const firstName of ['Chil', 'Mang', 'Ferao', 'Phao']) {
    const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const made = await call('/api/auth/register', { method: 'POST', body: { email: `${firstName.toLowerCase()}@example.be`, name: firstName, password: 'correct horse', inviteCode } });
    tokens[firstName] = made.data.token;
    await call(`/api/admin/people/${ids[firstName]}`, { method: 'PATCH', token: admin, body: { userId: made.data.user.id } });
  }
  const as = (who, method, path, body) => call(path, { method, token: who === 'Akela' ? admin : tokens[who], body });
  const page = async (who = 'Chil') => (await as(who, 'GET', '/api/explos')).data;
  const hosts = [sections.ribambelle, sections.meute, sections.waingunga, sections.troupe];
  const meetingBody = (day, sectionIds, fields) => ({ kind: 'meeting', startsAt: '14:00', endsAt: '18:00', title: 'Réunion 14-18', sectionIds, fromDay: day, toDay: day, ...fields });
  /** A meeting of the schedule on [day], for all the sections of animés unless told; answers its id. */
  const meeting = async (day, sectionIds = [...hosts, sections.poste], fields = {}) => {
    const { fromDay, toDay, ...body } = meetingBody(day, sectionIds, fields);
    assert.equal((await as('Hathi', 'POST', '/api/schedule/activities', { ...body, periods: [{ fromDay, toDay }] })).status, 201);
    return (await as('Hathi', 'GET', `/api/schedule?year=${scoutYearOf(fromDay)}`)).data.activities.findLast((a) => a.fromDay === fromDay && a.title === body.title).id;
  };
  /** The unit staff moves a meeting of the schedule to another day. */
  const move = async (activityId, day) => assert.equal((await as('Hathi', 'PATCH', `/api/schedule/activities/${activityId}`, meetingBody(day, [...hosts, sections.poste]))).status, 200);
  /** Who explores which section at an activity: { Rama: 'meute' }. */
  const place = (who, activityId, where) =>
    as(who, 'PATCH', `/api/explos/activities/${activityId}`, { pionniers: Object.entries(where).map(([whose, section]) => ({ personId: ids[whose], sectionId: sections[section] })) });
  const evaluate = (who, id, text) => as(who, 'PATCH', `/api/explos/${id}/feedback`, { text });
  /** « Rama: meute 2026-10-04 done » for each explo the member reads, with what was written of it. */
  const planned = async (who = 'Chil') => {
    const read = await page(who);
    const names = Object.fromEntries(read.postes.flatMap((p) => p.pionniers).map((p) => [p.id, p.name.split(' ')[0]]));
    const section = (id) => Object.keys(sections).find((key) => sections[key] === id);
    return read.explos.map((e) => [`${names[e.personId]}:`, section(e.sectionId), ...e.meetings.map((m) => m.fromDay), e.state, ...(e.feedback ? [`« ${e.feedback.text} »`] : [])].join(' '));
  };
  /** The titles and bodies of what the app told a member, the oldest first. */
  const told = async (who) => (await as(who, 'GET', '/api/notifications')).data.notifications.filter((n) => n.url === '/explos').map((n) => `${n.title} | ${n.body}`).reverse();
  return { ...s, sections, hosts, ids, as, page, meeting, meetingBody, move, place, evaluate, planned, told };
}

describe('Explos π: the explorations of the pionniers', () => {
  test('the animateurs, the Route, the unit staff and the administrators read the explos of the pionniers of each poste, each with their totem and their year there, and the sections that take them in, the youngest branch first; a cub reads none', async () => {
    const { page, place, meeting, sections, hosts, ids } = await withExplos();
    const next = await meeting(NEXT_WEEK);
    assert.equal((await place('Chil', next, { Rama: 'meute' })).status, 200);

    const read = await page('Kaa');
    assert.deepEqual([read.reads, read.linked, read.today], [true, true, TODAY]);
    assert.deepEqual(read.hosts.map((h) => [h.id, h.branch, h.led]), [[sections.ribambelle, 'baladins', false], [sections.meute, 'louveteaux', false], [sections.waingunga, 'louveteaux', false], [sections.troupe, 'eclaireurs', true]]);
    assert.deepEqual((await page('Hathi')).hosts.map((h) => h.led), [false, false, false, false]);
    assert.deepEqual(read.postes, [
      {
        id: sections.poste,
        name: read.postes[0].name,
        plans: false,
        pionniers: [
          { id: ids.Ikki, name: 'Ikki Porc-épic', totem: null, year: 2, missing: { branches: ['baladins', 'louveteaux', 'eclaireurs'], sectionIds: hosts } },
          { id: ids.Rama, name: 'Rama Buffle', totem: 'Bison placide', year: 1, missing: { branches: ['baladins', 'louveteaux', 'eclaireurs'], sectionIds: hosts } },
        ],
      },
    ]);
    assert.deepEqual(read.explos, [
      {
        id: 1,
        personId: ids.Rama,
        sectionId: sections.meute,
        state: 'planned',
        meetings: [{ activityId: next, fromDay: NEXT_WEEK, toDay: NEXT_WEEK, startsAt: '14:00', endsAt: '18:00', title: 'Réunion 14-18' }],
        canPlan: false,
        canEvaluate: false,
        evaluated: false,
        feedback: null,
      },
    ]);
    // Only who plans has the activities to choose from.
    assert.deepEqual(read.activities, []);
    for (const who of ['Mang', 'Bagheera', 'Akela', 'Baloo']) assert.equal((await page(who)).explos.length, 1, who);
    assert.deepEqual(await page('Mowgli'), { reads: false, linked: true, today: TODAY, hosts: [], postes: [], explos: [], activities: [] });
    assert.equal((await page('Akela')).linked, false);
  });

  test('the animateurs of the pionniers plan the explos of their pionniers, the unit staff and the administrators those of anyone, from an activity of the schedule since the scout year before: who explores which of its sections there; nobody else plans, nor for who is not a pionnier', async () => {
    const { page, place, meeting, planned, as, sections, hosts, ids } = await withExplos();
    const [past, next, later] = [await meeting(LAST_WEEK), await meeting(TOMORROW), await meeting(NEXT_WEEK, [sections.troupe], { title: 'Réunion Rangers' })];
    assert.deepEqual([(await page('Chil')).postes[0].plans, (await page('Hathi')).postes[0].plans, (await page('Akela')).postes[0].plans, (await page('Baloo')).postes[0].plans], [true, true, true, false]);
    assert.deepEqual(
      (await page('Chil')).activities.map((a) => [a.id, a.fromDay, a.title, a.sectionIds]),
      [
        [past, LAST_WEEK, 'Réunion 14-18', hosts.toSorted((a, b) => a - b)],
        [next, TOMORROW, 'Réunion 14-18', hosts.toSorted((a, b) => a - b)],
        [later, NEXT_WEEK, 'Réunion Rangers', [sections.troupe]],
      ],
    );

    assert.deepEqual((await place('Chil', next, { Rama: 'meute', Ikki: 'ribambelle' })).data, { ok: true });
    assert.equal((await place('Hathi', later, { Ikki: 'troupe' })).status, 200);
    assert.equal((await place('Akela', past, { Ikki: 'waingunga' })).status, 200);
    assert.deepEqual(await planned(), [`Ikki: ribambelle ${TOMORROW} planned`, `Rama: meute ${TOMORROW} planned`, `Ikki: troupe ${NEXT_WEEK} planned`, `Ikki: waingunga ${LAST_WEEK} done`]);
    assert.deepEqual((await page('Chil')).explos.map((e) => e.canPlan), [true, true, true, true]);

    for (const who of ['Baloo', 'Kaa', 'Mang']) {
      assert.equal((await place(who, later, { Rama: 'troupe' })).status, 403, who);
      assert.equal((await place(who, later, {})).status, 403, who);
    }
    assert.equal((await place('Mowgli', later, { Rama: 'troupe' })).status, 403);
    assert.equal((await place('Hathi', later, { Mowgli: 'troupe' })).status, 404);
    assert.equal((await place('Hathi', later, { Baloo: 'troupe' })).status, 404);
    assert.equal((await place('Chil', 999, { Rama: 'troupe' })).status, 404);
    // A section the activity is not for, one that takes no pionnier in, and a body that says nothing of who.
    assert.deepEqual((await place('Chil', later, { Rama: 'meute' })).data, { error: 'invalid', field: 'pionniers' });
    assert.deepEqual((await place('Chil', next, { Rama: 'poste' })).data, { error: 'invalid', field: 'pionniers' });
    for (const pionniers of [null, [{ sectionId: sections.meute }], [{ personId: ids.Rama, sectionId: sections.meute }, { personId: ids.Rama, sectionId: sections.troupe }]]) {
      assert.deepEqual((await as('Chil', 'PATCH', `/api/explos/activities/${next}`, { pionniers })).data, { error: 'invalid', field: 'pionniers' });
    }
    assert.equal((await planned()).length, 4);
  });

  test('what is saved for an activity is the whole of who explores what there, among the pionniers the member plans for: one left out no longer goes, one sent to another section leaves the first, and an explo left without activity is no more', async () => {
    const { place, meeting, planned } = await withExplos();
    const [first, second] = [await meeting(OCTOBER_4), await meeting(OCTOBER_11)];
    await place('Chil', first, { Rama: 'meute', Ikki: 'meute' });
    await place('Chil', second, { Rama: 'meute' });
    assert.deepEqual(await planned(), [`Ikki: meute ${OCTOBER_4} planned`, `Rama: meute ${OCTOBER_4} ${OCTOBER_11} planned`]);

    assert.equal((await place('Hathi', first, { Rama: 'troupe' })).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${OCTOBER_11} planned`, `Rama: troupe ${OCTOBER_4} planned`]);
    assert.equal((await place('Chil', first, { Rama: 'troupe' })).status, 200);
    assert.equal((await place('Chil', second, {})).status, 200);
    assert.deepEqual(await planned(), [`Rama: troupe ${OCTOBER_4} planned`]);
  });

  test('a draft of the schedule is not offered for an explo, nor taken, until the unit staff publishes its year', async () => {
    const { page, place, meeting, as, db } = await withExplos();
    const draft = await meeting(NEXT_YEAR);
    db.prepare('UPDATE schedule_activities SET draft = 1 WHERE id = ?').run(draft);
    assert.deepEqual((await page()).activities, []);
    assert.equal((await place('Chil', draft, { Rama: 'meute' })).status, 404);
    assert.equal((await as('Hathi', 'POST', '/api/schedule/published', { year: scoutYearOf(NEXT_YEAR) })).status, 200);
    assert.deepEqual((await page()).activities.map((a) => a.id), [draft]);
    assert.equal((await place('Chil', draft, { Rama: 'meute' })).status, 200);
  });

  test('an explo is a pionnier in a section during a scout year: the activities of that year they are sent to in the section are one explo, those of another section or of another year another', async () => {
    const { place, meeting, planned } = await withExplos();
    const [first, second, third, nextYear] = [await meeting(OCTOBER_4), await meeting(OCTOBER_11), await meeting(OCTOBER_18), await meeting(NEXT_YEAR)];
    for (const activity of [second, first, nextYear]) await place('Chil', activity, { Rama: 'meute' });
    await place('Chil', third, { Rama: 'troupe', Ikki: 'meute' });
    assert.deepEqual(await planned(), [`Rama: meute ${OCTOBER_4} ${OCTOBER_11} planned`, `Rama: meute ${NEXT_YEAR} planned`, `Ikki: meute ${OCTOBER_18} planned`, `Rama: troupe ${OCTOBER_18} planned`]);
  });

  test('an explo is at the meetings, the weekends and the camps of its section only: a souper, the « Veillée de Noël » or anything else of the schedule is neither offered nor taken; a meeting that becomes something else stays in the explo that holds it', async () => {
    const { page, place, meeting, meetingBody, planned, as, hosts } = await withExplos();
    const reunion = await meeting(TOMORROW);
    const weekend = await meeting(NEXT_WEEK, hosts, { kind: 'weekend', startsAt: null, endsAt: null, title: 'Weekend' });
    const camp = await meeting(addDays(NEXT_WEEK, 7), hosts, { kind: 'camp', title: 'Grand camp' });
    const others = [await meeting(TOMORROW, hosts, { kind: 'souper', title: 'Souper' }), await meeting(TOMORROW, hosts, { kind: 'christmas', title: 'Veillée de Noël' }), await meeting(TOMORROW, hosts, { kind: 'other', title: 'Fête d’unité' })];
    assert.deepEqual((await page()).activities.map((a) => a.title), ['Réunion 14-18', 'Weekend', 'Grand camp']);
    for (const id of others) assert.equal((await place('Chil', id, { Rama: 'meute' })).status, 404);
    for (const id of [reunion, weekend, camp]) assert.equal((await place('Chil', id, { Rama: 'meute' })).status, 200);

    assert.equal((await as('Hathi', 'PATCH', `/api/schedule/activities/${reunion}`, meetingBody(TOMORROW, hosts, { kind: 'other', title: 'Journée des passages' }))).status, 200);
    assert.deepEqual((await page()).activities.map((a) => a.title), ['Weekend', 'Grand camp']);
    assert.equal((await planned())[0].split(' ').at(2), TOMORROW);
  });

  test('the aim is every branch, then every section: an explo counts once its last activity is over, one to come counts for nothing yet', async () => {
    const { page, place, meeting, move, ids, sections } = await withExplos();
    const [past, today, first, second] = [await meeting(LAST_WEEK), await meeting(TODAY), await meeting(OCTOBER_4), await meeting(OCTOBER_11)];
    const missing = async (whose) => {
      const { branches, sectionIds } = (await page()).postes[0].pionniers.find((p) => p.id === ids[whose]).missing;
      return [branches, sectionIds.map((id) => Object.keys(sections).find((key) => sections[key] === id))];
    };
    assert.deepEqual(await missing('Rama'), [['baladins', 'louveteaux', 'eclaireurs'], ['ribambelle', 'meute', 'waingunga', 'troupe']]);

    await place('Chil', past, { Rama: 'waingunga' });
    for (const activity of [first, second]) await place('Chil', activity, { Rama: 'ribambelle' });
    await move(first, LAST_MONTH);
    assert.deepEqual((await page()).explos.map((e) => e.state), ['done', 'planned']);
    assert.deepEqual(await missing('Rama'), [['baladins', 'eclaireurs'], ['ribambelle', 'meute', 'troupe']]);

    await place('Chil', second, {});
    await place('Chil', today, { Rama: 'troupe' });
    assert.deepEqual((await page()).explos.map((e) => e.state), ['done', 'done', 'done']);
    assert.deepEqual(await missing('Rama'), [[], ['meute']]);
    assert.deepEqual(await missing('Ikki'), [['baladins', 'louveteaux', 'eclaireurs'], ['ribambelle', 'meute', 'waingunga', 'troupe']]);
  });

  test('an explo follows the schedule: an activity the unit staff moves is moved in the explo, one cancelled before its day leaves it, and one over that leaves the schedule stays in the explo as it was; an explo left without activity is to plan again in its section, or taken away', async () => {
    const { page, place, meeting, meetingBody, move, planned, as, hosts } = await withExplos();
    const [first, second, third] = [await meeting(OCTOBER_4), await meeting(OCTOBER_11), await meeting(OCTOBER_18)];
    for (const activity of [first, second, third]) await place('Chil', activity, { Rama: 'meute', ...(activity === third ? { Ikki: 'troupe' } : {}) });
    await move(first, LAST_WEEK);

    assert.equal((await as('Hathi', 'PATCH', `/api/schedule/activities/${second}`, meetingBody(TOMORROW, hosts, { startsAt: '09:30', endsAt: '17:00', title: 'Journée' }))).status, 200);
    assert.deepEqual((await page()).explos[0].meetings[1], { activityId: second, fromDay: TOMORROW, toDay: TOMORROW, startsAt: '09:30', endsAt: '17:00', title: 'Journée' });

    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${third}`)).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} ${TOMORROW} planned`, 'Ikki: troupe undated']);

    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${first}`)).status, 200);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${second}`)).status, 200);
    assert.deepEqual((await page()).explos[0].meetings, [{ activityId: null, fromDay: LAST_WEEK, toDay: LAST_WEEK, startsAt: '14:00', endsAt: '18:00', title: 'Réunion 14-18' }]);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} done`, 'Ikki: troupe undated']);

    const again = await meeting(NEXT_WEEK);
    assert.equal((await place('Chil', again, { Ikki: 'troupe' })).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} done`, `Ikki: troupe ${NEXT_WEEK} planned`]);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${again}`)).status, 200);
    for (const who of ['Baloo', 'Kaa', 'Mowgli']) assert.equal((await as(who, 'DELETE', '/api/explos/2')).status, 403, who);
    assert.equal((await as('Chil', 'DELETE', '/api/explos/2')).status, 200);
    assert.equal((await as('Chil', 'DELETE', '/api/explos/2')).status, 404);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} done`]);
  });

  test('the animateurs of the section a pionnier explores write how it went once the explo has started, as the unit staff and the administrators may; they, the pionnier’s animateurs and the unit staff read it, the others only that it is written; an explo written of does not lose its last activity', async () => {
    const { page, place, evaluate, meeting } = await withExplos();
    const [past, next] = [await meeting(YESTERDAY), await meeting(NEXT_WEEK)];
    await place('Chil', past, { Rama: 'meute' });
    await place('Chil', next, { Ikki: 'meute' });
    const explo = async (who, id = 1) => (await page(who)).explos.find((e) => e.id === id);
    assert.deepEqual([(await explo('Baloo')).canEvaluate, (await explo('Hathi')).canEvaluate, (await explo('Chil')).canEvaluate, (await explo('Kaa')).canEvaluate, (await explo('Baloo', 2)).canEvaluate], [true, true, false, false, false]);

    assert.equal((await evaluate('Baloo', 1, ' À l’aise avec les louveteaux, a mené un jeu.\nDoit oser prendre la parole. ')).status, 200);
    const feedback = { text: 'À l’aise avec les louveteaux, a mené un jeu.\nDoit oser prendre la parole.', by: 'Baloo', on: TODAY };
    for (const who of ['Baloo', 'Raksha', 'Chil', 'Hathi', 'Akela']) assert.deepEqual([(await explo(who)).evaluated, (await explo(who)).feedback], [true, feedback], who);
    for (const who of ['Kaa', 'Phao', 'Mang']) assert.deepEqual([(await explo(who)).evaluated, (await explo(who)).feedback], [true, null], who);

    for (const who of ['Chil', 'Kaa', 'Phao', 'Mowgli']) assert.equal((await evaluate(who, 1, 'Très bien.')).status, 403, who);
    assert.deepEqual([(await evaluate('Baloo', 2, 'Très bien.')).status, (await evaluate('Baloo', 2, 'Très bien.')).data], [409, { error: 'explo_to_come' }]);
    assert.deepEqual((await evaluate('Baloo', 1, 'x'.repeat(4001))).data, { error: 'invalid', field: 'text' });
    assert.equal((await evaluate('Baloo', 9, 'Très bien.')).status, 404);

    assert.equal((await evaluate('Hathi', 1, 'Très bien.')).status, 200);
    assert.deepEqual((await explo('Chil')).feedback, { text: 'Très bien.', by: 'Hathi', on: TODAY });
    for (const where of [{}, { Rama: 'troupe' }]) assert.deepEqual([(await place('Chil', past, where)).status, (await place('Chil', past, where)).data], [409, { error: 'explo_evaluated', name: 'Rama Buffle' }]);
    assert.equal((await explo('Chil')).sectionId, (await explo('Chil', 2)).sectionId);

    assert.equal((await evaluate('Raksha', 1, '')).status, 200);
    assert.deepEqual([(await explo('Chil')).evaluated, (await explo('Chil')).feedback], [false, null]);
    assert.equal((await place('Chil', past, {})).status, 200);
    assert.equal(await explo('Chil'), undefined);
  });

  test('the animateurs of a section are told when a pionnier is to come, when the activities to come change and when the explo is cancelled, but not of what is over: only the last told of an explo is to read; those of the pionnier when the section writes how it went, until it takes that back', async () => {
    const { db, place, evaluate, meeting, told, sections, call, admin } = await withExplos();
    const [past, first, second] = [await meeting(LAST_WEEK), await meeting(OCTOBER_4), await meeting(OCTOBER_11)];
    const meute = (await call('/api/members', { token: admin })).data.sections.find((s) => s.id === sections.meute).name;

    await place('Chil', first, { Rama: 'meute' });
    await place('Chil', past, { Ikki: 'meute' });
    assert.deepEqual(await told('Baloo'), [`Explo : Rama Buffle (${meute}) | Rama Buffle vient en explo dans ta section le ${frDay(OCTOBER_4)}.`]);
    assert.deepEqual(await told('Raksha'), await told('Baloo'));
    for (const who of ['Chil', 'Kaa', 'Hathi']) assert.deepEqual(await told(who), [], who);

    await place('Chil', second, { Rama: 'meute' });
    assert.deepEqual(await told('Baloo'), [`Explo modifiée : Rama Buffle (${meute}) | Rama Buffle vient en explo dans ta section à 2 activités, dès le ${frDay(OCTOBER_4)}.`]);
    await place('Chil', first, { Rama: 'troupe' });
    assert.deepEqual(await told('Baloo'), [`Explo modifiée : Rama Buffle (${meute}) | Rama Buffle vient en explo dans ta section le ${frDay(OCTOBER_11)}.`]);
    assert.equal((await told('Kaa')).length, 1);
    await place('Chil', second, {});
    await place('Chil', past, {});
    assert.deepEqual(await told('Baloo'), [`Explo annulée : Rama Buffle (${meute}) | Rama Buffle ne vient plus en explo dans ta section.`]);

    // Time passes: the day the explo was for, then the one Kaa's section still expects.
    db.prepare(`UPDATE notifications SET subject = replace(subject, ?, '2020-10-11') WHERE subject LIKE 'explo_off:%'`).run(OCTOBER_11);
    db.prepare(`UPDATE schedule_activities SET from_day = '2020-10-04', to_day = '2020-10-04' WHERE id = ?`).run(first);
    assert.deepEqual([await told('Baloo'), await told('Kaa')], [[], []]);

    await place('Hathi', past, { Ikki: 'meute' });
    await evaluate('Baloo', 4, 'Très bien.');
    await evaluate('Baloo', 4, 'Très bien.');
    assert.deepEqual(await told('Chil'), [`Retour d’explo : Ikki Porc-épic | ${meute} a écrit son retour sur l’explo de Ikki Porc-épic.`]);
    await evaluate('Baloo', 4, '');
    assert.deepEqual(await told('Chil'), []);
  });

  test('the schedule tells who reads the explos which activities pionniers explore a section at, and a cub none; opened, an activity names them with the section each explores, as the camp of a section does for its own', async () => {
    const { meeting, place, as, sections, ids } = await withExplos();
    const [explored, quiet] = [await meeting(OCTOBER_4, undefined, { kind: 'weekend', title: 'Weekend' }), await meeting(OCTOBER_11)];
    assert.equal((await place('Chil', explored, { Rama: 'meute', Ikki: 'troupe' })).status, 200);
    const explos = async (who) => (await as(who, 'GET', `/api/schedule?year=${scoutYearOf(OCTOBER_4)}`)).data.activities.map((a) => [a.id, a.explo]);
    for (const who of ['Baloo', 'Mang', 'Hathi', 'Akela']) assert.deepEqual(await explos(who), [[explored, true], [quiet, false]], who);
    assert.deepEqual(await explos('Mowgli'), [[explored, false], [quiet, false]]);

    const opened = (await as('Kaa', 'GET', `/api/schedule/activities/${explored}`)).data;
    assert.deepEqual(opened.explorers, [
      { sectionId: sections.troupe, id: ids.Ikki, name: 'Ikki Porc-épic', totem: null },
      { sectionId: sections.meute, id: ids.Rama, name: 'Rama Buffle', totem: 'Bison placide' },
    ]);
    assert.deepEqual((await as('Kaa', 'GET', `/api/schedule/activities/${quiet}`)).data.explorers, []);

    const camp = (await as('Baloo', 'POST', `/api/schedule/activities/${explored}/camps`, { sectionId: sections.meute })).data.id;
    assert.deepEqual((await as('Baloo', 'GET', `/api/camps/${camp}`)).data.explorers.map((e) => e.name), ['Rama Buffle']);
  });

  test('Mon compte lists the notifications of the explos to the animateurs', async () => {
    const { as } = await withExplos();
    const types = async (who) => (await as(who, 'GET', '/api/notifications/types')).data.types.filter((t) => t.group === 'Explos π').map((t) => t.id);
    assert.deepEqual([await types('Baloo'), await types('Chil'), await types('Mowgli')], [['explo_planned', 'explo_feedback'], ['explo_planned', 'explo_feedback'], []]);
  });
});
