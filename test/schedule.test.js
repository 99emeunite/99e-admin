import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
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
  const take = (year = 2026, who = 'Hathi') => as(who, 'POST', '/api/schedule/import', { year });
  return { ...s, as, animes, plan, change, open, planned, template, take };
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
    assert.deepEqual([(await page('Hathi')).year, (await page('Hathi')).years], [current, [current + 1, current, current - 2]]);
    assert.deepEqual((await page('Baloo')).years, [current, current - 2]);
    assert.equal((await as('Hathi', 'GET', '/api/schedule?year=x')).data.field, 'year');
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
  const take = (year = 2026, who = 'Hathi') => s.as(who, 'POST', '/api/schedule/import', { year });
  /** « schedule1: Réunion 14-18 2026-10-04T14:00 » for each event of the calendar, the first one first. */
  const shown = () =>
    [...google.calendars.get('reunions').events]
      .map(([id, e]) => `${id}: ${e.summary} ${e.start.date ? `${e.start.date}/${e.end.date}` : `${e.start.dateTime.slice(0, 16)}/${e.end.dateTime.slice(11, 16)}`}`)
      .sort((a, b) => a.split(' ').at(-1).localeCompare(b.split(' ').at(-1)));
  return { ...s, google, sent, take, shown };
}

const timed = (summary, from, to, more = {}) => ({ summary, start: { dateTime: from }, end: { dateTime: to }, ...more });
const days = (summary, from, to) => ({ summary, start: { date: from }, end: { date: to } });

