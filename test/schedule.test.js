import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';
import { startUnit } from './unit.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { scoutYearOf } from '../server/receipts.js';
import { addDays, belgianNow } from '../server/calendar.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

/**
 * The unit, where Hathi is of the unit staff, Baloo an animateur of the meute and Mowgli a cub; the
 * bodies are those the app sends.
 */
async function withSchedule(config = {}) {
  const s = await startUnit(servers, config);
  const { call, tokens, sections } = s;
  const as = (who, method, path, body) => call(path, { method, token: tokens[who], body });
  const animes = [sections.louveteaux, sections.eclaireurs];
  const body = (fields = {}) => ({ kind: 'meeting', startsAt: '14:00', endsAt: '18:00', title: 'Réunion 14-18', sectionIds: animes, ...fields });
  const plan = (days, fields = {}, who = 'Hathi') =>
    as(who, 'POST', '/api/schedule/activities', { ...body(fields), periods: days.map((day) => (typeof day === 'string' ? { fromDay: day, toDay: day } : day)) });
  const change = (id, fields = {}, who = 'Hathi') => as(who, 'PATCH', `/api/schedule/activities/${id}`, { ...body(fields) });
  const open = async (who = 'Hathi', year = 2026) => (await as(who, 'GET', `/api/schedule?year=${year}`)).data;
  /** « 2026-10-04 14:00-18:00 Réunion 14-18 » for each activity of a scout year. */
  const planned = async (who = 'Hathi', year = 2026) =>
    (await open(who, year)).activities.map((a) => [a.fromDay === a.toDay ? a.fromDay : `${a.fromDay}/${a.toDay}`, ...(a.startsAt ? [`${a.startsAt}-${a.endsAt}`] : []), a.title].join(' '));
  const template = (fields = {}, who = 'Hathi') => as(who, 'POST', '/api/schedule/templates', { name: 'Petite réunion', startsAt: '14:00', endsAt: '18:00', ...fields });
  return { ...s, as, animes, plan, change, open, planned, template };
}

