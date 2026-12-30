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
const rama = { 'ID Membre': '1000008', 'Membre : Nom': 'Buffle', 'Membre : Prénom': 'Rama' };
const ikki = { 'ID Membre': '1000009', 'Membre : Nom': 'Porc-épic', 'Membre : Prénom': 'Ikki' };
const mang = { 'ID Membre': '1000010', 'Membre : Nom': 'Chauve-souris', 'Membre : Prénom': 'Mang' };
const ferao = { 'ID Membre': '1000011', 'Membre : Nom': 'Pic', 'Membre : Prénom': 'Ferao' };
const phao = { 'ID Membre': '1000012', 'Membre : Nom': 'Loup', 'Membre : Prénom': 'Phao' };

const TODAY = belgianNow().slice(0, 10);
const [LAST_MONTH, LAST_WEEK, YESTERDAY, TOMORROW, NEXT_WEEK] = [-30, -7, -1, 1, 7].map((days) => addDays(TODAY, days));

/**
 * The unit, where Baloo and Raksha lead the meute, Kaa the troupe, Hathi and Bagheera are the unit
 * staff and Mowgli a cub, with a ribambelle that Ferao leads, a second meute that Phao leads, a
 * poste that Chil leads, where Rama and Ikki are pionniers, and Mang of the Route; the bodies are
 * those the app sends.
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
    return (await page('Hathi')).activities.findLast((a) => a.fromDay === fromDay && a.title === body.title).id;
  };
  const plan = (who, whose, section, activityIds) => as(who, 'POST', '/api/explos', { personId: ids[whose], sectionId: sections[section], activityIds });
  const change = (who, id, activityIds) => as(who, 'PATCH', `/api/explos/${id}`, { activityIds });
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
  return { ...s, sections, hosts, ids, as, page, meeting, meetingBody, plan, change, evaluate, planned, told };
}

describe('Explos π: the explorations of the pionniers', () => {
  test('the animateurs, the Route, the unit staff and the administrators read the explos of the pionniers of each poste, and the sections that take them in, the youngest branch first; a cub reads none', async () => {
    const { page, plan, meeting, sections, hosts, ids } = await withExplos();
    const next = await meeting(NEXT_WEEK);
    assert.equal((await plan('Chil', 'Rama', 'meute', [next])).status, 201);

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
          { id: ids.Ikki, name: 'Ikki Porc-épic', missing: { branches: ['baladins', 'louveteaux', 'eclaireurs'], sectionIds: hosts } },
          { id: ids.Rama, name: 'Rama Buffle', missing: { branches: ['baladins', 'louveteaux', 'eclaireurs'], sectionIds: hosts } },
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

  test('the animateurs of the pionniers plan the explos of their pionniers, the unit staff and the administrators those of anyone, at activities chosen in the schedule since the scout year before; nobody else plans one, nor for who is not a pionnier', async () => {
    const { page, plan, meeting, planned, as, sections, hosts, ids } = await withExplos();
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

    assert.deepEqual((await plan('Chil', 'Rama', 'meute', [next, past])).data, { id: 1 });
    assert.equal((await plan('Hathi', 'Ikki', 'troupe', [later])).status, 201);
    assert.equal((await plan('Akela', 'Ikki', 'ribambelle', [past])).status, 201);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} ${TOMORROW} planned`, `Ikki: troupe ${NEXT_WEEK} planned`, `Ikki: ribambelle ${LAST_WEEK} done`]);
    assert.deepEqual((await page('Chil')).explos.map((e) => e.canPlan), [true, true, true]);

    for (const who of ['Baloo', 'Kaa', 'Mang']) assert.equal((await plan(who, 'Rama', 'troupe', [later])).status, 403, who);
    assert.equal((await plan('Mowgli', 'Rama', 'troupe', [later])).status, 403);
    assert.equal((await plan('Hathi', 'Mowgli', 'troupe', [later])).status, 404);
    assert.equal((await plan('Hathi', 'Baloo', 'troupe', [later])).status, 404);
    assert.deepEqual((await as('Chil', 'POST', '/api/explos', { personId: ids.Rama, sectionId: sections.poste, activityIds: [next] })).data, { error: 'invalid', field: 'sectionId' });
  });

  test('an explo is at activities its section has in the schedule, one at least, and a pionnier is at an activity in one section only', async () => {
    const { plan, change, meeting, planned, sections } = await withExplos();
    const [everyone, rangers] = [await meeting(TOMORROW), await meeting(NEXT_WEEK, [sections.troupe])];
    assert.deepEqual((await plan('Chil', 'Rama', 'meute', [rangers])).data, { error: 'invalid', field: 'activityIds' });
    for (const activityIds of [[], [everyone, everyone], [999], ['1'], null]) assert.deepEqual((await plan('Chil', 'Rama', 'meute', activityIds)).data, { error: 'invalid', field: 'activityIds' });

    assert.equal((await plan('Chil', 'Rama', 'meute', [everyone])).status, 201);
    assert.deepEqual([(await plan('Chil', 'Rama', 'troupe', [everyone, rangers])).status, (await plan('Chil', 'Rama', 'troupe', [everyone, rangers])).data], [409, { error: 'explo_meeting_taken' }]);
    assert.equal((await plan('Chil', 'Ikki', 'troupe', [everyone, rangers])).status, 201);
    assert.equal((await plan('Chil', 'Rama', 'troupe', [rangers])).status, 201);
    assert.deepEqual((await change('Chil', 3, [rangers, everyone])).data, { error: 'explo_meeting_taken' });
    assert.deepEqual(await planned(), [`Rama: meute ${TOMORROW} planned`, `Ikki: troupe ${TOMORROW} ${NEXT_WEEK} planned`, `Rama: troupe ${NEXT_WEEK} planned`]);
  });

  test('an explo is at the meetings, the weekends and the camps of its section only: a souper, the « Veillée de Noël » or anything else of the schedule is neither offered nor taken; a meeting that becomes something else stays in the explo that holds it', async () => {
    const { page, plan, change, meeting, meetingBody, planned, as, hosts } = await withExplos();
    const scheduled = async (kind, title) => {
      const { fromDay, toDay, ...body } = meetingBody(TOMORROW, hosts, { kind, title });
      assert.equal((await as('Hathi', 'POST', '/api/schedule/activities', { ...body, periods: [{ fromDay, toDay }] })).status, 201);
      return (await as('Hathi', 'GET', `/api/schedule?year=${scoutYearOf(TOMORROW)}`)).data.activities.find((a) => a.title === title).id;
    };
    const reunion = await meeting(TOMORROW);
    const weekend = await meeting(NEXT_WEEK, hosts, { kind: 'weekend', startsAt: null, endsAt: null, title: 'Weekend' });
    const camp = await meeting(addDays(NEXT_WEEK, 7), hosts, { kind: 'camp', title: 'Grand camp' });
    const others = [await scheduled('souper', 'Souper'), await scheduled('christmas', 'Veillée de Noël'), await scheduled('other', 'Fête d’unité')];
    assert.deepEqual((await page()).activities.map((a) => a.title), ['Réunion 14-18', 'Weekend', 'Grand camp']);
    for (const id of others) assert.deepEqual((await plan('Chil', 'Rama', 'meute', [reunion, id])).data, { error: 'invalid', field: 'activityIds' });
    assert.equal((await plan('Chil', 'Rama', 'meute', [reunion, weekend, camp])).status, 201);
    assert.deepEqual((await change('Chil', 1, [reunion, others[0]])).data, { error: 'invalid', field: 'activityIds' });

    assert.equal((await as('Hathi', 'PATCH', `/api/schedule/activities/${reunion}`, meetingBody(TOMORROW, hosts, { kind: 'other', title: 'Journée des passages' }))).status, 200);
    assert.deepEqual((await page()).activities.map((a) => a.title), ['Weekend', 'Grand camp']);
    assert.equal((await change('Chil', 1, [reunion, weekend])).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${TOMORROW} ${NEXT_WEEK} planned`]);
    assert.deepEqual((await plan('Chil', 'Ikki', 'meute', [reunion])).data, { error: 'invalid', field: 'activityIds' });
  });

  test('who plans an explo changes its meetings and deletes it', async () => {
    const { plan, change, meeting, planned, as } = await withExplos();
    const [first, second, third] = [await meeting(TOMORROW), await meeting(NEXT_WEEK), await meeting(addDays(NEXT_WEEK, 7))];
    await plan('Chil', 'Rama', 'meute', [first, second]);
    assert.equal((await change('Chil', 1, [second, third])).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${NEXT_WEEK} ${addDays(NEXT_WEEK, 7)} planned`]);
    assert.equal((await change('Hathi', 1, [third])).status, 200);
    assert.deepEqual((await change('Chil', 1, [])).data, { error: 'invalid', field: 'activityIds' });
    for (const who of ['Baloo', 'Kaa', 'Mowgli']) {
      assert.equal((await change(who, 1, [first])).status, 403, who);
      assert.equal((await as(who, 'DELETE', '/api/explos/1')).status, 403, who);
    }
    assert.equal((await change('Chil', 9, [first])).status, 404);
    assert.deepEqual(await planned(), [`Rama: meute ${addDays(NEXT_WEEK, 7)} planned`]);
    assert.equal((await as('Chil', 'DELETE', '/api/explos/1')).status, 200);
    assert.deepEqual(await planned(), []);
    assert.equal((await as('Chil', 'DELETE', '/api/explos/1')).status, 404);
  });

  test('the aim is every branch, then every section: an explo counts once its last meeting is over, one to come counts for nothing yet', async () => {
    const { page, plan, change, meeting, ids, sections } = await withExplos();
    const [past, earlier, today, next] = [await meeting(LAST_WEEK), await meeting(LAST_MONTH), await meeting(TODAY), await meeting(NEXT_WEEK)];
    const missing = async (whose) => {
      const { branches, sectionIds } = (await page()).postes[0].pionniers.find((p) => p.id === ids[whose]).missing;
      return [branches, sectionIds.map((id) => Object.keys(sections).find((key) => sections[key] === id))];
    };
    assert.deepEqual(await missing('Rama'), [['baladins', 'louveteaux', 'eclaireurs'], ['ribambelle', 'meute', 'waingunga', 'troupe']]);

    await plan('Chil', 'Rama', 'waingunga', [past]);
    await plan('Chil', 'Rama', 'ribambelle', [earlier, next]);
    assert.deepEqual((await page()).explos.map((e) => e.state), ['done', 'planned']);
    assert.deepEqual(await missing('Rama'), [['baladins', 'eclaireurs'], ['ribambelle', 'meute', 'troupe']]);

    await change('Chil', 2, [earlier]);
    await plan('Chil', 'Rama', 'troupe', [today]);
    assert.deepEqual((await page()).explos.map((e) => e.state), ['done', 'done', 'done']);
    assert.deepEqual(await missing('Rama'), [[], ['meute']]);
    assert.deepEqual(await missing('Ikki'), [['baladins', 'louveteaux', 'eclaireurs'], ['ribambelle', 'meute', 'waingunga', 'troupe']]);
  });

  test('an explo follows the schedule: a meeting the unit staff moves is moved in the explo, one cancelled before its day leaves it, and one over that leaves the schedule stays in the explo as it was', async () => {
    const { page, plan, change, meeting, meetingBody, planned, as, hosts } = await withExplos();
    const [past, next, later] = [await meeting(LAST_WEEK), await meeting(TOMORROW), await meeting(NEXT_WEEK)];
    await plan('Chil', 'Rama', 'meute', [past, next, later]);
    await plan('Chil', 'Ikki', 'troupe', [later]);

    assert.equal((await as('Hathi', 'PATCH', `/api/schedule/activities/${next}`, meetingBody(addDays(TOMORROW, 1), hosts, { startsAt: '09:30', endsAt: '17:00', title: 'Journée' }))).status, 200);
    assert.deepEqual((await page()).explos[0].meetings[1], { activityId: next, fromDay: addDays(TOMORROW, 1), toDay: addDays(TOMORROW, 1), startsAt: '09:30', endsAt: '17:00', title: 'Journée' });

    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${later}`)).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} ${addDays(TOMORROW, 1)} planned`, 'Ikki: troupe undated']);

    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${past}`)).status, 200);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${next}`)).status, 200);
    assert.deepEqual((await page()).explos[0].meetings, [{ activityId: null, fromDay: LAST_WEEK, toDay: LAST_WEEK, startsAt: '14:00', endsAt: '18:00', title: 'Réunion 14-18' }]);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} done`, 'Ikki: troupe undated']);

    // What left the schedule is not chosen again, and stays whatever is.
    const again = await meeting(NEXT_WEEK);
    assert.equal((await change('Chil', 1, [again])).status, 200);
    assert.equal((await change('Chil', 1, [])).status, 200);
    assert.equal((await change('Chil', 2, [again])).status, 200);
    assert.deepEqual(await planned(), [`Rama: meute ${LAST_WEEK} done`, `Ikki: troupe ${NEXT_WEEK} planned`]);
  });

  test('the animateurs of the section a pionnier explores write how it went once the explo has started, as the unit staff and the administrators may; they, the pionnier’s animateurs and the unit staff read it, the others only that it is written', async () => {
    const { page, plan, evaluate, meeting } = await withExplos();
    const [past, next] = [await meeting(YESTERDAY), await meeting(NEXT_WEEK)];
    await plan('Chil', 'Rama', 'meute', [past, next]);
    await plan('Chil', 'Ikki', 'meute', [next]);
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
    assert.equal((await evaluate('Raksha', 1, '')).status, 200);
    assert.deepEqual([(await explo('Chil')).evaluated, (await explo('Chil')).feedback], [false, null]);
  });

  test('the animateurs of a section are told when a pionnier is to come, when the meetings to come change and when the explo is cancelled, but not of what is over; those of the pionnier when the section writes how it went', async () => {
    const { plan, change, evaluate, meeting, told, as, sections, call, admin } = await withExplos();
    const [past, next, later] = [await meeting(LAST_WEEK), await meeting(TOMORROW), await meeting(NEXT_WEEK)];
    const meute = (await call('/api/members', { token: admin })).data.sections.find((s) => s.id === sections.meute).name;

    await plan('Chil', 'Rama', 'meute', [next]);
    await plan('Chil', 'Ikki', 'meute', [past]);
    assert.deepEqual(await told('Baloo'), [`Explo : Rama Buffle (${meute}) | Rama Buffle vient en explo dans ta section le ${frDay(TOMORROW)}.`]);
    assert.deepEqual(await told('Raksha'), await told('Baloo'));
    for (const who of ['Chil', 'Kaa', 'Hathi']) assert.deepEqual(await told(who), [], who);

    await change('Chil', 1, [past, next, later]);
    await change('Chil', 1, [next, later]);
    await as('Chil', 'DELETE', '/api/explos/1');
    await as('Chil', 'DELETE', '/api/explos/2');
    assert.deepEqual((await told('Baloo')).slice(1), [
      `Explo modifiée : Rama Buffle (${meute}) | Rama Buffle vient en explo dans ta section à 2 activités, dès le ${frDay(TOMORROW)}.`,
      `Explo annulée : Rama Buffle (${meute}) | Rama Buffle ne vient plus en explo dans ta section.`,
    ]);

    await plan('Hathi', 'Ikki', 'meute', [past]);
    await evaluate('Baloo', 3, 'Très bien.');
    await evaluate('Baloo', 3, 'Très bien.');
    await evaluate('Baloo', 3, '');
    assert.deepEqual(await told('Chil'), [`Retour d’explo : Ikki Porc-épic | ${meute} a écrit son retour sur l’explo de Ikki Porc-épic.`]);
    assert.deepEqual((await told('Baloo')).length, 3);
  });

  test('Mon compte lists the notifications of the explos to the animateurs', async () => {
    const { as } = await withExplos();
    const types = async (who) => (await as(who, 'GET', '/api/notifications/types')).data.types.filter((t) => t.group === 'Explos π').map((t) => t.id);
    assert.deepEqual([await types('Baloo'), await types('Chil'), await types('Mowgli')], [['explo_planned', 'explo_feedback'], ['explo_planned', 'explo_feedback'], []]);
  });
});
