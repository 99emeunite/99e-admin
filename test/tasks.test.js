import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';
import { startUnit } from './unit.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { fakePush } from './fake-push.js';
import { belgianNow } from '../server/calendar.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const CALENDAR = 'openid email https://www.googleapis.com/auth/calendar.app.created https://www.googleapis.com/auth/calendar.calendarlist.readonly';

/** The day [n] days from today, in Belgium. */
const day = (n) => new Date(Date.parse(`${belgianNow().slice(0, 10)}T00:00:00Z`) + n * 86_400_000).toISOString().slice(0, 10);
const weekdayOf = (d) => new Date(`${d}T00:00:00Z`).getUTCDay() || 7;
/** MEUTE, TROUPE or STAFF, for a section's name or what holds it. */
const short = (text) => text.replace(/MEUTE FLEUR ROUGE|LA TROUPE RANGERS|Staff d[’']unité/g, (name) => /MEUTE|TROUPE|STAFF/i.exec(name)[0].toUpperCase());

async function start(config = {}) {
  const unit = await startUnit(servers, config);
  const { call, admin, tokens, sections } = unit;
  // As the app sends a task: every key, null for what it has not.
  const plan = (firstName, { branches, ...task }) =>
    call('/api/tasks', {
      method: 'POST',
      token: tokens[firstName],
      body: { name: 'Sortie des poubelles', description: null, fixedTaskId: null, weekday: null, startsAt: null, endsAt: null, skippedDays: [], turnWeeks: null, turnStarts: null, ...task, sectionIds: branches.map((b) => sections[b]) },
    });
  const page = async (firstName) => (await call('/api/tasks', { token: tokens[firstName] })).data;
  /** Each turn as « MEUTE from to », with « ✓ day » once done. */
  const turns = async (firstName = 'Hathi') =>
    (await page(firstName)).turns.map((t) => `${short(t.section)} ${t.fromDay} ${t.toDay}${t.doneOn ? ` ✓ ${t.doneOn}` : ''}`);
  const done = (firstName, id, doneOn) => call(`/api/tasks/turns/${id}/done`, { method: 'POST', token: tokens[firstName], body: { doneOn } });
  const offer = async (firstName, id) => (await call(`/api/tasks/turns/${id}/offer`, { method: 'POST', token: tokens[firstName] })).data.offer;
  const opened = (firstName, token) => call(`/api/tasks/offers/${token}`, { token: tokens[firstName] });
  const accept = (firstName, token, branch, turnId = null) =>
    call(`/api/tasks/offers/${token}`, { method: 'POST', token: tokens[firstName], body: { sectionId: sections[branch], turnId } });
  const link = (code) => call('/api/admin/calendar', { method: 'POST', token: admin, body: { code } });
  // Google is written to after the answer.
  const sent = () => call('/api/admin/calendar/send', { method: 'POST', token: admin });
  const fix = (body, id, firstName = 'Hathi') => call(`/api/fixed-tasks${id ? `/${id}` : ''}`, { method: id ? 'PATCH' : 'POST', token: tokens[firstName], body });
  const unfix = (id, firstName = 'Hathi') => call(`/api/fixed-tasks/${id}`, { method: 'DELETE', token: tokens[firstName] });
  return { ...unit, plan, page, turns, done, offer, opened, accept, link, sent, fix, unfix };
}

// January 2099 starts on a Thursday: its Mondays are the 5th, 12th, 19th and 26th.
const MONDAYS = { weekday: 1, fromDay: '2099-01-01', toDay: '2099-01-31' };

describe('The tasks of the premises', () => {
  test('the unit staff plans a task of every Monday: the sections take the Mondays one after the other, and every animateur reads the planning', async () => {
    const { plan, page, turns, sections } = await start();
    const planned = await plan('Hathi', { ...MONDAYS, turnWeeks: 1, branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual([planned.status, planned.data.turns], [201, 4]);

    const seen = await page('Kaa');
    assert.deepEqual(seen.tasks, [{ id: planned.data.id, name: 'Sortie des poubelles', description: null, fixed: null, weekday: 1, skippedDays: [], startsAt: null, endsAt: null }]);
    assert.deepEqual(await turns('Kaa'), ['MEUTE 2099-01-05 2099-01-05', 'TROUPE 2099-01-12 2099-01-12', 'MEUTE 2099-01-19 2099-01-19', 'TROUPE 2099-01-26 2099-01-26']);
    assert.deepEqual(
      seen.turns.map((t) => [t.canDo, t.canOffer]),
      [[false, false], [true, true], [false, false], [true, true]],
    );
    assert.deepEqual(seen.turns.map((t) => t.branch), ['louveteaux', 'eclaireurs', 'louveteaux', 'eclaireurs']);
    assert.deepEqual([seen.reads, seen.plans, seen.sections.map((s) => s.id), seen.everySection], [true, false, [sections.eclaireurs], []]);
    const staff = await page('Hathi');
    assert.deepEqual([staff.plans, staff.everySection.length, staff.turns.every((t) => t.canDo), staff.turns.some((t) => t.canOffer)], [true, 3, true, false]);
  });

  test('a task to do once between two meetings: each section has the Mondays from a meeting to the next, one or several, and the first one those before any meeting', async () => {
    const { plan, turns } = await start();
    // Meetings on Sunday the 4th, on Saturday the 17th and Sunday the 18th, and on Sunday the 25th.
    const planned = await plan('Hathi', { ...MONDAYS, turnStarts: ['2099-01-25', '2099-01-04', '2099-01-17', '2099-01-18', '2099-01-18'], branches: ['louveteaux', 'eclaireurs'] });
    assert.equal(planned.data.turns, 3);
    assert.deepEqual(await turns(), ['MEUTE 2099-01-05 2099-01-12', 'TROUPE 2099-01-19 2099-01-19', 'MEUTE 2099-01-26 2099-01-26']);

    // A meeting on the task's own day: that evening is the next section's.
    await plan('Hathi', { name: 'Nettoyage', ...MONDAYS, fromDay: '2099-02-01', toDay: '2099-02-28', turnStarts: ['2099-02-16'], branches: ['eclaireurs', 'louveteaux'] });
    assert.deepEqual((await turns()).slice(3), ['TROUPE 2099-02-02 2099-02-09', 'MEUTE 2099-02-16 2099-02-23']);

    // With a day taken off, and no meeting at all: one turn.
    await plan('Hathi', { name: 'Vaisselle', ...MONDAYS, fromDay: '2099-03-01', toDay: '2099-03-31', skippedDays: ['2099-03-09'], turnStarts: ['2099-03-08', '2099-03-15'], branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual((await turns()).slice(5), ['MEUTE 2099-03-02 2099-03-02', 'TROUPE 2099-03-16 2099-03-30']);
    await plan('Hathi', { name: 'Tonte', ...MONDAYS, fromDay: '2099-04-01', toDay: '2099-04-30', turnStarts: [], branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual((await turns()).slice(7), ['MEUTE 2099-04-06 2099-04-27']);
  });

  test('a cub reads no task, and only the unit staff plans them', async () => {
    const { plan, page } = await start();
    assert.equal((await plan('Baloo', { ...MONDAYS, branches: ['louveteaux'] })).status, 403);
    await plan('Hathi', { ...MONDAYS, branches: ['louveteaux'] });
    const { reads, tasks, turns } = await page('Mowgli');
    assert.deepEqual({ reads, tasks, turns }, { reads: false, tasks: [], turns: [] });
  });

  test('a task to do once in a turn of several weeks is its section’s from the first to the last day it may be done: a Monday, or any day', async () => {
    const { plan, turns } = await start();
    await plan('Hathi', { ...MONDAYS, turnWeeks: 2, branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual(await turns(), ['MEUTE 2099-01-05 2099-01-12', 'TROUPE 2099-01-19 2099-01-26']);
    await plan('Hathi', { name: 'Nettoyage des communs', fromDay: '2099-03-01', toDay: '2099-03-31', turnWeeks: 4, branches: ['eclaireurs', 'louveteaux'] });
    assert.deepEqual((await turns()).slice(2), ['TROUPE 2099-03-01 2099-03-28', 'MEUTE 2099-03-29 2099-03-31']);
  });

  test('a task to do once is every section’s it is given to, one or several: each has its own turn, on the same days, and ticks it for itself', async () => {
    const { plan, page, turns, done } = await start();
    const planned = await plan('Hathi', { name: 'Grand nettoyage', weekday: weekdayOf(day(0)), fromDay: day(0), toDay: day(0), branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual([planned.status, planned.data.turns], [201, 2]);
    assert.deepEqual(await turns(), [`MEUTE ${day(0)} ${day(0)}`, `TROUPE ${day(0)} ${day(0)}`]);
    const seen = await page('Kaa');
    assert.deepEqual([seen.tasks.length, seen.turns.map((t) => t.canDo)], [1, [false, true]]);
    await done('Kaa', seen.turns[1].id, day(0));
    assert.deepEqual(await turns(), [`MEUTE ${day(0)} ${day(0)}`, `TROUPE ${day(0)} ${day(0)} ✓ ${day(0)}`]);

    await plan('Hathi', { name: 'Tonte', fromDay: '2099-03-01', toDay: '2099-03-31', branches: ['staff'] });
    assert.deepEqual((await turns()).slice(2), ['STAFF 2099-03-01 2099-03-31']);
  });

  test('the days taken off the calendar are no one’s: the sections take the Mondays left one after the other, and a turn of several has only those left', async () => {
    const { plan, page, turns } = await start();
    await plan('Hathi', { ...MONDAYS, turnWeeks: 1, skippedDays: ['2099-01-12'], branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual(await turns(), ['MEUTE 2099-01-05 2099-01-05', 'TROUPE 2099-01-19 2099-01-19', 'MEUTE 2099-01-26 2099-01-26']);
    await plan('Hathi', { ...MONDAYS, fromDay: '2099-03-01', toDay: '2099-03-31', skippedDays: ['2099-03-30', '2099-03-16', '2099-03-02'], branches: ['staff'] });
    assert.equal((await turns()).at(-1), 'STAFF 2099-03-09 2099-03-23');
    assert.deepEqual((await page('Kaa')).tasks.map((t) => t.skippedDays), [['2099-01-12'], ['2099-03-02', '2099-03-16', '2099-03-30']]);
  });

  test('a turn is not ticked done on a day taken off the calendar', async () => {
    const { plan, page, done } = await start();
    await plan('Hathi', { fromDay: day(-3), toDay: day(1), skippedDays: [day(-1)], branches: ['louveteaux'] });
    const [turn] = (await page('Baloo')).turns;
    assert.equal((await done('Baloo', turn.id, day(-1))).data.field, 'doneOn');
    assert.equal((await done('Baloo', turn.id, day(-2))).status, 200);
  });

  test('a task has a name, a period not over that holds one of its days, both hours or none, and sections', async () => {
    const { plan } = await start();
    const refused = async (task) => {
      const { data } = await plan('Hathi', { ...MONDAYS, branches: ['louveteaux'], ...task });
      return data.field ?? data.error;
    };
    assert.equal(await refused({ name: ' ' }), 'name');
    assert.equal(await refused({ weekday: 8 }), 'weekday');
    assert.equal(await refused({ fromDay: '2099-02-30' }), 'fromDay');
    assert.equal(await refused({ toDay: '2098-12-31' }), 'toDay');
    assert.equal(await refused({ fromDay: '2020-01-01', toDay: '2020-01-31' }), 'toDay');
    assert.equal(await refused({ toDay: '2101-01-02' }), 'toDay');
    assert.equal(await refused({ fromDay: '2099-01-06', toDay: '2099-01-11' }), 'task_without_day');
    assert.equal(await refused({ toDay: '2099-01-12', skippedDays: ['2099-01-05', '2099-01-12'] }), 'task_without_day');
    assert.equal(await refused({ skippedDays: ['2099-01-06'] }), 'skippedDays');
    assert.equal(await refused({ skippedDays: ['2099-02-02'] }), 'skippedDays');
    assert.equal(await refused({ skippedDays: '2099-01-05' }), 'skippedDays');
    assert.equal(await refused({ startsAt: '18:00' }), 'endsAt');
    assert.equal(await refused({ startsAt: '18:00', endsAt: '18:00' }), 'endsAt');
    assert.equal(await refused({ startsAt: '24:00', endsAt: '25:00' }), 'startsAt');
    assert.equal(await refused({ turnWeeks: 0 }), 'turnWeeks');
    assert.equal(await refused({ turnStarts: ['2099-01-04'], turnWeeks: 1 }), 'turnStarts');
    assert.equal(await refused({ turnStarts: ['2099-02-01'] }), 'turnStarts');
    assert.equal(await refused({ turnStarts: ['2098-12-31'] }), 'turnStarts');
    assert.equal(await refused({ turnStarts: ['dimanche'] }), 'turnStarts');
    assert.equal(await refused({ turnStarts: '2099-01-04' }), 'turnStarts');
    assert.equal(await refused({ branches: [] }), 'sectionIds');
    assert.equal(await refused({ branches: ['louveteaux', 'louveteaux'] }), 'sectionIds');
  });

  test('a section ticks its turn done on one of its days, not one to come nor one of another weekday, and takes the tick back; the unit staff ticks any', async () => {
    const { plan, page, turns, done } = await start();
    await plan('Hathi', { weekday: weekdayOf(day(-2)), fromDay: day(-9), toDay: day(5), branches: ['louveteaux'] });
    const [turn] = (await page('Baloo')).turns;
    assert.deepEqual([turn.fromDay, turn.toDay, turn.doneOn], [day(-9), day(5), null]);
    assert.equal((await done('Kaa', turn.id, day(-2))).status, 403);
    for (const wrong of [day(-1), day(5), day(-16), 'hier']) assert.equal((await done('Baloo', turn.id, wrong)).data.field, 'doneOn', wrong);

    assert.equal((await done('Raksha', turn.id, day(-2))).status, 200);
    assert.deepEqual(await turns(), [`MEUTE ${day(-9)} ${day(5)} ✓ ${day(-2)}`]);
    assert.equal((await page('Kaa')).turns[0].doneBy, 'Raksha');
    assert.equal((await done('Baloo', turn.id, null)).status, 200);
    assert.deepEqual(await turns(), [`MEUTE ${day(-9)} ${day(5)}`]);
    assert.equal((await done('Hathi', turn.id, day(-9))).status, 200);
  });

  test('a turn not done stays in the planning, late; one done leaves it four weeks after its last day', async () => {
    const { plan, page, turns, done } = await start();
    await plan('Hathi', { fromDay: day(-70), toDay: day(0), turnWeeks: 5, branches: ['louveteaux'] });
    assert.deepEqual(await turns(), [`MEUTE ${day(-70)} ${day(-36)}`, `MEUTE ${day(-35)} ${day(-1)}`, `MEUTE ${day(0)} ${day(0)}`]);
    for (const t of (await page('Baloo')).turns) await done('Baloo', t.id, t.toDay);
    assert.deepEqual(await turns(), [`MEUTE ${day(-35)} ${day(-1)} ✓ ${day(-1)}`, `MEUTE ${day(0)} ${day(0)} ✓ ${day(0)}`]);
  });

  test('the turns of any period are read with their tasks by whoever reads the planning, one done long ago too', async () => {
    const { call, tokens, plan, page, done } = await start();
    await plan('Hathi', { fromDay: day(-70), toDay: day(0), turnWeeks: 5, branches: ['louveteaux'] });
    await plan('Hathi', { ...MONDAYS, branches: ['eclaireurs'] });
    const [old] = (await page('Baloo')).turns;
    await done('Baloo', old.id, day(-40));
    assert.equal((await page('Baloo')).turns.some((t) => t.id === old.id), false);

    const read = (firstName, fromDay, toDay) => call(`/api/tasks/turns?fromDay=${fromDay}&toDay=${toDay}`, { token: tokens[firstName] });
    const { data } = await read('Kaa', day(-50), day(-36));
    assert.deepEqual([data.turns.map((t) => [t.id, t.doneOn]), data.tasks.length], [[[old.id, day(-40)]], 1]);
    assert.equal((await read('Kaa', day(-36), day(-35))).data.turns.length, 2);
    assert.deepEqual((await read('Hathi', '2099-01-26', '2099-02-28')).data.turns.map((t) => t.branch), ['eclaireurs']);
    assert.deepEqual((await read('Hathi', '2099-01-27', '2099-02-28')).data, { tasks: [], turns: [] });
    assert.equal((await read('Mowgli', day(-50), day(-36))).status, 403);
    assert.equal((await read('Kaa', '2099-02-01', '2099-01-01')).data.field, 'toDay');
  });

  test('the unit staff renames a task and gives it hours, gives a turn to another section, removes a turn, then the task', async () => {
    const { call, tokens, sections, plan, page, turns } = await start();
    const { id } = (await plan('Hathi', { ...MONDAYS, turnWeeks: 2, branches: ['louveteaux', 'eclaireurs'] })).data;
    const as = (firstName, method, path, body) => call(path, { method, token: tokens[firstName], body });
    const [first, second] = (await page('Hathi')).turns;

    assert.equal((await as('Baloo', 'PATCH', `/api/tasks/${id}`, { name: 'Poubelles', description: null, fixedTaskId: null, startsAt: null, endsAt: null })).status, 403);
    assert.equal((await as('Hathi', 'PATCH', `/api/tasks/${id}`, { name: 'Poubelles', description: null, fixedTaskId: null, startsAt: '18:00', endsAt: '20:00' })).status, 200);
    assert.deepEqual((await page('Kaa')).tasks, [{ id, name: 'Poubelles', description: null, fixed: null, weekday: 1, skippedDays: [], startsAt: '18:00', endsAt: '20:00' }]);

    assert.equal((await as('Kaa', 'PATCH', `/api/tasks/turns/${first.id}`, { sectionId: sections.eclaireurs })).status, 403);
    assert.equal((await as('Hathi', 'PATCH', `/api/tasks/turns/${first.id}`, { sectionId: 999 })).data.field, 'sectionId');
    assert.equal((await as('Hathi', 'PATCH', `/api/tasks/turns/${first.id}`, { sectionId: sections.staff })).status, 200);
    assert.match((await turns())[0], /^STAFF/);

    assert.equal((await as('Kaa', 'DELETE', `/api/tasks/turns/${second.id}`)).status, 403);
    assert.equal((await as('Hathi', 'DELETE', `/api/tasks/turns/${second.id}`)).status, 200);
    assert.equal((await as('Hathi', 'DELETE', `/api/tasks/turns/${second.id}`)).status, 404);
    assert.equal((await turns()).length, 1);

    assert.equal((await as('Baloo', 'DELETE', `/api/tasks/${id}`)).status, 403);
    assert.equal((await as('Hathi', 'DELETE', `/api/tasks/${id}`)).status, 200);
    const { tasks, turns: left } = await page('Hathi');
    assert.deepEqual({ tasks, left }, { tasks: [], left: [] });
  });

  test('the unit staff changes the days of one turn, on another weekday too, and the other turns stay; a turn done keeps its own', async () => {
    const { call, tokens, plan, page, turns, done } = await start();
    await plan('Hathi', { ...MONDAYS, turnWeeks: 2, skippedDays: ['2099-01-12'], branches: ['louveteaux', 'eclaireurs'] });
    const [first, second] = (await page('Hathi')).turns;
    const change = (firstName, id, body) => call(`/api/tasks/turns/${id}/days`, { method: 'POST', token: tokens[firstName], body: { weekday: null, skippedDays: [], ...body } });
    const daysOf = async (id) => {
      const { weekday, fromDay, toDay, skippedDays } = (await page('Kaa')).turns.find((t) => t.id === id);
      return [weekday, fromDay, toDay, skippedDays];
    };
    assert.equal((await change('Baloo', first.id, { fromDay: '2099-01-06', toDay: '2099-01-06' })).status, 403);

    assert.equal((await change('Hathi', first.id, { weekday: 2, fromDay: '2099-01-06', toDay: '2099-01-06' })).status, 200);
    assert.deepEqual(await daysOf(first.id), [2, '2099-01-06', '2099-01-06', []]);
    assert.deepEqual(await daysOf(second.id), [1, '2099-01-19', '2099-01-26', []]);

    // From the first to the last of its days, those taken off at either end left out.
    const thursdays = { weekday: 4, fromDay: '2099-01-01', toDay: '2099-01-31', skippedDays: ['2099-01-01', '2099-01-15'] };
    assert.equal((await change('Hathi', first.id, thursdays)).status, 200);
    assert.deepEqual(await daysOf(first.id), [4, '2099-01-08', '2099-01-29', ['2099-01-15']]);

    const refused = async (body) => {
      const { data } = await change('Hathi', first.id, { ...thursdays, ...body });
      return data.field ?? data.error;
    };
    assert.equal(await refused({ toDay: '2098-12-31' }), 'toDay');
    assert.equal(await refused({ fromDay: day(-9), toDay: day(-1), skippedDays: [] }), 'toDay');
    assert.equal(await refused({ skippedDays: ['2099-01-02'] }), 'skippedDays');
    assert.equal(await refused({ toDay: '2099-01-03', skippedDays: ['2099-01-01'] }), 'task_without_day');
    assert.equal((await change('Hathi', 999, thursdays)).status, 404);

    // One late is given more time, then is done on a day it did not have.
    await plan('Hathi', { name: 'Nettoyage', fromDay: day(-9), toDay: day(0), turnWeeks: 1, branches: ['louveteaux'] });
    const [late] = (await page('Hathi')).turns;
    assert.equal((await done('Baloo', late.id, day(0))).data.field, 'doneOn');
    await change('Hathi', late.id, { fromDay: day(-9), toDay: day(3) });
    assert.equal((await done('Baloo', late.id, day(0))).status, 200);
    assert.equal((await change('Hathi', late.id, { fromDay: day(1), toDay: day(1) })).data.error, 'turn_done');
    assert.equal((await turns())[0], `MEUTE ${day(-9)} ${day(3)} ✓ ${day(0)}`);
  });

  test('a section with turns to come is kept', async () => {
    const { call, admin, sections, plan, page, done } = await start();
    await plan('Hathi', { fromDay: day(-1), toDay: day(1), branches: ['louveteaux'] });
    const remove = () => call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.equal((await remove()).data.error, 'section_has_tasks');
    await done('Hathi', (await page('Hathi')).turns[0].id, day(-1));
    assert.notEqual((await remove()).data.error, 'section_has_tasks');
  });
});

const BINS = { name: 'Poubelles', icon: 'trash', color: 2, description: null };

// As the app's editor writes it: a title, a text partly in bold, a list, a link.
const HOW = [
  { insert: 'Où' },
  { insert: '\n', attributes: { heading: 2 } },
  { insert: 'Le bac ' },
  { insert: 'bleu', attributes: { b: true, i: true, u: true } },
  { insert: ', à la rue\nLes sacs' },
  { insert: '\n', attributes: { block: 'ol' } },
  { insert: 'Le tri' },
  { insert: '\n', attributes: { block: 'ul', indent: 1 } },
  { insert: 'https://example.be/tri', attributes: { a: 'https://example.be/tri' } },
  { insert: '\n' },
];

describe('The description of a task', () => {
  test('a task planned under a name of its own has the description the unit staff writes, which every animateur reads as it was laid out, on the calendar and by the link of an offer too; it changes, then goes', async () => {
    const { call, tokens, plan, page, offer, opened } = await start();
    const { id } = (await plan('Hathi', { ...MONDAYS, description: HOW, branches: ['louveteaux'] })).data;
    const seen = await page('Kaa');
    assert.deepEqual(seen.tasks.map((t) => t.description), [HOW]);
    assert.deepEqual((await call('/api/tasks/turns?fromDay=2099-01-01&toDay=2099-01-31', { token: tokens.Kaa })).data.tasks[0].description, HOW);
    assert.deepEqual((await opened('Kaa', await offer('Baloo', seen.turns[0].id))).data.tasks[0].description, HOW);

    const change = (description) => call(`/api/tasks/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'Poubelles', description, fixedTaskId: null, startsAt: null, endsAt: null } });
    const shorter = [{ insert: 'Le bac bleu\n' }];
    assert.equal((await change(shorter)).status, 200);
    assert.deepEqual((await page('Kaa')).tasks[0].description, shorter);
    await change(null);
    assert.equal((await page('Kaa')).tasks[0].description, null);
  });

  test('a fixed task gives its own to the tasks planned from it, which follow it when it changes and keep it once it is deleted', async () => {
    const { call, tokens, plan, page, fix, unfix } = await start();
    const fixed = (await fix({ ...BINS, description: HOW })).data;
    assert.deepEqual(fixed.description, HOW);
    const { id } = (await plan('Hathi', { ...MONDAYS, name: null, fixedTaskId: fixed.id, branches: ['louveteaux'] })).data;
    const read = async () => (await page('Baloo')).tasks[0].description;
    assert.deepEqual([(await page('Hathi')).fixedTasks[0].description, await read()], [HOW, HOW]);

    const shorter = [{ insert: 'Le bac bleu\n' }];
    await fix({ ...BINS, description: shorter }, fixed.id);
    assert.deepEqual(await read(), shorter);
    await call(`/api/tasks/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: null, description: null, fixedTaskId: fixed.id, startsAt: '18:00', endsAt: '20:00' } });
    assert.deepEqual(await read(), shorter);
    await unfix(fixed.id);
    assert.deepEqual(await read(), shorter);
  });

  test('one the app could not show, a link that is not to a web page, and one too long are refused', async () => {
    const { plan, fix } = await start();
    const line = (attributes) => [{ insert: 'Sacs' }, { insert: '\n', attributes }];
    const refused = [
      'Le bac bleu',
      [],
      [{ insert: 'sans fin de ligne' }],
      [{ insert: '' }, { insert: '\n' }],
      [{ insert: { _type: 'image' } }, { insert: '\n' }],
      [{ retain: 1 }, { insert: '\n' }],
      [null, { insert: '\n' }],
      line(null),
      line({ constructor: true }),
      line({ b: 'oui' }),
      line({ heading: 9 }),
      line({ block: 'table' }),
      line({ a: 'javascript:alert(1)' }),
      [{ insert: `${'a'.repeat(20_000)}\n` }],
    ];
    for (const description of refused) {
      assert.equal((await plan('Hathi', { ...MONDAYS, description, branches: ['louveteaux'] })).data.field, 'description', JSON.stringify(description).slice(0, 80));
    }
    assert.equal((await fix({ ...BINS, description: line({ heading: 9 }) })).data.field, 'description');
  });
});

describe('The fixed tasks', () => {
  test('the unit staff and the administrators, who plan the tasks, define them, each with an icon, a colour and a name of its own; an animateur neither reads nor changes them', async () => {
    const { call, admin, page, fix, unfix } = await start();
    const made = await fix(BINS);
    assert.deepEqual([made.status, made.data], [201, { id: made.data.id, ...BINS }]);
    await fix({ name: 'Balayer', icon: 'broom', color: 5, description: null });
    assert.equal((await fix({ ...BINS, name: 'poubelles' })).data.error, 'fixed_task_name_taken');
    assert.equal((await fix({ ...BINS, name: 'BALAYER' }, made.data.id)).data.error, 'fixed_task_name_taken');
    assert.equal((await fix({ ...BINS, name: ' ' })).data.field, 'name');
    assert.equal((await fix({ ...BINS, name: 'Autre', icon: 'rocket' })).data.field, 'icon');
    assert.equal((await fix({ ...BINS, name: 'Autre', color: 9 })).data.field, 'color');
    assert.equal((await fix(BINS, 999)).data.error, 'fixed_task_name_taken');
    assert.equal((await fix({ ...BINS, name: 'Autre' }, 999)).status, 404);

    assert.deepEqual((await page('Hathi')).fixedTasks.map((f) => f.name), ['Balayer', 'Poubelles']);
    assert.equal((await call('/api/fixed-tasks', { method: 'POST', token: admin, body: { ...BINS, name: 'Vaisselle' } })).status, 201);
    assert.deepEqual((await call('/api/tasks', { token: admin })).data.fixedTasks.map((f) => f.name), ['Balayer', 'Poubelles', 'Vaisselle']);

    assert.deepEqual((await page('Baloo')).fixedTasks, []);
    assert.deepEqual([(await fix({ ...BINS, name: 'Autre' }, undefined, 'Baloo')).status, (await fix(BINS, made.data.id, 'Baloo')).status, (await unfix(made.data.id, 'Baloo')).status], [403, 403, 403]);
    assert.deepEqual((await page('Hathi')).fixedTasks.map((f) => f.name), ['Balayer', 'Poubelles', 'Vaisselle']);
  });

  test('a task planned from a fixed one has its name, its icon and its colour, and follows it when it changes; once it is deleted, the task keeps its name alone', async () => {
    const { plan, page, turns, fix, unfix } = await start();
    const { id } = (await fix(BINS)).data;
    assert.equal((await plan('Hathi', { ...MONDAYS, name: null, fixedTaskId: 999, branches: ['louveteaux'] })).data.field, 'fixedTaskId');
    await plan('Hathi', { ...MONDAYS, name: null, fixedTaskId: id, branches: ['louveteaux'] });
    const read = async () => (await page('Baloo')).tasks.map((t) => [t.name, t.fixed]);
    assert.deepEqual(await read(), [['Poubelles', { id, ...BINS }]]);

    const renamed = { name: 'Sortir les poubelles', icon: 'recycle', color: 8, description: null };
    assert.deepEqual((await fix(renamed, id)).data, { id, ...renamed });
    assert.deepEqual(await read(), [['Sortir les poubelles', { id, ...renamed }]]);

    assert.equal((await unfix(id)).status, 200);
    assert.equal((await unfix(id)).status, 404);
    assert.deepEqual(await read(), [['Sortir les poubelles', null]]);
    assert.equal((await turns()).length, 1);
  });

  test('a task already planned under a name of its own becomes a fixed one, and the reverse', async () => {
    const { call, tokens, plan, page, fix } = await start();
    const fixed = (await fix(BINS)).data;
    const { id } = (await plan('Hathi', { ...MONDAYS, branches: ['louveteaux'] })).data;
    const change = (body) => call(`/api/tasks/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { description: null, startsAt: null, endsAt: null, ...body } });
    const read = async () => (await page('Baloo')).tasks.map((t) => [t.name, t.fixed?.id ?? null]);
    await change({ name: null, fixedTaskId: fixed.id });
    assert.deepEqual(await read(), [['Poubelles', fixed.id]]);
    await change({ name: 'Grand rangement', fixedTaskId: null });
    assert.deepEqual(await read(), [['Grand rangement', null]]);
  });
});

describe('A turn passed on by its link', () => {
  // Two Mondays to the meute, then two to the troupe.
  async function planned() {
    const unit = await start();
    await unit.plan('Hathi', { ...MONDAYS, turnWeeks: 1, branches: ['louveteaux', 'eclaireurs'] });
    const [meute1, troupe1, meute2, troupe2] = (await unit.page('Hathi')).turns.map((t) => t.id);
    return { ...unit, meute1, troupe1, meute2, troupe2 };
  }

  test('a section offers a turn of its own, by the same link until it is taken; whoever opens it reads the turn, and the turns they may give in return', async () => {
    const { offer, opened, page, call, tokens, meute1, troupe1, troupe2 } = await planned();
    const token = await offer('Baloo', meute1);
    assert.match(token, /^[\w-]{43}$/);
    assert.equal(await offer('Raksha', meute1), token);
    assert.equal((await call(`/api/tasks/turns/${meute1}/offer`, { method: 'POST', token: tokens.Kaa })).status, 403);
    assert.equal((await call(`/api/tasks/turns/${meute1}/offer`, { method: 'POST', token: tokens.Hathi })).status, 403);
    assert.deepEqual((await page('Baloo')).turns.map((t) => t.offer), [token, null, null, null]);
    assert.deepEqual((await page('Kaa')).turns.map((t) => t.offer), [null, null, null, null]);

    const { data } = await opened('Kaa', token);
    assert.deepEqual([data.turn.id, data.turn.section, data.own], [meute1, 'MEUTE FLEUR ROUGE', false]);
    assert.deepEqual(data.sections.map((s) => s.name), ['LA TROUPE RANGERS']);
    assert.deepEqual(data.turns.map((t) => t.id), [troupe1, troupe2]);
    assert.deepEqual(data.tasks.map((t) => t.name), ['Sortie des poubelles']);
    const theirs = (await opened('Raksha', token)).data;
    assert.deepEqual([theirs.own, theirs.sections, theirs.turns], [true, [], []]);
    assert.deepEqual((await opened('Mowgli', token)).data.sections, []);
    assert.deepEqual((await opened('Kaa', 'A'.repeat(43))).data, { error: 'offer_gone' });
  });

  test('another section takes the turn over, giving none in return: the turn is theirs at once, and the link is over', async () => {
    const { offer, accept, opened, turns, meute1 } = await planned();
    const token = await offer('Baloo', meute1);
    assert.equal((await accept('Mowgli', token, 'louveteaux')).status, 403);
    assert.equal((await accept('Kaa', token, 'louveteaux')).status, 403);
    assert.equal((await accept('Raksha', token, 'louveteaux')).data.field, 'sectionId');
    assert.equal((await accept('Kaa', token, 'eclaireurs')).status, 200);
    assert.deepEqual((await turns()).map((t) => t.split(' ')[0]), ['TROUPE', 'TROUPE', 'MEUTE', 'TROUPE']);
    assert.equal((await opened('Kaa', token)).data.error, 'offer_gone');
    assert.equal((await accept('Hathi', token, 'staff')).data.error, 'offer_gone');
  });

  test('another section gives one of its own turns to come in return: the two turns change hands, and a link to the one given is over too', async () => {
    const { offer, accept, opened, turns, meute1, meute2, troupe2 } = await planned();
    const token = await offer('Baloo', meute1);
    const theirs = await offer('Kaa', troupe2);
    assert.equal((await accept('Kaa', token, 'eclaireurs', meute2)).data.field, 'turnId');
    assert.equal((await accept('Kaa', token, 'eclaireurs', 'x')).data.field, 'turnId');
    assert.equal((await accept('Kaa', token, 'eclaireurs', troupe2)).status, 200);
    assert.deepEqual((await turns()).map((t) => t.split(' ')[0]), ['TROUPE', 'TROUPE', 'MEUTE', 'MEUTE']);
    assert.equal((await opened('Baloo', theirs)).data.error, 'offer_gone');
  });

  test('an offer withdrawn, or of a turn done, removed or given to another section by the unit staff, is over', async () => {
    const { call, tokens, sections, plan, page, offer, opened, done, meute1, meute2, troupe1 } = await planned();
    const gone = async (token) => (await opened('Kaa', token)).data.error === 'offer_gone';

    const withdrawn = await offer('Baloo', meute1);
    assert.equal((await call(`/api/tasks/turns/${meute1}/offer`, { method: 'DELETE', token: tokens.Kaa })).status, 403);
    assert.equal((await call(`/api/tasks/turns/${meute1}/offer`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    assert.ok(await gone(withdrawn));
    assert.notEqual(await offer('Baloo', meute1), withdrawn);

    const removed = await offer('Baloo', meute2);
    await call(`/api/tasks/turns/${meute2}`, { method: 'DELETE', token: tokens.Hathi });
    assert.ok(await gone(removed));

    const moved = await offer('Kaa', troupe1);
    await call(`/api/tasks/turns/${troupe1}`, { method: 'PATCH', token: tokens.Hathi, body: { sectionId: sections.staff } });
    assert.equal((await opened('Baloo', moved)).data.error, 'offer_gone');

    await plan('Hathi', { name: 'Nettoyage', fromDay: day(-1), toDay: day(1), branches: ['louveteaux'] });
    const today = (await page('Baloo')).turns.find((t) => t.fromDay === day(-1)).id;
    const ticked = await offer('Baloo', today);
    await done('Baloo', today, day(0));
    assert.ok(await gone(ticked));
    assert.equal((await call(`/api/tasks/turns/${today}/offer`, { method: 'POST', token: tokens.Baloo })).status, 404);
  });
});

describe('The tasks in the Google Calendar of the rooms', () => {
  const linkedGoogle = () => fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: CALENDAR } });
  const events = (google) => [...[...google.calendars.values()].at(-1).events.values()];
  const when = (e) => [e.start.date ?? e.start.dateTime, e.end.date ?? e.end.dateTime, ...(e.recurrence ?? [])].join(' ');

  test('a turn of one day is an event of that whole day, or at the hours of its task, with its section', async () => {
    const google = linkedGoogle();
    const { plan, page, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await plan('Hathi', { ...MONDAYS, toDay: '2099-01-12', turnWeeks: 1, branches: ['louveteaux', 'eclaireurs'] });
    await plan('Hathi', { name: 'Nettoyage', weekday: 6, startsAt: '10:00', endsAt: '12:30', fromDay: '2099-01-10', toDay: '2099-01-10', branches: ['staff'] });
    const staff = (await page('Hathi')).sections[0].name;
    await sent();
    assert.deepEqual(
      events(google).map((e) => `${e.summary} ${when(e)}`),
      [
        'Sortie des poubelles · MEUTE FLEUR ROUGE 2099-01-05 2099-01-06',
        'Sortie des poubelles · LA TROUPE RANGERS 2099-01-12 2099-01-13',
        `Nettoyage · ${staff} 2099-01-10T10:00:00 2099-01-10T12:30:00`,
      ],
    );
    assert.equal(events(google)[2].start.timeZone, 'Europe/Brussels');
    assert.deepEqual((await page('Baloo')).turns.map((t) => t.inCalendar), [true, true, true]);
  });

  test('a turn to do once is on each day it may be done, then only on the day it was, ticked', async () => {
    const google = linkedGoogle();
    const { plan, page, done, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await plan('Hathi', { weekday: weekdayOf(day(-2)), fromDay: day(-9), toDay: day(5), branches: ['louveteaux'] });
    await plan('Hathi', { name: 'Nettoyage', fromDay: day(-1), toDay: day(1), branches: ['eclaireurs'] });
    await plan('Hathi', { name: 'Vaisselle', startsAt: '18:00', endsAt: '19:00', fromDay: day(-1), toDay: day(1), branches: ['staff'] });
    await sent();
    assert.deepEqual(events(google).map(when), [
      `${day(-9)} ${day(-8)} RRULE:FREQ=WEEKLY;COUNT=3`,
      `${day(-1)} ${day(2)}`,
      `${day(-1)}T18:00:00 ${day(-1)}T19:00:00 RRULE:FREQ=DAILY;COUNT=3`,
    ]);
    const fr = (d) => d.split('-').reverse().join('/');
    assert.match(events(google)[0].description, new RegExp(`^À faire une seule fois, un \\S+ entre le ${fr(day(-9))} et le ${fr(day(5))}\\.$`));
    assert.equal(events(google)[1].description, `À faire une seule fois, un jour entre le ${fr(day(-1))} et le ${fr(day(1))}.`);

    const [mondays, cleaning, dishes] = (await page('Hathi')).turns.sort((a, b) => a.id - b.id);
    await done('Hathi', mondays.id, day(-2));
    await done('Hathi', cleaning.id, day(0));
    await done('Hathi', dishes.id, day(-1));
    await sent();
    assert.deepEqual(
      events(google).map((e) => `${e.summary.split(' · ')[0]} ${when(e)} ${e.description ?? ''}`),
      [`✓ Sortie des poubelles ${day(-2)} ${day(-1)} `, `✓ Nettoyage ${day(0)} ${day(1)} `, `✓ Vaisselle ${day(-1)}T18:00:00 ${day(-1)}T19:00:00 `],
    );
    await done('Hathi', cleaning.id, null);
    await sent();
    assert.equal(when(events(google)[1]), `${day(-1)} ${day(2)}`);
  });

  test('a day taken off is not in the calendar, for a task of one weekday or of any day, with hours or without', async () => {
    const google = linkedGoogle();
    const { plan, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await plan('Hathi', { ...MONDAYS, skippedDays: ['2099-01-12', '2099-01-19'], branches: ['louveteaux'] });
    await plan('Hathi', { fromDay: '2099-01-01', toDay: '2099-01-04', skippedDays: ['2099-01-02'], branches: ['louveteaux'] });
    await plan('Hathi', { ...MONDAYS, startsAt: '18:00', endsAt: '19:00', skippedDays: ['2099-01-12'], branches: ['staff'] });
    await sent();
    assert.deepEqual(events(google).map(when), [
      '2099-01-05 2099-01-06 RRULE:FREQ=WEEKLY;COUNT=4 EXDATE;VALUE=DATE:20990112,20990119',
      '2099-01-01 2099-01-02 RRULE:FREQ=DAILY;COUNT=4 EXDATE;VALUE=DATE:20990102',
      '2099-01-05T18:00:00 2099-01-05T19:00:00 RRULE:FREQ=WEEKLY;COUNT=4 EXDATE;TZID=Europe/Brussels:20990112T180000',
    ]);
  });

  test('a turn whose days change is there on its new ones, on their weekday', async () => {
    const google = linkedGoogle();
    const { call, tokens, plan, page, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await plan('Hathi', { ...MONDAYS, turnWeeks: 2, branches: ['louveteaux', 'eclaireurs'] });
    await sent();
    const [first] = (await page('Hathi')).turns;
    const change = async (body) => {
      await call(`/api/tasks/turns/${first.id}/days`, { method: 'POST', token: tokens.Hathi, body });
      await sent();
      return events(google).map(when);
    };
    const other = '2099-01-19 2099-01-20 RRULE:FREQ=WEEKLY;COUNT=2';
    assert.deepEqual(await change({ weekday: 2, fromDay: '2099-01-06', toDay: '2099-01-06', skippedDays: [] }), ['2099-01-06 2099-01-07', other]);
    assert.deepEqual(await change({ weekday: 4, fromDay: '2099-01-08', toDay: '2099-01-22', skippedDays: ['2099-01-15'] }), [
      '2099-01-08 2099-01-09 RRULE:FREQ=WEEKLY;COUNT=3 EXDATE;VALUE=DATE:20990115',
      other,
    ]);
    assert.equal(events(google)[0].description, 'À faire une seule fois, un jeudi entre le 08/01/2099 et le 22/01/2099.');
  });

  test('a fixed task has its colour there; one renamed, of another colour or deleted is so for the turns to come', async () => {
    const google = linkedGoogle();
    const { plan, link, sent, fix, unfix } = await start(googleConfig(google));
    await link('code-1');
    const { id } = (await fix(BINS)).data;
    await plan('Hathi', { ...MONDAYS, name: null, fixedTaskId: id, branches: ['louveteaux'] });
    await plan('Hathi', { ...MONDAYS, name: 'Tonte', branches: ['louveteaux'] });
    const shown = async () => {
      await sent();
      return events(google).map((e) => [e.summary.split(' · ')[0], e.colorId]);
    };
    assert.deepEqual(await shown(), [['Poubelles', '2'], ['Tonte', undefined]]);
    await fix({ ...BINS, name: 'Bacs', color: 5 }, id);
    assert.deepEqual(await shown(), [['Bacs', '5'], ['Tonte', undefined]]);
    await unfix(id);
    assert.deepEqual(await shown(), [['Bacs', undefined], ['Tonte', undefined]]);
  });

  test('a turn that changes hands, a task renamed and a turn removed are so in the calendar; a new calendar receives the turns not over', async () => {
    const google = linkedGoogle();
    const { call, tokens, plan, page, offer, accept, link, sent } = await start(googleConfig(google));
    await link('code-1');
    const { id } = (await plan('Hathi', { ...MONDAYS, turnWeeks: 1, branches: ['louveteaux', 'eclaireurs'] })).data;
    await plan('Hathi', { name: 'Nettoyage', fromDay: day(-40), toDay: day(0), turnWeeks: 5, branches: ['louveteaux'] });
    await sent();
    const [, , first, second, third] = (await page('Hathi')).turns;
    assert.equal(first.fromDay, '2099-01-05');
    assert.equal(events(google).length, 6);

    await accept('Kaa', await offer('Baloo', first.id), 'eclaireurs', second.id);
    await call(`/api/tasks/${id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'Poubelles', description: null, fixedTaskId: null, startsAt: null, endsAt: null } });
    await call(`/api/tasks/turns/${third.id}`, { method: 'DELETE', token: tokens.Hathi });
    await sent();
    const shown = () => events(google).map((e) => `${short(e.summary)} ${e.start.date}`);
    const poubelles = ['Poubelles · TROUPE 2099-01-05', 'Poubelles · MEUTE 2099-01-12', 'Poubelles · TROUPE 2099-01-26'];
    assert.deepEqual(shown(), [...poubelles, `Nettoyage · MEUTE ${day(-40)}`, `Nettoyage · MEUTE ${day(-5)}`]);

    google.calendars.clear();
    await link('code-1');
    await sent();
    assert.deepEqual(shown(), [...poubelles, `Nettoyage · MEUTE ${day(-5)}`]);
  });

  test('a calendar unlinked and taken again loses the turn removed meanwhile', async () => {
    const google = linkedGoogle();
    const { call, admin, tokens, plan, page, link, sent } = await start(googleConfig(google));
    const choose = (calendarId) => call('/api/admin/calendar', { method: 'PATCH', token: admin, body: { calendarId } });
    const relink = async () => {
      await call('/api/admin/calendar', { method: 'DELETE', token: admin });
      await link('code-1');
    };
    await link('code-1');
    await plan('Hathi', { ...MONDAYS, turnWeeks: 1, branches: ['louveteaux'] });
    await sent();
    const [first] = google.calendars.keys();
    await relink();
    await choose(null);
    await call(`/api/tasks/turns/${(await page('Hathi')).turns[0].id}`, { method: 'DELETE', token: tokens.Hathi });
    await sent();
    await relink();
    await choose(first);
    await sent();
    assert.deepEqual([...google.calendars.get(first).events.values()].map((e) => e.start.date), ['2099-01-12', '2099-01-19', '2099-01-26']);
  });
});

describe('The notifications of the tasks', () => {
  // Each with a browser that asked for the notifications.
  async function notified(...firstNames) {
    const push = fakePush();
    const unit = await start({ pushService: push.fetch });
    const browsers = {};
    for (const firstName of firstNames) {
      browsers[firstName] = push.browser(firstName);
      await unit.call('/api/push/devices', { method: 'POST', token: unit.tokens[firstName], body: browsers[firstName].subscription });
    }
    /** The turns to do each was told of at [now], in Belgium: « Baloo: title | body ». */
    const told = async (now) => {
      // Their half hour to be corrected in is over.
      unit.db.prepare('UPDATE turn_changes SET changed_at = 0').run();
      await unit.app.remind(now);
      const toDo = (n) => /^(Demain|Aujourd’hui) : /.test(n.title);
      return firstNames.flatMap((firstName) => browsers[firstName].received().filter(toDo).map((n) => `${firstName}: ${n.title} | ${n.body}`));
    };
    return { ...unit, push, browsers, told };
  }

  test('the animateurs of a section are told the day before its turn, from 18:00, and on the day itself, from 08:00, once each, and a cub never', async () => {
    const { plan, told, browsers, app } = await notified('Baloo', 'Raksha', 'Kaa', 'Mowgli');
    await plan('Hathi', { ...MONDAYS, turnWeeks: 1, branches: ['louveteaux', 'eclaireurs'] });
    assert.deepEqual(await told('2099-01-04T17:59'), []);
    const eve = 'Demain : Sortie des poubelles | C’est le tour de la section MEUTE FLEUR ROUGE.';
    assert.deepEqual(await told('2099-01-04T18:00'), [`Baloo: ${eve}`, `Raksha: ${eve}`]);
    assert.deepEqual(await told('2099-01-04T18:05'), []);
    assert.deepEqual(await told('2099-01-05T07:55'), []);
    const day = 'Aujourd’hui : Sortie des poubelles | C’est le tour de la section MEUTE FLEUR ROUGE.';
    assert.deepEqual(await told('2099-01-05T08:00'), [`Baloo: ${day}`, `Raksha: ${day}`]);
    assert.deepEqual(await told('2099-01-05T12:00'), []);
    assert.deepEqual(await told('2099-01-11T23:55'), ['Kaa: Demain : Sortie des poubelles | C’est le tour de la section LA TROUPE RANGERS.']);

    await app.remind('2099-01-12T09:00');
    assert.deepEqual(browsers.Kaa.received(), [{ title: 'Aujourd’hui : Sortie des poubelles', body: 'C’est le tour de la section LA TROUPE RANGERS.', url: '/tasks' }]);
  });

  test('a turn to do once is told on each of its days, with its hours and its last day, until it is ticked done', async () => {
    const { plan, page, done, told } = await notified('Baloo');
    await plan('Hathi', { startsAt: '18:00', endsAt: '20:00', fromDay: day(-1), toDay: day(1), branches: ['louveteaux'] });
    const [turn] = (await page('Baloo')).turns;
    const last = day(1).split('-').reverse().join('/');
    assert.deepEqual(await told(`${day(0)}T08:00`), [
      `Baloo: Aujourd’hui : Sortie des poubelles | C’est le tour de la section MEUTE FLEUR ROUGE, de 18:00 à 20:00. À faire une seule fois, d’ici le ${last} : coche « Fait » pour ne plus recevoir de rappel.`,
    ]);
    await done('Baloo', turn.id, day(0));
    assert.deepEqual(await told(`${day(0)}T18:00`), []);
    await done('Baloo', turn.id, null);
    assert.deepEqual(await told(`${day(0)}T18:10`), ['Baloo: Demain : Sortie des poubelles | C’est le tour de la section MEUTE FLEUR ROUGE, de 18:00 à 20:00. C’est le dernier jour pour la faire.']);
    assert.deepEqual((await told(`${day(1)}T08:00`)).length, 1);
    assert.deepEqual(await told(`${day(2)}T08:00`), []);
  });

  test('a turn of several Mondays is told for each of them, not for the days between; a turn removed is not told', async () => {
    const { call, tokens, plan, page, told } = await notified('Baloo');
    await plan('Hathi', { ...MONDAYS, toDay: '2099-01-19', branches: ['louveteaux'] });
    assert.deepEqual((await told('2099-01-04T18:00')).length, 1);
    assert.deepEqual((await told('2099-01-05T18:00')).length, 1);
    assert.deepEqual(await told('2099-01-08T18:00'), []);
    assert.deepEqual((await told('2099-01-11T18:00')).length, 1);
    await call(`/api/tasks/turns/${(await page('Hathi')).turns[0].id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual(await told('2099-01-12T08:00'), []);
  });

  test('a day taken off the calendar is not told', async () => {
    const { plan, told } = await notified('Baloo');
    await plan('Hathi', { ...MONDAYS, toDay: '2099-01-19', skippedDays: ['2099-01-12'], branches: ['louveteaux'] });
    assert.deepEqual(await told('2099-01-11T18:00'), []);
    assert.deepEqual(await told('2099-01-12T08:00'), []);
    assert.deepEqual((await told('2099-01-18T18:00')).length, 1);
  });

  test('a turn whose day changes is told for the new one, not for the old', async () => {
    const { call, tokens, plan, page, told } = await notified('Baloo');
    await plan('Hathi', { ...MONDAYS, toDay: '2099-01-05', branches: ['louveteaux'] });
    const [turn] = (await page('Hathi')).turns;
    await call(`/api/tasks/turns/${turn.id}/days`, { method: 'POST', token: tokens.Hathi, body: { weekday: 2, fromDay: '2099-01-06', toDay: '2099-01-06', skippedDays: [] } });
    assert.deepEqual(await told('2099-01-05T08:00'), []);
    assert.deepEqual((await told('2099-01-05T18:00')).length, 1);
    assert.deepEqual((await told('2099-01-06T08:00')).length, 1);
  });

  test('a turn taken over the evening before is told to the section that took it, and to it alone the next day', async () => {
    const { plan, page, offer, accept, told } = await notified('Baloo', 'Kaa');
    await plan('Hathi', { ...MONDAYS, toDay: '2099-01-05', branches: ['louveteaux'] });
    assert.deepEqual((await told('2099-01-04T18:00')).map((n) => n.split(':')[0]), ['Baloo']);
    await accept('Kaa', await offer('Baloo', (await page('Baloo')).turns[0].id), 'eclaireurs');
    assert.deepEqual((await told('2099-01-04T20:00')).map((n) => n.split(':')[0]), ['Kaa']);
    assert.deepEqual((await told('2099-01-05T08:00')).map((n) => n.split(':')[0]), ['Kaa']);
  });
});

test('the turns planned before each had its own days keep those of their task', () => {
  const db = new DatabaseSync(':memory:');
  migrate(db, 61);
  db.prepare("INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 0)").run();
  db.prepare("INSERT INTO tasks (id, name, weekday, skipped_days, created_at) VALUES (1, 'Poubelles', 1, '[\"2099-01-12\",\"2099-02-09\"]', 0), (2, 'Nettoyage', NULL, '[]', 0)").run();
  for (const [task, from, to] of [[1, '2099-01-05', '2099-01-19'], [1, '2099-01-26', '2099-02-02'], [2, '2099-01-01', '2099-01-31']]) {
    db.prepare('INSERT INTO task_turns (task_id, section_id, from_day, to_day) VALUES (?, 1, ?, ?)').run(task, from, to);
  }
  migrate(db);
  assert.deepEqual(
    db.prepare('SELECT weekday, skipped_days FROM task_turns ORDER BY id').all().map((t) => [t.weekday, t.skipped_days]),
    [[1, '["2099-01-12"]'], [1, '[]'], [null, '[]']],
  );
});