describe('Calendrier: the unit’s schedule', () => {
  test('the unit staff plans the meetings of several days at once, at the same hours; every member reads them in their scout year, a cub too, and only the unit staff and the administrators write', async () => {
    const { plan, planned, open, call, admin } = await withSchedule();
    assert.equal((await plan(['2026-10-04', '2026-10-11', '2027-09-05'])).status, 201);
    for (const who of ['Hathi', 'Baloo', 'Mowgli']) assert.deepEqual(await planned(who), ['2026-10-04 14:00-18:00 Réunion 14-18', '2026-10-11 14:00-18:00 Réunion 14-18']);
    assert.deepEqual(await planned('Mowgli', 2027), ['2027-09-05 14:00-18:00 Réunion 14-18']);
    assert.deepEqual([(await open('Hathi')).writes, (await open('Baloo')).writes], [true, false]);
    assert.equal((await plan(['2026-10-18'], {}, 'Baloo')).status, 403);
    assert.equal((await call('/api/schedule', { token: admin })).data.writes, true);
  });

  test('the page opens on the scout year under way, and lists it with the years that hold something; the unit staff has the next one too, to plan it before it starts', async () => {
    const { plan, as } = await withSchedule();
    const current = scoutYearOf(belgianNow().slice(0, 10));
    await plan([`${current - 2}-10-04`]);
    const page = async (who) => (await as(who, 'GET', '/api/schedule')).data;
    // startUnit adds 2026.
    const planning = [...new Set([current + 1, current, current - 2, 2026])].sort((a, b) => b - a);
    assert.deepEqual([(await page('Hathi')).year, (await page('Hathi')).years], [current, planning]);
    assert.deepEqual((await page('Baloo')).years, [current, current - 2]);
    assert.equal((await as('Hathi', 'GET', '/api/schedule?year=x')).data.field, 'year');
  });

  test('a scout year an administrator adds is one the unit staff plans, and the other members read it once it holds something; deleted, it leaves the schedule, unless something is planned in it', async () => {
    const { plan, as, call, admin } = await withSchedule();
    const added = scoutYearOf(belgianNow().slice(0, 10)) + 3;
    const add = async () => (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: added } })).data.id;
    const remove = async (id) => assert.equal((await call(`/api/admin/years/${id}`, { method: 'DELETE', token: admin })).status, 200);
    const offered = async () => Promise.all(['Hathi', 'Baloo'].map(async (who) => (await as(who, 'GET', '/api/schedule')).data.years.includes(added)));
    assert.deepEqual(await offered(), [false, false]);
    const empty = await add();
    assert.deepEqual(await offered(), [true, false]);
    await remove(empty);
    assert.deepEqual(await offered(), [false, false]);
    const planned = await add();
    await plan([`${added}-10-04`]);
    assert.deepEqual(await offered(), [true, true]);
    await remove(planned);
    assert.deepEqual(await offered(), [true, true]);
  });

  test('the months of a scout year also show the September after it, when it ends in practice, and what goes on into its first, both told apart from what is of the year', async () => {
    const { plan, open, planned } = await withSchedule();
    await plan(['2026-09-06', '2027-08-29', '2027-09-05', '2027-09-30', '2027-10-03']);
    await plan([{ fromDay: '2026-08-29', toDay: '2026-09-01' }, { fromDay: '2026-08-25', toDay: '2026-08-31' }], { kind: 'camp', title: 'Grand camp' });
    assert.deepEqual(await planned('Baloo'), ['2026-09-06 14:00-18:00 Réunion 14-18', '2027-08-29 14:00-18:00 Réunion 14-18']);
    assert.deepEqual((await open('Baloo')).beside.activities.map((a) => a.fromDay), ['2026-08-29', '2027-09-05', '2027-09-30']);
  });

  test('an activity is a meeting, a weekend, a camp or something else, of whole days or with hours, for the sections chosen: those of the animés unless the unit staff says otherwise', async () => {
    const { plan, open, sections, animes } = await withSchedule();
    await plan([{ fromDay: '2026-10-16', toDay: '2026-10-18' }], { kind: 'weekend', startsAt: null, endsAt: null, title: 'Weekend de Toussaint' });
    await plan([{ fromDay: '2027-07-01', toDay: '2027-07-10' }], { kind: 'camp', startsAt: '10:00', endsAt: '09:00', title: 'Grand camp (Meute)', sectionIds: [sections.louveteaux] });
    await plan(['2026-12-19'], { kind: 'other', startsAt: '17:00', endsAt: '22:00', title: 'Veillée de Noël', sectionIds: [...animes, sections.staff] });
    const page = await open('Baloo');
    assert.deepEqual(
      page.sections.map((s) => [s.branch, s.usual]),
      [['louveteaux', true], ['eclaireurs', true], ['staff', false]],
    );
    assert.deepEqual(
      page.activities.map((a) => [a.kind, a.fromDay, a.toDay, a.startsAt, a.endsAt, a.title, a.sectionIds]),
      [
        ['weekend', '2026-10-16', '2026-10-18', null, null, 'Weekend de Toussaint', animes],
        ['other', '2026-12-19', '2026-12-19', '17:00', '22:00', 'Veillée de Noël', [...animes, sections.staff]],
        ['camp', '2027-07-01', '2027-07-10', '10:00', '09:00', 'Grand camp (Meute)', [sections.louveteaux]],
      ],
    );
  });

  test('an account is told the first day of the camps to come or under way of the sections its member is in, for the home page to dress for the departure: not a weekend, not the camp of another section, not a camp that is over, and nothing when its member is in no section that leaves or it is linked to no member', async () => {
    const { plan, call, tokens, admin, sections } = await withSchedule();
    const today = belgianNow().slice(0, 10);
    const leave = (from, to, sectionIds, kind = 'camp') =>
      plan([{ fromDay: addDays(today, from), toDay: addDays(today, to) }], { kind, startsAt: null, endsAt: null, title: 'Grand camp', sectionIds });
    await leave(200, 210, [sections.louveteaux, sections.eclaireurs]);
    await leave(0, 9, [sections.louveteaux]);
    await leave(20, 30, [sections.eclaireurs]);
    await leave(-20, -10, [sections.louveteaux]);
    await leave(40, 42, [sections.louveteaux], 'weekend');
    const campDays = async (token) => (await call('/api/me', { token })).data.user.campDays;
    assert.deepEqual(await campDays(tokens.Baloo), [today, addDays(today, 200)]);
    assert.deepEqual([await campDays(tokens.Hathi), await campDays(admin)], [[], []]);
  });

  test('every account is told the first day of the activities to come or under way whose title names the passages, for the home page to dress for them: not one that is over, nor one whose title only holds the word in another', async () => {
    const { plan, call, tokens, admin } = await withSchedule();
    const today = belgianNow().slice(0, 10);
    const day = (n, title) => plan([addDays(today, n)], { kind: 'other', title });
    await day(40, 'Souper de passage');
    await day(5, 'Journée des Passages');
    await day(6, 'Réunion 14-18');
    await day(7, 'Atelier repassage');
    await day(-3, 'Passages');
    const passageDays = async (token) => (await call('/api/me', { token })).data.user.passageDays;
    for (const token of [tokens.Baloo, tokens.Hathi, admin]) assert.deepEqual(await passageDays(token), [addDays(today, 5), addDays(today, 40)]);
  });

  test('the unit staff changes an activity, its day, its hours, its sections and its title, and deletes it', async () => {
    const { plan, change, open, planned, as, sections } = await withSchedule();
    await plan(['2026-10-04', '2026-10-11']);
    const [first, second] = (await open()).activities;
    assert.equal((await change(first.id, { fromDay: '2026-10-03', toDay: '2026-10-03', startsAt: '09:30', endsAt: '17:00', title: 'Réunion 9h30-17', sectionIds: [sections.eclaireurs] })).status, 200);
    assert.deepEqual(await planned(), ['2026-10-03 09:30-17:00 Réunion 9h30-17', '2026-10-11 14:00-18:00 Réunion 14-18']);
    assert.deepEqual((await open()).activities[0].sectionIds, [sections.eclaireurs]);
    assert.equal((await change(first.id, { fromDay: '2026-10-03', toDay: '2026-10-03' }, 'Baloo')).status, 403);
    assert.equal((await as('Baloo', 'DELETE', `/api/schedule/activities/${second.id}`)).status, 403);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${second.id}`)).status, 200);
    assert.deepEqual(await planned(), ['2026-10-03 09:30-17:00 Réunion 9h30-17']);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${second.id}`)).status, 404);
    assert.equal((await change(second.id, { fromDay: '2026-10-03', toDay: '2026-10-03' })).status, 404);
  });

  test('an activity without a day, a title or a section is refused, as one that ends before it starts, lasts more than two months or has half its hours', async () => {
    const { plan, planned, sections } = await withSchedule();
    const refused = async (days, fields) => (await plan(days, fields)).data.field;
    assert.equal(await refused([]), 'periods');
    assert.equal(await refused(['2026-02-30']), 'fromDay');
    assert.equal(await refused([{ fromDay: '2026-10-04', toDay: '2026-10-03' }]), 'toDay');
    assert.equal(await refused([{ fromDay: '2026-10-04', toDay: '2026-12-05' }]), 'toDay');
    assert.equal(await refused(['2026-10-04'], { kind: 'party' }), 'kind');
    assert.equal(await refused(['2026-10-04'], { title: ' ' }), 'title');
    assert.equal(await refused(['2026-10-04'], { sectionIds: [] }), 'sectionIds');
    assert.equal(await refused(['2026-10-04'], { sectionIds: [sections.louveteaux, 9999] }), 'sectionIds');
    assert.equal(await refused(['2026-10-04'], { startsAt: '14h' }), 'startsAt');
    assert.equal(await refused(['2026-10-04'], { endsAt: null }), 'endsAt');
    assert.equal(await refused(['2026-10-04'], { startsAt: null }), 'endsAt');
    assert.equal(await refused(['2026-10-04'], { startsAt: '18:00', endsAt: '14:00' }), 'endsAt');
    assert.equal(await refused(['2026-10-04', '2026-10-xx']), 'fromDay');
    assert.deepEqual(await planned(), []);
  });

  test('the unit staff keeps meeting templates, hours under a name, the earliest first: it adds, changes and deletes them, and every member reads them', async () => {
    const { template, open, as } = await withSchedule();
    assert.equal((await template()).status, 201);
    await template({ name: 'Grande réunion', startsAt: '09:30', endsAt: '17:00' });
    const listed = async (who) => (await open(who)).templates.map((t) => `${t.name} ${t.startsAt}-${t.endsAt}`);
    assert.deepEqual(await listed('Baloo'), ['Grande réunion 09:30-17:00', 'Petite réunion 14:00-18:00']);
    const [large, small] = (await open()).templates;
    assert.equal((await as('Hathi', 'PATCH', `/api/schedule/templates/${small.id}`, { name: 'Petite réunion', startsAt: '14:00', endsAt: '17:30' })).status, 200);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/templates/${large.id}`)).status, 200);
    assert.deepEqual(await listed('Hathi'), ['Petite réunion 14:00-17:30']);
    assert.equal((await template({}, 'Baloo')).status, 403);
    assert.equal((await as('Baloo', 'PATCH', `/api/schedule/templates/${small.id}`, { name: 'x', startsAt: '14:00', endsAt: '17:30' })).status, 403);
    assert.equal((await as('Baloo', 'DELETE', `/api/schedule/templates/${small.id}`)).status, 403);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/templates/${large.id}`)).status, 404);
    assert.equal((await template({ name: '' })).data.field, 'name');
    assert.equal((await template({ startsAt: null, endsAt: null })).data.field, 'startsAt');
    assert.equal((await template({ endsAt: '13:00' })).data.field, 'endsAt');
  });

  test('the councils the unit staff adds in the CU are in the schedule of their scout year, with their hours and their place', async () => {
    const { as, open } = await withSchedule();
    await as('Hathi', 'POST', '/api/cu/meetings', { day: '2027-03-10', startsAt: '20:00', endsAt: '22:30', place: 'Local du SU' });
    await as('Hathi', 'POST', '/api/cu/meetings', { day: '2027-09-08', startsAt: null, endsAt: null, place: '' });
    assert.deepEqual((await open('Mowgli')).councils, [{ day: '2027-03-10', startsAt: '20:00', endsAt: '22:30', place: 'Local du SU' }]);
    assert.deepEqual((await open('Mowgli', 2027)).councils, [{ day: '2027-09-08', startsAt: null, endsAt: null, place: null }]);
    assert.ok((await open('Baloo')).years.includes(2027));
  });
});