describe('Calendrier: the schedule and the Google Calendar of the meetings', () => {
  test('the unit staff takes the events of the meetings’ calendar in a scout year into the schedule, each under its title, of the kind its title tells; taken again, they are there once', async () => {
    const { take, planned, open, as } = await withAgenda({
      a: timed('Réunion 14-18', '2026-10-04T12:00:00Z', '2026-10-04T16:00:00Z'),
      b: days('WE de Toussaint', '2026-10-16', '2026-10-19'),
      c: timed('Pour les staff, CU', '2026-11-15T10:00:00Z', '2026-11-15T12:00:00Z'),
      d: days('Grand camp des pionniers', '2027-07-25', '2027-08-08'),
      e: timed(undefined, '2026-12-19T16:00:00Z', '2026-12-19T21:00:00Z'),
      f: timed('Réunion 9-17', '2027-09-05T07:00:00Z', '2027-09-05T15:00:00Z'),
    });
    assert.equal((await take(2026, 'Baloo')).status, 403);
    assert.deepEqual((await take()).data, { imported: 5 });
    assert.deepEqual(await planned('Baloo'), [
      '2026-10-04 14:00-18:00 Réunion 14-18',
      '2026-10-16/2026-10-18 WE de Toussaint',
      '2026-11-15 11:00-13:00 Pour les staff, CU',
      '2026-12-19 17:00-22:00 Sans titre',
      '2027-07-25/2027-08-07 Grand camp des pionniers',
    ]);
    assert.deepEqual((await open()).activities.map((a) => a.kind), ['meeting', 'weekend', 'other', 'other', 'camp']);
    assert.deepEqual((await take()).data, { imported: 0 });
    assert.equal((await planned()).length, 5);
    assert.equal((await as('Hathi', 'POST', '/api/schedule/import', { year: 'x' })).data.field, 'year');
  });

  test('an event taken from the calendar is for the sections of animés its title names, by their name or their branch’s, or for all but those after « sauf »; for all of them otherwise, never for the unit staff', async () => {
    const { take, open, sections } = await withAgenda({
      a: days('Souper La Troupe Rangers', '2026-10-10', '2026-10-11'),
      b: days('Réunion 99ème (sauf Meute Fleur Rouge)', '2026-10-11', '2026-10-12'),
      c: days('départ camp meute (sauf ainés)', '2027-08-04', '2027-08-05'),
      d: days('Fin camp des troupes', '2027-08-15', '2027-08-16'),
      e: days('Réunion animée par le staff d’unité', '2027-05-30', '2027-05-31'),
    });
    await take();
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
    assert.deepEqual((await open()).agenda, { linked: true, receives: true, due: 0 });
  });

  test('an event taken from the calendar stays the same event when its activity changes, with the description it had; deleted here, it leaves the calendar', async () => {
    const { take, change, open, as, sent, shown, google } = await withAgenda({
      a: timed('Réunion 14-18', '2026-10-04T12:00:00Z', '2026-10-04T16:00:00Z', { description: 'Prends ton foulard' }),
      b: days('Souper Rangers', '2026-10-10', '2026-10-11'),
    });
    await take();
    assert.equal((await sent()).data.meetings.due, 0);
    const [meeting, souper] = (await open()).activities;
    await change(meeting.id, { fromDay: '2026-10-04', toDay: '2026-10-04', startsAt: '09:30', endsAt: '17:00', title: 'Réunion 9h30-17' });
    await change(souper.id, { kind: 'other', fromDay: '2026-10-10', toDay: '2026-10-10', startsAt: '18:30', endsAt: '22:00', title: 'Souper Rangers' });
    await sent();
    assert.deepEqual(shown(), ['a: Réunion 9h30-17 2026-10-04T09:30/17:00', 'b: Souper Rangers 2026-10-10T18:30/22:00']);
    const events = google.calendars.get('reunions').events;
    assert.equal(events.get('a').description, 'Prends ton foulard');
    assert.equal(events.get('b').start.date, undefined);
    await as('Hathi', 'DELETE', `/api/schedule/activities/${meeting.id}`);
    await sent();
    assert.deepEqual(shown(), ['b: Souper Rangers 2026-10-10T18:30/22:00']);
  });

  test('an event taken into the schedule and deleted by hand in the calendar since is made anew when its activity changes, and is not taken a second time', async () => {
    const { take, change, open, sent, shown, google } = await withAgenda({ a: days('Souper Rangers', '2026-10-10', '2026-10-11') });
    await take();
    google.calendars.get('reunions').events.delete('a');
    const [souper] = (await open()).activities;
    await change(souper.id, { kind: 'other', fromDay: '2026-10-17', toDay: '2026-10-17', startsAt: null, endsAt: null, title: 'Souper Rangers' });
    await sent();
    assert.deepEqual(shown(), ['schedule1: Souper Rangers 2026-10-17/2026-10-18']);
    assert.deepEqual((await take()).data, { imported: 0 });
  });

  test('a council the unit staff adds in the CU goes to the meetings’ calendar as « Pour les staffs, CU », at its hours and its place; it follows what is changed of it, leaves with it, and stays the CU’s to change', async () => {
    const { as, sent, shown, google, take } = await withAgenda({ a: timed('Pour les staff, CU', '2001-11-15T10:00:00Z', '2001-11-15T12:00:00Z') });
    const today = belgianNow().slice(0, 10);
    const [first, moved, second] = [30, 37, 60].map((days) => addDays(today, days));
    await as('Hathi', 'POST', '/api/cu/meetings', { day: first, startsAt: '20:00', endsAt: '22:30', place: 'Local du SU' });
    await as('Hathi', 'POST', '/api/cu/meetings', { day: second, startsAt: '21:00', endsAt: '00:30', place: '' });
    await sent();
    const own = () => shown().filter((e) => e.startsWith('council'));
    assert.deepEqual(own(), [`council1: Pour les staffs, CU ${first}T20:00/22:30`, `council2: Pour les staffs, CU ${second}T21:00/00:30`]);
    const events = google.calendars.get('reunions').events;
    assert.deepEqual([events.get('council1').location, events.get('council2').location, events.get('council2').end.dateTime], ['Local du SU', undefined, `${addDays(second, 1)}T00:30:00`]);
    const next = async () => (await as('Baloo', 'GET', '/api/cu')).data.upcoming.map((c) => [c.day, c.startsAt, c.inCalendar, c.added]);
    assert.deepEqual(await next(), [[first, '20:00', false, true], [second, '21:00', false, true]]);
    const meetings = (await as('Baloo', 'GET', `/api/tasks/meetings?fromDay=${first}&toDay=${first}`)).data.meetings;
    assert.deepEqual(meetings.map((m) => [m.title, m.fromDay, m.startsAt]), [['CU', first, '20:00']]);
    for (const day of [first, second]) assert.deepEqual((await take(scoutYearOf(day))).data, { imported: 0 });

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
    assert.deepEqual((await open()).agenda, { linked: true, receives: false, due: 1 });
    assert.equal((await sent()).data.error, 'calendar_not_linked');
    assert.deepEqual(shown(), []);
    const linked = await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'code-1' } });
    assert.deepEqual([linked.data.meetings.writes, linked.data.meetings.calendarId], [true, 'reunions']);
    await sent();
    assert.deepEqual(shown(), ['schedule1: Réunion 14-18 2099-10-04T14:00/18:00']);
  });

  test('without a calendar of the meetings, the schedule is planned all the same, and says none is linked', async () => {
    const { plan, open, take, planned } = await withSchedule();
    await plan(['2026-10-04']);
    assert.deepEqual((await open()).agenda, { linked: false, receives: false, due: 1 });
    assert.equal((await take()).data.error, 'calendar_not_linked');
    assert.equal((await planned()).length, 1);
  });
});