const SCOPE = 'openid email https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/calendar.events';

/**
 * The schedule of a unit whose meetings are in a Google Calendar made by hand, « reunions », which
 * an administrator linked and chose; [sent] waits for the calendar to have received every change.
 */
async function withAgenda(events = {}) {
  const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: SCOPE } });
  google.calendars.set('reunions', { email: 'unite@gmail.com', summary: 'Réunions', events: new Map(Object.entries(events)) });
  const s = await withSchedule(googleConfig(google));
  const { call, admin } = s;
  await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'code-1' } });
  await call('/api/admin/meetings', { method: 'PATCH', token: admin, body: { calendarId: 'reunions' } });
  const sent = () => call('/api/admin/meetings/send', { method: 'POST', token: admin });
  /** « schedule1: Réunion 14-18 2026-10-04T14:00 » for each event of the calendar, the first one first. */
  const shown = (calendarId = 'reunions') =>
    [...google.calendars.get(calendarId).events]
      .map(([id, e]) => `${id}: ${e.summary} ${e.start.date ? `${e.start.date}/${e.end.date}` : `${e.start.dateTime.slice(0, 16)}/${e.end.dateTime.slice(11, 16)}`}`)
      .sort((a, b) => a.split(' ').at(-1).localeCompare(b.split(' ').at(-1)));
  return { ...s, google, sent, shown, events: google.calendars.get('reunions').events };
}

const timed = (summary, from, to, more = {}) => ({ summary, start: { dateTime: from }, end: { dateTime: to }, ...more });
const days = (summary, from, to) => ({ summary, start: { date: from }, end: { date: to } });

describe('Calendrier: the schedule and the Google Calendar of the meetings', () => {
  test('opening the schedule brings the events of the meetings’ calendar into it, of every scout year, each under its title and of the kind its title tells; opened again, they are there once', async () => {
    const { planned, open } = await withAgenda({
      a: timed('Réunion 14-18', '2026-10-04T12:00:00Z', '2026-10-04T16:00:00Z'),
      b: days('WE de Toussaint', '2026-10-16', '2026-10-19'),
      c: timed('Pour les staff, CU', '2026-11-15T10:00:00Z', '2026-11-15T12:00:00Z'),
      d: days('Grand camp des pionniers', '2027-07-25', '2027-08-08'),
      e: timed(undefined, '2026-12-05T16:00:00Z', '2026-12-05T23:00:00Z'),
      f: days('Souper baladins', '2027-02-20', '2027-02-21'),
      g: timed('Veillée de Noël', '2026-12-19T16:00:00Z', '2026-12-19T21:00:00Z'),
      h: timed('Réunion 99ème', '2024-09-22T12:00:00Z', '2024-09-22T16:00:00Z'),
    });
    const all = [
      '2026-10-04 14:00-18:00 Réunion 14-18',
      '2026-10-16/2026-10-18 WE de Toussaint',
      '2026-11-15 11:00-13:00 Pour les staff, CU',
      '2026-12-05 17:00-00:00 Sans titre',
      '2026-12-19 17:00-22:00 Veillée de Noël',
      '2027-02-20 Souper baladins',
      '2027-07-25/2027-08-07 Grand camp des pionniers',
    ];
    assert.deepEqual(await planned('Mowgli'), all);
    assert.deepEqual(await planned('Hathi'), all);
    assert.deepEqual((await open()).activities.map((a) => a.kind), ['meeting', 'weekend', 'other', 'other', 'christmas', 'souper', 'camp']);
    assert.deepEqual(await planned('Baloo', 2024), ['2024-09-22 14:00-18:00 Réunion 99ème']);
    assert.ok((await open()).years.includes(2024));
  });

  test('an event changed in the calendar is changed in the schedule, whether it came from there or was planned here; deleted there, it leaves the schedule', async () => {
    const { plan, planned, sent, events } = await withAgenda({ a: timed('Réunion 14-18', '2026-10-04T12:00:00Z', '2026-10-04T16:00:00Z') });
    await plan(['2026-10-11'], { title: 'Réunion du 11' });
    await sent();
    assert.deepEqual(await planned(), ['2026-10-04 14:00-18:00 Réunion 14-18', '2026-10-11 14:00-18:00 Réunion du 11']);
    events.set('a', timed('Réunion 9h30-17', '2026-10-03T07:30:00Z', '2026-10-03T15:00:00Z'));
    events.set('schedule2', days('Réunion au bois', '2099-10-11', '2099-10-12'));
    assert.deepEqual(await planned(), ['2026-10-03 09:30-17:00 Réunion 9h30-17']);
    assert.deepEqual(await planned('Hathi', 2099), ['2099-10-11 Réunion au bois']);
    events.clear();
    assert.deepEqual([await planned(), await planned('Hathi', 2099)], [[], []]);
  });

  test('the kind and the sections the unit staff chose stay when the event gets another title in the calendar; those its title told follow the new one', async () => {
    const { change, open, sent, events, sections } = await withAgenda({ a: days('Fête', '2026-10-10', '2026-10-11'), b: days('Fête', '2026-10-17', '2026-10-18') });
    const [first] = (await open()).activities;
    await change(first.id, { kind: 'weekend', fromDay: '2026-10-10', toDay: '2026-10-10', startsAt: null, endsAt: null, title: 'Fête', sectionIds: [sections.staff] });
    await sent();
    for (const id of ['a', 'b']) events.get(id).summary = 'Souper de la meute';
    assert.deepEqual((await open()).activities.map((a) => [a.title, a.kind, a.sectionIds]), [
      ['Souper de la meute', 'weekend', [sections.staff]],
      ['Souper de la meute', 'souper', [sections.louveteaux]],
    ]);
  });

  test('what changed on both sides is as the app has it, and Google not answering leaves the schedule as it was, and says so', async () => {
    const { plan, change, open, planned, events, google } = await withAgenda({ a: days('Souper Rangers', '2026-10-10', '2026-10-11') });
    const [souper] = (await open()).activities;
    google.down = true;
    await change(souper.id, { kind: 'souper', fromDay: '2026-10-17', toDay: '2026-10-17', startsAt: null, endsAt: null, title: 'Souper Rangers' });
    await plan(['2026-10-04']);
    const held = ['2026-10-04 14:00-18:00 Réunion 14-18', '2026-10-17 Souper Rangers'];
    assert.deepEqual([(await open()).agenda, await planned()], [{ linked: true, receives: true, due: 2, failed: true }, held]);
    events.set('a', days('Souper des Rangers', '2026-10-24', '2026-10-25'));
    google.down = false;
    assert.deepEqual([(await open()).agenda, await planned()], [{ linked: true, receives: true, due: 0, failed: false }, held]);
    assert.equal(events.get('a').start.date, '2026-10-17');
  });

  test('the server brings the two to the same by itself, without anyone opening the schedule', async () => {
    const { app, plan, db, google, shown, events } = await withAgenda();
    await app.syncSchedule();
    google.down = true;
    await plan(['2026-10-04']);
    await app.syncSchedule();
    google.down = false;
    events.set('a', days('Souper Rangers', '2026-10-10', '2026-10-11'));
    assert.equal(await app.syncSchedule(), true);
    assert.deepEqual(shown(), ['schedule1: Réunion 14-18 2026-10-04T14:00/18:00', 'a: Souper Rangers 2026-10-10/2026-10-11']);
    assert.equal(db.prepare('SELECT COUNT(*) AS n FROM schedule_activities').get().n, 2);
  });

  test('when an administrator chooses another calendar, what came from the one before leaves the schedule and stays there; what was planned here stays, and goes to the new one', async () => {
    const day = (n) => addDays(belgianNow().slice(0, 10), n);
    const { plan, sent, google, call, admin, open } = await withAgenda({ a: days('Souper Rangers', day(2), day(3)) });
    google.calendars.set('autre', { email: 'unite@gmail.com', summary: 'Autre', events: new Map([['b', days('Hike', day(3), day(4))]]) });
    await plan([day(-400)], { title: 'Passée' });
    await plan([day(1)], { title: 'À venir' });
    await sent();
    const titles = async () => (await Promise.all([day(-400), day(1), day(3)].map(scoutYearOf).filter((y, i, all) => all.indexOf(y) === i).map((y) => open('Hathi', y)))).flatMap((p) => p.activities.map((a) => a.title)).sort();
    assert.deepEqual(await titles(), ['Passée', 'Souper Rangers', 'À venir']);
    await call('/api/admin/meetings', { method: 'PATCH', token: admin, body: { calendarId: 'autre' } });
    assert.deepEqual(await titles(), ['Hike', 'Passée', 'À venir']);
    const idsIn = (id) => [...google.calendars.get(id).events.keys()].sort();
    assert.deepEqual([idsIn('reunions'), idsIn('autre')], [['a', 'schedule2', 'schedule3'], ['b', 'schedule3']]);
  });

  test('an activity until midnight, as the calendar may have it, is changed here and stays until midnight there', async () => {
    const { open, change, sent, shown } = await withAgenda({ a: timed('Veillée de Noël', '2026-12-19T16:00:00Z', '2026-12-19T23:00:00Z') });
    const [vigil] = (await open()).activities;
    assert.equal((await change(vigil.id, { kind: 'christmas', fromDay: '2026-12-19', toDay: '2026-12-19', startsAt: '18:00', endsAt: '00:00', title: 'Veillée de Noël' })).status, 200);
    await sent();
    assert.deepEqual(shown(), ['a: Veillée de Noël 2026-12-19T18:00/00:00']);
    assert.deepEqual((await open()).activities.map((a) => [a.fromDay, a.toDay, a.startsAt, a.endsAt]), [['2026-12-19', '2026-12-19', '18:00', '00:00']]);
  });

  test('an event taken from the calendar is for the sections of animés its title names, by their name or their branch’s, or for all but those after « sauf »; for all of them otherwise, never for the unit staff', async () => {
    const { open, sections } = await withAgenda({
      a: days('Souper La Troupe Rangers', '2026-10-10', '2026-10-11'),
      b: days('Réunion 99ème (sauf Meute Fleur Rouge)', '2026-10-11', '2026-10-12'),
      c: days('départ camp meute (sauf ainés)', '2027-08-04', '2027-08-05'),
      d: days('Fin camp des troupes', '2027-08-15', '2027-08-16'),
      e: days('Réunion animée par le staff d’unité', '2027-05-30', '2027-05-31'),
    });
    const { louveteaux, eclaireurs } = sections;
    assert.deepEqual(
      (await open()).activities.map((a) => [a.title, a.sectionIds]),
      [
        ['Souper La Troupe Rangers', [eclaireurs]],
        ['Réunion 99ème (sauf Meute Fleur Rouge)', [eclaireurs]],
        ['Réunion animée par le staff d’unité', [louveteaux, eclaireurs]],
        ['départ camp meute (sauf ainés)', [louveteaux]],
        ['Fin camp des troupes', [eclaireurs]],
      ],
    );
  });

  test('the calendar shows an activity planned in the app under its title, on its whole days or at its hours in Belgium, follows it when it changes, and loses it when it is deleted', async () => {
    const { plan, change, open, as, sent, shown, google } = await withAgenda();
    await plan(['2026-10-04']);
    await plan([{ fromDay: '2026-10-16', toDay: '2026-10-18' }], { kind: 'weekend', startsAt: null, endsAt: null, title: 'Weekend de Toussaint' });
    assert.equal((await sent()).data.meetings.due, 0);
    assert.deepEqual(shown(), ['schedule1: Réunion 14-18 2026-10-04T14:00/18:00', 'schedule2: Weekend de Toussaint 2026-10-16/2026-10-19']);
    assert.equal(google.calendars.get('reunions').events.get('schedule1').start.timeZone, 'Europe/Brussels');
    const [meeting, weekend] = (await open()).activities;
    await change(meeting.id, { fromDay: '2026-10-11', toDay: '2026-10-11', startsAt: null, endsAt: null, title: 'Réunion' });
    await as('Hathi', 'DELETE', `/api/schedule/activities/${weekend.id}`);
    await sent();
    assert.deepEqual(shown(), ['schedule1: Réunion 2026-10-11/2026-10-12']);
    assert.deepEqual((await open()).agenda, { linked: true, receives: true, due: 0, failed: false });
  });

  test('an event taken from the calendar stays the same event when its activity changes, with the description it had; deleted here, it leaves the calendar', async () => {
    const { change, open, as, sent, shown, events } = await withAgenda({
      a: timed('Réunion 14-18', '2026-10-04T12:00:00Z', '2026-10-04T16:00:00Z', { description: 'Prends ton foulard' }),
      b: days('Souper Rangers', '2026-10-10', '2026-10-11'),
    });
    const [meeting, souper] = (await open()).activities;
    await change(meeting.id, { fromDay: '2026-10-04', toDay: '2026-10-04', startsAt: '09:30', endsAt: '17:00', title: 'Réunion 9h30-17' });
    await change(souper.id, { kind: 'other', fromDay: '2026-10-10', toDay: '2026-10-10', startsAt: '18:30', endsAt: '22:00', title: 'Souper Rangers' });
    await sent();
    assert.deepEqual(shown(), ['a: Réunion 9h30-17 2026-10-04T09:30/17:00', 'b: Souper Rangers 2026-10-10T18:30/22:00']);
    assert.equal(events.get('a').description, 'Prends ton foulard');
    assert.equal(events.get('b').start.date, undefined);
    await as('Hathi', 'DELETE', `/api/schedule/activities/${meeting.id}`);
    await sent();
    assert.deepEqual(shown(), ['b: Souper Rangers 2026-10-10T18:30/22:00']);
  });

  test('an event deleted by hand in the calendar while its activity changes here is made anew', async () => {
    const { change, open, planned, shown, events, google } = await withAgenda({ a: days('Souper Rangers', '2026-10-10', '2026-10-11') });
    const [souper] = (await open()).activities;
    google.down = true;
    await change(souper.id, { kind: 'souper', fromDay: '2026-10-17', toDay: '2026-10-17', startsAt: null, endsAt: null, title: 'Souper Rangers' });
    events.delete('a');
    google.down = false;
    assert.deepEqual(await planned(), ['2026-10-17 Souper Rangers']);
    assert.deepEqual(shown(), ['schedule1: Souper Rangers 2026-10-17/2026-10-18']);
  });

  test('a council the unit staff adds in the CU goes to the meetings’ calendar as « Pour les staffs, CU », at its hours and its place; it follows what is changed of it, leaves with it, and stays the CU’s to change', async () => {
    const { as, sent, shown, events, open } = await withAgenda({ a: timed('Pour les staff, CU', '2001-11-15T10:00:00Z', '2001-11-15T12:00:00Z') });
    const today = belgianNow().slice(0, 10);
    const [first, moved, second] = [30, 37, 60].map((days) => addDays(today, days));
    await as('Hathi', 'POST', '/api/cu/meetings', { day: first, startsAt: '20:00', endsAt: '22:30', place: 'Local du SU' });
    await as('Hathi', 'POST', '/api/cu/meetings', { day: second, startsAt: '21:00', endsAt: '00:30', place: '' });
    await sent();
    const own = () => shown().filter((e) => e.startsWith('council'));
    assert.deepEqual(own(), [`council1: Pour les staffs, CU ${first}T20:00/22:30`, `council2: Pour les staffs, CU ${second}T21:00/00:30`]);
    assert.deepEqual([events.get('council1').location, events.get('council2').location, events.get('council2').end.dateTime], ['Local du SU', undefined, `${addDays(second, 1)}T00:30:00`]);
    const next = async () => (await as('Baloo', 'GET', '/api/cu')).data.upcoming.map((c) => [c.day, c.startsAt, c.inCalendar, c.added]);
    assert.deepEqual(await next(), [[first, '20:00', false, true], [second, '21:00', false, true]]);
    const meetings = (await as('Baloo', 'GET', `/api/tasks/meetings?fromDay=${first}&toDay=${first}`)).data.meetings;
    assert.deepEqual(meetings.map((m) => [m.title, m.fromDay, m.startsAt]), [['CU', first, '20:00']]);
    for (const day of [first, second]) assert.deepEqual((await open('Hathi', scoutYearOf(day))).activities, []);

    await as('Hathi', 'PATCH', `/api/cu/meetings/${first}`, { day: moved, startsAt: null, endsAt: null, place: '' });
    await as('Hathi', 'DELETE', `/api/cu/meetings/${second}`);
    await sent();
    assert.deepEqual(own(), [`council1: Pour les staffs, CU ${moved}/${addDays(moved, 1)}`]);
    assert.equal(events.get('council1').location, undefined);
    assert.equal(events.get('a').summary, 'Pour les staff, CU');
  });

  test('while Google does not answer, what the unit staff plans is kept and stays due; an administrator sends it once Google answers', async () => {
    const { plan, open, sent, shown, google } = await withAgenda();
    google.down = true;
    assert.equal((await plan(['2026-10-04', '2026-10-11'])).status, 201);
    assert.equal((await sent()).data.error, 'calendar_unavailable');
    assert.deepEqual([(await open()).agenda.due, shown()], [2, []]);
    google.down = false;
    assert.equal((await sent()).data.meetings.due, 0);
    assert.equal(shown().length, 2);
  });

  test('an account linked when the app only read the meetings writes nothing there until an administrator links it again; a calendar chosen then receives what is to come', async () => {
    const { plan, open, sent, shown, db, call, admin } = await withAgenda();
    db.exec('UPDATE meetings_calendar SET writes = 0');
    await plan(['2099-10-04']);
    assert.deepEqual((await open()).agenda, { linked: true, receives: false, due: 1, failed: false });
    assert.equal((await sent()).data.error, 'calendar_not_linked');
    assert.deepEqual(shown(), []);
    const linked = await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'code-1' } });
    assert.deepEqual([linked.data.meetings.writes, linked.data.meetings.calendarId], [true, 'reunions']);
    await sent();
    assert.deepEqual(shown(), ['schedule1: Réunion 14-18 2099-10-04T14:00/18:00']);
  });

  test('the events of the meetings’ calendar in a scout year after the next come into the schedule once an administrator adds that year', async () => {
    const later = scoutYearOf(belgianNow().slice(0, 10)) + 3;
    const { planned, call, admin } = await withAgenda({ a: days('Fête d’unité', `${later}-10-17`, `${later}-10-18`) });
    assert.deepEqual(await planned('Hathi', later), []);
    await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: later } });
    assert.deepEqual(await planned('Hathi', later), [`${later}-10-17 Fête d’unité`]);
  });

  test('without a calendar of the meetings, the schedule is planned all the same, and says none is linked', async () => {
    const { plan, open, planned } = await withSchedule();
    await plan(['2026-10-04']);
    assert.deepEqual((await open()).agenda, { linked: false, receives: false, due: 1, failed: false });
    assert.equal((await planned()).length, 1);
  });
});

const NEXT = scoutYearOf(belgianNow().slice(0, 10)) + 1;
// A day of the scout year under way, then days of the one to come.
const [MARCH, SEPTEMBER, OCTOBER, NOVEMBER, DECEMBER] = [`${NEXT}-03-07`, `${NEXT}-09-20`, `${NEXT}-10-04`, `${NEXT}-11-08`, `${NEXT}-12-06`];
const meetingOn = (day) => `${day} 14:00-18:00 Réunion 14-18`;
const eventOn = (day) => `Réunion 14-18 ${day}T14:00/18:00`;

/**
 * The schedule of a unit that keeps its drafts in « brouillon », another calendar of the account,
 * which holds [drafts] already, and which the schedule has read.
 */
async function withDrafts(drafts = {}) {
  const s = await withAgenda();
  const { google, call, admin, as, open } = s;
  google.calendars.set('brouillon', { email: 'unite@gmail.com', summary: 'Brouillon', events: new Map(Object.entries(drafts)) });
  const chooseDrafts = (calendarId) => call('/api/admin/meetings/draft', { method: 'PATCH', token: admin, body: { calendarId } });
  await chooseDrafts('brouillon');
  await open();
  const publish = (who = 'Hathi', year = NEXT) => as(who, 'POST', '/api/schedule/published', { year });
  return { ...s, chooseDrafts, publish, draftEvents: google.calendars.get('brouillon').events };
}

describe('Calendrier: the drafts of the scout year to come, in another Google Calendar', () => {
  test('with a calendar of the drafts, what the unit staff plans for the scout year to come is a draft: it goes to that calendar, not to the meetings’, and only the unit staff and the administrators read it; the year under way is planned as before', async () => {
    const { plan, open, sent, shown, call, admin } = await withDrafts();
    await plan([OCTOBER, MARCH]);
    await sent();
    assert.deepEqual([shown(), shown('brouillon')], [[`schedule2: ${eventOn(MARCH)}`], [`schedule1: ${eventOn(OCTOBER)}`]]);
    const page = await open('Hathi', NEXT);
    assert.deepEqual([page.drafts, page.activities.map((a) => a.draft)], [true, [true]]);
    assert.equal((await call(`/api/schedule?year=${NEXT}`, { token: admin })).data.activities.length, 1);
    for (const who of ['Baloo', 'Mowgli']) {
      const theirs = await open(who, NEXT);
      assert.deepEqual([theirs.drafts, theirs.activities, theirs.years.includes(NEXT)], [false, [], false]);
    }
    const underWay = await open('Baloo', NEXT - 1);
    assert.deepEqual([underWay.drafts, underWay.activities.map((a) => a.draft)], [false, [false]]);
    await plan([`${NEXT}-09-05`]);
    const september = async (who) => (await open(who, NEXT - 1)).beside.activities.map((a) => a.draft);
    assert.deepEqual([await september('Hathi'), await september('Baloo')], [[true], []]);
  });

  test('the unit staff publishes the scout year to come: its drafts move to the meetings’ calendar, an event with the description it had, and every member reads them; what is planned in that year from then on is published at once, and an animateur publishes nothing', async () => {
    const { plan, open, planned, sent, shown, publish, events } = await withDrafts({
      a: timed('Réunion de rentrée', `${SEPTEMBER}T12:00:00Z`, `${SEPTEMBER}T16:00:00Z`, { description: 'Prends ton foulard' }),
    });
    await plan([OCTOBER]);
    await sent();
    assert.deepEqual((await open('Hathi', NEXT)).activities.map((a) => a.draft), [true, true]);
    assert.equal((await publish('Baloo')).status, 403);
    assert.equal((await publish('Hathi', 'x')).data.field, 'year');
    assert.equal((await publish()).status, 200);
    await sent();
    assert.deepEqual([shown(), shown('brouillon')], [[`a: Réunion de rentrée ${SEPTEMBER}T14:00/18:00`, `schedule2: ${eventOn(OCTOBER)}`], []]);
    assert.equal(events.get('a').description, 'Prends ton foulard');
    assert.deepEqual(await planned('Mowgli', NEXT), [`${SEPTEMBER} 14:00-18:00 Réunion de rentrée`, meetingOn(OCTOBER)]);
    await plan([NOVEMBER]);
    await sent();
    const page = await open('Hathi', NEXT);
    assert.deepEqual([page.drafts, page.activities.map((a) => a.draft)], [false, [false, false, false]]);
    assert.deepEqual([shown().at(-1), shown('brouillon')], [`schedule3: ${eventOn(NOVEMBER)}`, []]);
  });

  test('an event added, changed or deleted in the calendar of the drafts is a draft added, changed or deleted in the schedule; a draft changed or deleted here is so there, and the meetings’ calendar has none of it', async () => {
    const { open, planned, change, as, sent, shown, draftEvents } = await withDrafts({
      a: days('WE de rentrée', `${NEXT}-09-25`, `${NEXT}-09-28`),
      b: days('Souper Rangers', `${NEXT}-10-10`, `${NEXT}-10-11`),
    });
    assert.deepEqual((await open('Hathi', NEXT)).activities.map((a) => [a.title, a.kind, a.draft]), [['WE de rentrée', 'weekend', true], ['Souper Rangers', 'souper', true]]);
    assert.deepEqual(await planned('Baloo', NEXT), []);
    draftEvents.set('a', days('WE de rentrée', `${NEXT}-10-02`, `${NEXT}-10-05`));
    draftEvents.delete('b');
    draftEvents.set('c', days('Hike', `${NEXT}-11-07`, `${NEXT}-11-08`));
    assert.deepEqual(await planned('Hathi', NEXT), [`${NEXT}-10-02/${NEXT}-10-04 WE de rentrée`, `${NEXT}-11-07 Hike`]);
    const [weekend, hike] = (await open('Hathi', NEXT)).activities;
    await change(weekend.id, { kind: 'weekend', fromDay: `${NEXT}-10-09`, toDay: `${NEXT}-10-11`, startsAt: null, endsAt: null, title: 'Weekend de rentrée' });
    await as('Hathi', 'DELETE', `/api/schedule/activities/${hike.id}`);
    assert.equal((await sent()).data.meetings.due, 0);
    assert.deepEqual([shown('brouillon'), shown()], [[`a: Weekend de rentrée ${NEXT}-10-09/${NEXT}-10-12`], []]);
    assert.deepEqual(await planned('Hathi', NEXT), [`${NEXT}-10-09/${NEXT}-10-11 Weekend de rentrée`]);
  });

  test('an event Google does not move is made anew in the meetings’ calendar when its year is published, and leaves the calendar of the drafts', async () => {
    const { planned, sent, shown, publish } = await withDrafts({ a: { ...days('Fête d’unité', `${NEXT}-10-17`, `${NEXT}-10-18`), eventType: 'birthday' } });
    await publish();
    assert.equal((await sent()).data.meetings.due, 0);
    assert.deepEqual([shown(), shown('brouillon')], [[`schedule1: Fête d’unité ${NEXT}-10-17/${NEXT}-10-18`], []]);
    assert.deepEqual(await planned('Mowgli', NEXT), [`${NEXT}-10-17 Fête d’unité`]);
  });

  test('an event moved by hand from the calendar of the drafts to the meetings’ is the same activity, published, with the sections the unit staff chose; so is a draft planned here', async () => {
    const { plan, open, change, sent, events, draftEvents, sections, animes } = await withDrafts({ a: days('Fête', `${NEXT}-10-17`, `${NEXT}-10-18`) });
    await plan([OCTOBER]);
    const [meeting, party] = (await open('Hathi', NEXT)).activities;
    await change(party.id, { kind: 'other', fromDay: `${NEXT}-10-17`, toDay: `${NEXT}-10-17`, startsAt: null, endsAt: null, title: 'Fête', sectionIds: [sections.staff] });
    await sent();
    for (const id of ['a', `schedule${meeting.id}`]) {
      events.set(id, draftEvents.get(id));
      draftEvents.delete(id);
    }
    assert.deepEqual((await open('Baloo', NEXT)).activities.map((a) => [a.id, a.title, a.draft, a.sectionIds]), [
      [meeting.id, 'Réunion 14-18', false, animes],
      [party.id, 'Fête', false, [sections.staff]],
    ]);
  });

  test('an administrator chooses the calendar of the drafts among the others of the account, and gives it up: the drafts it brought leave the schedule and stay there, those planned here wait for another, and the year to come is planned as the one under way', async () => {
    const { plan, open, planned, as, sent, shown, chooseDrafts, call, admin, google, draftEvents } = await withDrafts({ a: days('Fête', `${NEXT}-10-17`, `${NEXT}-10-18`) });
    const link = (await call('/api/admin/meetings', { token: admin })).data.meetings;
    assert.deepEqual([link.calendarName, link.draftCalendarId, link.draftCalendarName], ['Réunions', 'brouillon', 'Brouillon']);
    assert.equal((await chooseDrafts('reunions')).data.field, 'calendarId');
    assert.equal((await chooseDrafts('inconnu')).data.field, 'calendarId');
    assert.equal((await call('/api/admin/meetings', { method: 'PATCH', token: admin, body: { calendarId: 'brouillon' } })).data.field, 'calendarId');
    await plan([OCTOBER, NOVEMBER]);
    await sent();
    assert.deepEqual(await planned('Hathi', NEXT), [meetingOn(OCTOBER), `${NEXT}-10-17 Fête`, meetingOn(NOVEMBER)]);

    assert.equal((await chooseDrafts(null)).data.meetings.draftCalendarId, null);
    assert.deepEqual(await planned('Hathi', NEXT), [meetingOn(OCTOBER), meetingOn(NOVEMBER)]);
    assert.equal(draftEvents.has('a'), true);
    const [october] = (await open('Hathi', NEXT)).activities;
    await as('Hathi', 'DELETE', `/api/schedule/activities/${october.id}`);
    await plan([DECEMBER]);
    assert.equal((await sent()).data.meetings.due, 0);
    assert.deepEqual(shown(), [`schedule4: ${eventOn(DECEMBER)}`]);
    assert.deepEqual([(await open('Hathi', NEXT)).drafts, await planned('Hathi', NEXT), await planned('Baloo', NEXT)], [false, [meetingOn(NOVEMBER), meetingOn(DECEMBER)], [meetingOn(DECEMBER)]]);

    google.calendars.set('autre', { email: 'unite@gmail.com', summary: 'Autre', events: new Map() });
    await chooseDrafts('autre');
    await sent();
    assert.deepEqual(shown('autre'), [`schedule3: ${eventOn(NOVEMBER)}`]);
  });

  test('the same account linked again keeps its calendar of the drafts; no calendar is for the drafts before the meetings’ is chosen', async () => {
    const { call, admin } = await withDrafts();
    assert.equal((await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'code-1' } })).data.meetings.draftCalendarId, 'brouillon');
    await call('/api/admin/meetings', { method: 'DELETE', token: admin });
    const chosen = () => call('/api/admin/meetings/draft', { method: 'PATCH', token: admin, body: { calendarId: 'brouillon' } });
    assert.equal((await chosen()).data.error, 'calendar_not_linked');
    assert.equal((await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'code-1' } })).data.meetings.draftCalendarId, null);
    assert.equal((await chosen()).data.error, 'calendar_not_linked');
  });
});

test('a database of before has no draft, and its meetings’ calendar still loses the events it was to lose', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 90);
  db.exec(`INSERT INTO schedule_activities (kind, from_day, to_day, title) VALUES ('meeting', '2026-10-10', '2026-10-10', 'Réunion');
    INSERT INTO meetings_gone_events (event_id) VALUES ('schedule7');`);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT draft FROM schedule_activities').all().map((a) => a.draft), [0]);
  assert.deepEqual(db.prepare('SELECT event_id, draft FROM meetings_gone_events').all().map((e) => [e.event_id, e.draft]), [['schedule7', 0]]);
});

test('a database of before knows its soupers and its « Veillées de Noël » by their title, and never gives the id of a deleted activity again', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 88);
  db.exec(`INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 0);
    INSERT INTO meetings_calendar (id, email, refresh_token, calendar_id, calendar_name, linked_at, writes) VALUES (1, 'a@b.be', 't', 'reunions', 'Réunions', 0, 1);`);
  const insert = db.prepare("INSERT INTO schedule_activities (kind, from_day, to_day, title, event_id, calendar_due) VALUES (?, '2026-10-10', '2026-10-10', ?, ?, ?)");
  for (const row of [['other', 'Souper Meute', 'a', 0], ['other', 'Veillée de Noël', null, 0], ['meeting', 'Réunion', null, 1], ['other', 'Fête', null, 1]]) insert.run(...row);
  db.exec('INSERT INTO schedule_activity_sections (activity_id, section_id) VALUES (1, 1); DELETE FROM schedule_activities WHERE id = 4');
  migrate(db);
  assert.deepEqual(db.prepare('SELECT id, kind, calendar_id FROM schedule_activities ORDER BY id').all().map((a) => [a.id, a.kind, a.calendar_id]), [
    [1, 'souper', 'reunions'],
    [2, 'christmas', 'reunions'],
    [3, 'meeting', null],
  ]);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM schedule_activity_sections').get().n, 1);
  insert.run('meeting', 'Réunion', null, 1);
  assert.equal(db.prepare('SELECT MAX(id) AS id FROM schedule_activities').get().id, 5);
});
