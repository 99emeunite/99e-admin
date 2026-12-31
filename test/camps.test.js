import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { belgianNow } from '../server/calendar.js';
import { migrate } from '../server/db.js';
import { scoutYearOf } from '../server/receipts.js';
import { startUnit, UNIT } from './unit.js';
import { csv } from './desk-file.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const lines = (text) => [{ insert: `${text}\n` }];

/**
 * The unit, where Baloo and Raksha lead the meute, Kaa the troupe, Hathi and Bagheera are the unit
 * staff and Mowgli a cub; the bodies are those the app sends.
 */
async function withCamps() {
  const s = await startUnit(servers);
  const { call, tokens, sections } = s;
  const as = (who, method, path, body) => call(path, { method, token: tokens[who], body });
  const camp = (fields = {}, who = 'Baloo') =>
    as(who, 'POST', '/api/camps', { name: 'Grand camp', place: 'Chevetogne', address: '', fromDay: '2027-07-01', toDay: '2027-07-10', sectionIds: [sections.louveteaux], ...fields });
  const change = (id, fields = {}, who = 'Baloo') =>
    as(who, 'PATCH', `/api/camps/${id}`, {
      name: 'Grand camp',
      place: 'Chevetogne',
      address: '',
      fromDay: '2027-07-01',
      toDay: '2027-07-10',
      sectionIds: [sections.louveteaux],
      moveActivities: false,
      ...fields,
    });
  const activityBody = (fields) => ({ day: '2027-07-01', dayTypeId: null, title: 'Grand jeu', startsAt: '14:00', endsAt: '16:30', place: '', description: null, material: '', method: null, ambition: null, values: [], leaderIds: [], ...fields });
  const plan = (id, fields = {}, who = 'Baloo') => as(who, 'POST', `/api/camps/${id}/activities`, activityBody(fields));
  const dayType = async (id, name = 'Journée normale', who = 'Baloo') => (await as(who, 'POST', `/api/camps/${id}/day-types`, { name })).data.id;
  const apply = (id, typeId, days, replace, who = 'Baloo') => as(who, 'POST', `/api/camps/${id}/day-types/${typeId}/apply`, { days, replace });
  const open = async (id, who = 'Baloo') => (await as(who, 'GET', `/api/camps/${id}`)).data;
  /** The names of the camps of [who] in a scout year, that of the big camp unless told. */
  const listed = async (who, year = 2026) => (await as(who, 'GET', `/api/camps?year=${year}`)).data.camps.map((c) => c.name);
  /** « 08:00 Déjeuner » for each activity of a day, or of a day type. */
  const planned = async (id, on, who = 'Baloo') =>
    (await open(id, who)).activities.filter((a) => (typeof on === 'number' ? a.dayTypeId === on : a.day === on)).map((a) => `${a.startsAt} ${a.title}`);
  const member = async (id, firstName, who = 'Baloo') => (await as(who, 'GET', `/api/camps/${id}/members`)).data.members.find((m) => m.name.startsWith(firstName)).id;
  const invite = async (id, firstNames, who = 'Baloo') =>
    as(who, 'PATCH', `/api/camps/${id}/participants`, { personIds: await Promise.all(firstNames.map((name) => member(id, name, who))) });
  const publish = (id, activityIds, published = true, who = 'Baloo') => as(who, 'PATCH', `/api/camps/${id}/published`, { activityIds, published });
  const settle = (id, way, fields = {}, who = 'Baloo') =>
    as(who, 'PATCH', `/api/camps/${id}/journeys/${way}`, { mode: null, meetingPlace: '', meetsAt: null, note: '', ...fields });
  const intend = (id, intentions, who = 'Baloo') => as(who, 'PATCH', `/api/camps/${id}/intentions`, { intentions });
  const leader = async (id, firstName) => (await open(id, 'Hathi')).leaders.find((p) => p.name.startsWith(firstName)).id;
  const scheduleBody = (fields) => ({ kind: 'weekend', startsAt: null, endsAt: null, title: 'Weekend', sectionIds: [sections.louveteaux, sections.eclaireurs], fromDay: '2098-10-17', toDay: '2098-10-19', ...fields });
  /** The unit staff plans an activity of the schedule, a weekend of the meute and the troupe unless told; answers its id. */
  const schedule = async (fields = {}) => {
    const { fromDay, toDay, ...body } = scheduleBody(fields);
    assert.equal((await as('Hathi', 'POST', '/api/schedule/activities', { ...body, periods: [{ fromDay, toDay }] })).status, 201);
    return (await as('Hathi', 'GET', `/api/schedule?year=${scoutYearOf(fromDay)}`)).data.activities.findLast((a) => a.fromDay === fromDay && a.title === body.title).id;
  };
  const reschedule = (activityId, fields) => as('Hathi', 'PATCH', `/api/schedule/activities/${activityId}`, scheduleBody(fields));
  /** The camp of a section for an activity of the schedule, the meute's unless told. */
  const campOf = (activityId, who = 'Baloo', sectionId = sections.louveteaux) => as(who, 'POST', `/api/schedule/activities/${activityId}/camps`, { sectionId });
  const detail = async (activityId, who = 'Baloo') => (await as(who, 'GET', `/api/schedule/activities/${activityId}`)).data;
  return { ...s, as, member, invite, publish, camp, change, activityBody, plan, dayType, apply, settle, intend, open, listed, planned, leader, schedule, reschedule, campOf, detail };
}

describe('Camps: the camps of the sections', () => {
  test('an animateur makes a camp of their section, alone or with other sections; the animateurs of its sections, the unit staff and the administrators open it, the other animateurs and a cub do not', async () => {
    const { camp, listed, open, as, call, admin, sections } = await withCamps();
    const { status, data } = await camp();
    assert.equal(status, 201);
    await camp({ name: 'Camp d’unité', fromDay: '2027-04-03', toDay: '2027-04-04', sectionIds: [sections.louveteaux, sections.eclaireurs] });

    const page = (await as('Baloo', 'GET', '/api/camps?year=2026')).data;
    assert.deepEqual([page.reads, page.decides, page.linked], [true, false, true]);
    assert.deepEqual(page.camps, [
      { id: 2, name: 'Camp d’unité', place: 'Chevetogne', address: null, fromDay: '2027-04-03', toDay: '2027-04-04', sectionIds: [sections.louveteaux, sections.eclaireurs], scheduleActivityId: null, organizes: true },
      { id: 1, name: 'Grand camp', place: 'Chevetogne', address: null, fromDay: '2027-07-01', toDay: '2027-07-10', sectionIds: [sections.louveteaux], scheduleActivityId: null, organizes: true },
    ]);
    assert.deepEqual(
      page.sections.map((s) => [s.id, s.led]),
      [[sections.louveteaux, true], [sections.eclaireurs, false], [sections.staff, false]],
    );

    assert.deepEqual(await listed('Raksha'), ['Camp d’unité', 'Grand camp']);
    assert.deepEqual(await listed('Kaa'), ['Camp d’unité']);
    assert.deepEqual(await listed('Hathi'), ['Camp d’unité', 'Grand camp']);
    assert.deepEqual((await call('/api/camps?year=2026', { token: admin })).data.camps.length, 2);
    const mowgli = (await as('Mowgli', 'GET', '/api/camps?year=2026')).data;
    assert.deepEqual([mowgli.reads, mowgli.camps], [false, []]);

    assert.equal((await open(data.id, 'Raksha')).name, 'Grand camp');
    assert.equal((await as('Kaa', 'GET', `/api/camps/${data.id}`)).status, 403);
    assert.equal((await as('Mowgli', 'GET', `/api/camps/${data.id}`)).status, 403);
    assert.equal((await as('Mowgli', 'POST', '/api/camps', { name: 'Camp', place: '', address: '', fromDay: '2027-07-01', toDay: '2027-07-02', sectionIds: [sections.louveteaux] })).status, 403);
    assert.equal((await as('Baloo', 'GET', '/api/camps/99')).status, 404);
  });

  test('a camp is of one section at least, one of the animateur’s own unless the unit staff makes it, and lasts from its first day to its last, two months at most', async () => {
    const { camp, sections } = await withCamps();
    for (const sectionIds of [[], [sections.eclaireurs], [sections.louveteaux, sections.louveteaux], [999]]) {
      const refused = await camp({ sectionIds });
      assert.deepEqual([refused.status, refused.data.field], [400, 'sectionIds'], JSON.stringify(sectionIds));
    }
    assert.equal((await camp({ sectionIds: [sections.eclaireurs] }, 'Hathi')).status, 201);

    for (const period of [{ toDay: '2027-06-30' }, { toDay: '2027-09-01' }, { fromDay: '2027-02-30' }]) {
      const refused = await camp(period);
      assert.deepEqual([refused.status, refused.data.error], [400, 'camp_period'], JSON.stringify(period));
    }
    assert.equal((await camp({ toDay: '2027-07-01' })).status, 201);
    assert.equal((await camp({ toDay: '2027-08-31' })).status, 201);
    assert.equal((await camp({ name: ' ' })).data.field, 'name');
  });

  test('an activity is planned at an hour of a day of the camp, with or without an end, a place, a description, the material and the animateurs of the camp’s sections in charge; a day lists its activities by hour', async () => {
    const { camp, plan, open, planned, leader, activityBody, as, sections } = await withCamps();
    const id = (await camp()).data.id;
    const [baloo, raksha] = [await leader(id, 'Baloo'), await leader(id, 'Raksha')];
    assert.deepEqual((await open(id)).leaders.map((p) => p.name), ['Baloo Ours', 'Raksha Louve']);

    const made = await plan(id, { place: 'Prairie', description: lines('Stratego géant'), material: 'Foulards, cartes', leaderIds: [raksha, baloo] });
    assert.equal(made.status, 201);
    await plan(id, { title: 'Lever', startsAt: '07:30', endsAt: null });
    await plan(id, { title: 'Jeu de nuit', startsAt: '23:00', endsAt: '01:00' });
    await plan(id, { day: '2027-07-02', title: 'Hike', startsAt: '09:00', endsAt: '17:00' });

    assert.deepEqual(await planned(id, '2027-07-01'), ['07:30 Lever', '14:00 Grand jeu', '23:00 Jeu de nuit']);
    assert.deepEqual(await planned(id, '2027-07-02'), ['09:00 Hike']);
    const [lever, jeu] = (await open(id, 'Raksha')).activities;
    assert.deepEqual(lever, { id: 2, day: '2027-07-01', dayTypeId: null, title: 'Lever', startsAt: '07:30', endsAt: null, place: null, description: null, material: null, method: null, ambition: null, values: [], published: false, leaders: [] });
    assert.deepEqual(
      [jeu.endsAt, jeu.place, jeu.description, jeu.material, jeu.leaders],
      ['16:30', 'Prairie', lines('Stratego géant'), 'Foulards, cartes', [{ id: baloo, name: 'Baloo Ours' }, { id: raksha, name: 'Raksha Louve' }]],
    );

    const kaa = await leader((await camp({ sectionIds: [sections.eclaireurs] }, 'Hathi')).data.id, 'Kaa');
    for (const [fields, field] of [
      [{ day: '2027-06-30' }, 'day'],
      [{ day: '2027-07-11' }, 'day'],
      [{ title: '' }, 'title'],
      [{ startsAt: '25:00' }, 'startsAt'],
      [{ endsAt: '14:00' }, 'endsAt'],
      [{ leaderIds: [kaa] }, 'leaderIds'],
      [{ description: [{ insert: 'sans fin de ligne' }] }, 'description'],
    ]) {
      const refused = await plan(id, fields);
      assert.deepEqual([refused.status, refused.data.field], [400, field], JSON.stringify(fields));
    }

    const changed = await as('Raksha', 'PATCH', `/api/camps/${id}/activities/${made.data.id}`, activityBody({ day: '2027-07-02', title: 'Grand jeu des totems', startsAt: '10:00', endsAt: '12:00', leaderIds: [raksha] }));
    assert.equal(changed.status, 200);
    assert.deepEqual(await planned(id, '2027-07-02'), ['09:00 Hike', '10:00 Grand jeu des totems']);
    assert.deepEqual((await open(id)).activities.find((a) => a.id === made.data.id).leaders, [{ id: raksha, name: 'Raksha Louve' }]);

    assert.equal((await as('Baloo', 'DELETE', `/api/camps/${id}/activities/${made.data.id}`)).status, 200);
    assert.deepEqual(await planned(id, '2027-07-02'), ['09:00 Hike']);
    assert.equal((await as('Baloo', 'DELETE', `/api/camps/${id}/activities/${made.data.id}`)).status, 404);
  });

  test('a day type is a timetable under a name of its own in the camp; applied to days, its activities are added to theirs or replace them, and a day changed afterwards leaves the day type as it was', async () => {
    const { camp, plan, dayType, apply, open, planned, leader, activityBody, as } = await withCamps();
    const id = (await camp()).data.id;
    const baloo = await leader(id, 'Baloo');
    const normal = await dayType(id);
    assert.deepEqual((await as('Baloo', 'POST', `/api/camps/${id}/day-types`, { name: 'journée normale' })).data.error, 'day_type_name_taken');
    const hike = await dayType(id, 'Hike');
    await plan(id, { day: null, dayTypeId: normal, title: 'Lever', startsAt: '07:30', endsAt: null });
    await plan(id, { day: null, dayTypeId: normal, title: 'Veillée', startsAt: '20:30', endsAt: '22:00', place: 'Feu de camp', material: 'Bois', description: lines('Chants'), leaderIds: [baloo] });
    await plan(id, { day: null, dayTypeId: hike, title: 'Départ', startsAt: '09:00', endsAt: null });
    assert.deepEqual((await open(id)).dayTypes, [{ id: hike, name: 'Hike' }, { id: normal, name: 'Journée normale' }]);
    assert.deepEqual(await planned(id, normal), ['07:30 Lever', '20:30 Veillée']);

    await plan(id, { title: 'Arrivée des parents', startsAt: '10:00', endsAt: null });
    assert.equal((await apply(id, normal, ['2027-07-01', '2027-07-02'], false)).status, 200);
    assert.deepEqual(await planned(id, '2027-07-01'), ['07:30 Lever', '10:00 Arrivée des parents', '20:30 Veillée']);
    assert.deepEqual(await planned(id, '2027-07-02'), ['07:30 Lever', '20:30 Veillée']);
    const veillee = (await open(id)).activities.find((a) => a.day === '2027-07-02' && a.title === 'Veillée');
    assert.deepEqual(
      [veillee.endsAt, veillee.place, veillee.material, veillee.description, veillee.leaders],
      ['22:00', 'Feu de camp', 'Bois', lines('Chants'), [{ id: baloo, name: 'Baloo Ours' }]],
    );

    assert.equal((await apply(id, hike, ['2027-07-01'], true, 'Raksha')).status, 200);
    assert.deepEqual(await planned(id, '2027-07-01'), ['09:00 Départ']);
    assert.deepEqual(await planned(id, '2027-07-02'), ['07:30 Lever', '20:30 Veillée']);

    await as('Baloo', 'PATCH', `/api/camps/${id}/activities/${veillee.id}`, activityBody({ day: '2027-07-02', title: 'Veillée finale', startsAt: '21:00', endsAt: null }));
    assert.deepEqual(await planned(id, '2027-07-02'), ['07:30 Lever', '21:00 Veillée finale']);
    assert.deepEqual(await planned(id, normal), ['07:30 Lever', '20:30 Veillée']);

    for (const [days, replace, field] of [[[], false, 'days'], [['2027-07-11'], false, 'days'], [['2027-07-03', '2027-07-03'], false, 'days'], [['2027-07-03'], null, 'replace']]) {
      const refused = await apply(id, normal, days, replace);
      assert.deepEqual([refused.status, refused.data.field], [400, field], JSON.stringify(days));
    }

    assert.equal((await as('Baloo', 'PATCH', `/api/camps/${id}/day-types/${normal}`, { name: 'Journée au camp' })).status, 200);
    assert.equal((await as('Baloo', 'PATCH', `/api/camps/${id}/day-types/${normal}`, { name: 'hike' })).data.error, 'day_type_name_taken');
    assert.equal((await as('Baloo', 'DELETE', `/api/camps/${id}/day-types/${normal}`)).status, 200);
    assert.deepEqual((await open(id)).dayTypes, [{ id: hike, name: 'Hike' }]);
    assert.deepEqual(await planned(id, '2027-07-02'), ['07:30 Lever', '21:00 Veillée finale']);
    assert.equal((await apply(id, normal, ['2027-07-03'], false)).status, 404);
  });

  test('a camp put off takes what is planned along, or leaves it on its dates; a day that has activities is not left out of the camp', async () => {
    const { camp, change, plan, open, planned, sections } = await withCamps();
    const id = (await camp()).data.id;
    await plan(id);
    await plan(id, { day: '2027-07-10', title: 'Rangement', startsAt: '09:00', endsAt: null });

    assert.equal((await change(id, { name: 'Camp d’été', place: '', toDay: '2027-07-12', sectionIds: [sections.louveteaux, sections.eclaireurs] })).status, 200);
    const longer = await open(id, 'Kaa');
    assert.deepEqual([longer.name, longer.place, longer.toDay, longer.sectionIds], ['Camp d’été', null, '2027-07-12', [sections.louveteaux, sections.eclaireurs]]);
    assert.deepEqual(longer.leaders.map((p) => p.name), ['Baloo Ours', 'Kaa Python', 'Raksha Louve']);

    for (const period of [{ toDay: '2027-07-09' }, { fromDay: '2027-07-02' }, { fromDay: '2027-07-08', toDay: '2027-07-17' }]) {
      const refused = await change(id, period);
      assert.deepEqual([refused.status, refused.data.error], [409, 'camp_days_planned'], JSON.stringify(period));
    }
    assert.deepEqual(await planned(id, '2027-07-10'), ['09:00 Rangement']);

    assert.equal((await change(id, { fromDay: '2027-07-08', toDay: '2027-07-17', moveActivities: true })).status, 200);
    assert.deepEqual(await planned(id, '2027-07-08'), ['14:00 Grand jeu']);
    assert.deepEqual(await planned(id, '2027-07-17'), ['09:00 Rangement']);
    assert.equal((await change(id, { fromDay: '2027-07-01', toDay: '2027-07-09', moveActivities: true })).data.error, 'camp_days_planned');

    assert.equal((await change(id, { fromDay: '2027-07-05', toDay: '2027-07-17' })).status, 200);
    assert.deepEqual(await planned(id, '2027-07-08'), ['14:00 Grand jeu']);
    assert.equal((await change(id, { fromDay: '2027-07-08', toDay: '2027-07-17', moveActivities: null })).data.field, 'moveActivities');
  });

  test('the camps are listed a scout year at a time, each in the year of its first day, the one under way unless another is asked for; the years to choose from are that one and those that hold a camp of the member’s or a weekend they have yet to plan', async () => {
    const { camp, invite, schedule, as, sections } = await withCamps();
    const current = scoutYearOf(belgianNow().slice(0, 10));
    const years = (...held) => [...new Set([current, ...held])].sort((a, b) => b - a);
    const page = async (who, year) => (await as(who, 'GET', year === undefined ? '/api/camps' : `/api/camps?year=${year}`)).data;
    const names = async (who, year) => (await page(who, year)).camps.map((c) => c.name);

    await camp();
    await camp({ name: 'Camp de rentrée', fromDay: '2027-08-30', toDay: '2027-09-02' });
    const autumn = (await camp({ name: 'Camp de Toussaint', fromDay: '2027-09-01', toDay: '2027-09-03' })).data.id;
    await camp({ name: 'Camp de troupe', fromDay: '2024-10-26', toDay: '2024-10-27', sectionIds: [sections.eclaireurs] }, 'Kaa');
    const weekend = await schedule();

    assert.deepEqual(await names('Baloo', 2026), ['Grand camp', 'Camp de rentrée']);
    assert.deepEqual(await names('Baloo', 2027), ['Camp de Toussaint']);
    assert.deepEqual(await names('Baloo', 2024), []);
    assert.deepEqual([(await page('Baloo', 2026)).planned, (await page('Baloo', 2098)).planned.map((p) => p.activityId)], [[], [weekend]]);
    const shown = await page('Baloo');
    assert.deepEqual([shown.year, shown.years, (await page('Baloo', 2027)).year], [current, years(2098, 2027, 2026), 2027]);

    assert.deepEqual([(await page('Kaa')).years, await names('Kaa', 2024)], [years(2098, 2024), ['Camp de troupe']]);
    assert.deepEqual((await page('Hathi')).years, years(2098, 2027, 2026, 2024));
    assert.deepEqual((await page('Mowgli')).years, [current]);
    assert.equal((await invite(autumn, ['Mowgli'])).status, 200);
    assert.deepEqual([(await page('Mowgli')).years, await names('Mowgli', 2027)], [years(2027), ['Camp de Toussaint']]);

    for (const year of ['an', '2026.5', '1899']) {
      const refused = await as('Baloo', 'GET', `/api/camps?year=${year}`);
      assert.deepEqual([refused.status, refused.data.field], [400, 'year'], year);
    }
  });

  test('an animateur of another section changes nothing of a camp; one of its sections deletes it, with all that was planned', async () => {
    const { camp, change, plan, dayType, apply, settle, listed, activityBody, invite, publish, as, db } = await withCamps();
    const id = (await camp()).data.id;
    const normal = await dayType(id);
    const activity = (await plan(id)).data.id;

    for (const [method, path, body] of [
      ['PATCH', `/api/camps/${id}`, undefined],
      ['DELETE', `/api/camps/${id}`],
      ['POST', `/api/camps/${id}/day-types`, { name: 'Hike' }],
      ['PATCH', `/api/camps/${id}/day-types/${normal}`, { name: 'Hike' }],
      ['DELETE', `/api/camps/${id}/day-types/${normal}`],
      ['POST', `/api/camps/${id}/day-types/${normal}/apply`, { days: ['2027-07-02'], replace: false }],
      ['POST', `/api/camps/${id}/activities`, activityBody()],
      ['PATCH', `/api/camps/${id}/activities/${activity}`, activityBody()],
      ['DELETE', `/api/camps/${id}/activities/${activity}`],
      ['PATCH', `/api/camps/${id}/intentions`, { intentions: null }],
    ]) {
      assert.equal((await as('Kaa', method, path, body)).status, 403, `${method} ${path}`);
    }
    assert.equal((await change(id, {}, 'Kaa')).status, 403);
    // Taking part opens the camp, and changes none of this.
    await invite(id, ['Kaa']);
    assert.equal((await as('Kaa', 'GET', `/api/camps/${id}`)).status, 200);
    assert.equal((await change(id, {}, 'Kaa')).status, 403);
    assert.equal((await publish(id, [activity], true, 'Kaa')).status, 403);
    assert.equal((await settle(id, 'outward', { mode: 'train' }, 'Kaa')).status, 403);
    assert.equal((await settle(id, 'outward', { mode: 'train' })).status, 200);
    assert.equal((await as('Kaa', 'GET', `/api/camps/${id}/members`)).status, 403);
    assert.equal((await as('Kaa', 'PATCH', `/api/camps/${id}/participants`, { personIds: [] })).status, 403);
    // An activity or a day type of another camp is not this one's.
    const other = (await camp({ name: 'Petit camp' })).data.id;
    assert.equal((await as('Baloo', 'DELETE', `/api/camps/${other}/activities/${activity}`)).status, 404);
    assert.equal((await apply(other, normal, ['2027-07-02'], false)).status, 404);
    assert.equal((await plan(other, { day: null, dayTypeId: normal })).data.field, 'dayTypeId');

    assert.equal((await as('Raksha', 'DELETE', `/api/camps/${id}`)).status, 200);
    assert.deepEqual(await listed('Baloo'), ['Petit camp']);
    assert.deepEqual(
      ['camp_activities', 'camp_day_types', 'camp_sections', 'camp_participants', 'camp_journeys'].map((table) => db.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE camp_id = ?`).get(id).n),
      [0, 0, 0, 0, 0],
    );
  });

  test('the organizers choose the participants among all the members of the unit, animés and animateurs of any section; each then finds the camp among theirs', async () => {
    const { camp, invite, member, open, listed, as, sections } = await withCamps();
    const weekend = (await camp({ name: 'Week-end des animateurs', sectionIds: [sections.staff] }, 'Hathi')).data.id;
    assert.deepEqual(
      (await as('Hathi', 'GET', `/api/camps/${weekend}/members`)).data.members.map((m) => [m.name, m.leader]),
      [['Baloo Ours', true], ['Mowgli Jungle', false], ['Raksha Louve', true], ['Kaa Python', true], ['Bagheera Panthère', true], ['Hathi Éléphant', true]],
    );
    assert.equal((await invite(weekend, ['Baloo', 'Kaa'], 'Hathi')).status, 200);
    assert.deepEqual((await open(weekend, 'Hathi')).participants.map((p) => [p.name, p.leader]), [['Baloo Ours', true], ['Kaa Python', true]]);
    assert.deepEqual([await listed('Baloo'), await listed('Kaa'), await listed('Raksha')], [['Week-end des animateurs'], ['Week-end des animateurs'], []]);
    assert.equal((await as('Kaa', 'GET', '/api/camps?year=2026')).data.camps[0].organizes, false);

    const patrol = (await camp({ name: 'Week-end de patrouille', sectionIds: [sections.eclaireurs] }, 'Kaa')).data.id;
    assert.equal((await invite(patrol, ['Mowgli'], 'Kaa')).status, 200);
    assert.deepEqual(await listed('Mowgli'), ['Week-end de patrouille']);
    assert.equal((await as('Mowgli', 'GET', '/api/camps')).data.reads, false);

    const mowgli = await member(patrol, 'Mowgli', 'Kaa');
    for (const personIds of [[mowgli, mowgli], [999], null]) {
      const refused = await as('Kaa', 'PATCH', `/api/camps/${patrol}/participants`, { personIds });
      assert.deepEqual([refused.status, refused.data.field], [400, 'personIds'], JSON.stringify(personIds));
    }
    assert.equal((await invite(patrol, [], 'Kaa')).status, 200);
    assert.deepEqual(await listed('Mowgli'), []);
    assert.equal((await as('Mowgli', 'GET', `/api/camps/${patrol}`)).status, 403);
  });

  test('a participant reads nothing of the activities until the organizers publish them, then the day, the hours and the title of those published, and no detail', async () => {
    const { camp, plan, dayType, apply, invite, publish, open, leader } = await withCamps();
    const id = (await camp()).data.id;
    await invite(id, ['Mowgli', 'Kaa']);
    const detailed = { place: 'Prairie', description: lines('Stratego géant'), material: 'Foulards', leaderIds: [await leader(id, 'Baloo')] };
    const jeu = (await plan(id, detailed)).data.id;
    const surprise = (await plan(id, { ...detailed, title: 'Totémisation', startsAt: '23:00', endsAt: null })).data.id;
    const normal = await dayType(id);
    const lever = (await plan(id, { ...detailed, day: null, dayTypeId: normal, title: 'Lever', startsAt: '07:30' })).data.id;

    const before = await open(id, 'Mowgli');
    assert.deepEqual([before.name, before.place, before.fromDay, before.toDay, before.organizes], ['Grand camp', 'Chevetogne', '2027-07-01', '2027-07-10', false]);
    assert.deepEqual([before.activities, before.dayTypes, before.participants, before.leaders], [[], [], [], []]);

    assert.equal((await publish(id, [jeu, lever])).status, 200);
    for (const who of ['Mowgli', 'Kaa']) {
      assert.deepEqual((await open(id, who)).activities, [
        { id: jeu, day: '2027-07-01', dayTypeId: null, title: 'Grand jeu', startsAt: '14:00', endsAt: '16:30', place: null, description: null, material: null, method: null, ambition: null, values: [], published: true, leaders: [] },
      ]);
    }
    const organized = (await open(id)).activities;
    assert.deepEqual(organized.map((a) => [a.title, a.published]), [['Lever', false], ['Grand jeu', true], ['Totémisation', false]]);
    assert.equal(organized[1].material, 'Foulards');

    // What is added later waits to be published too.
    await publish(id, [jeu, surprise]);
    await apply(id, normal, ['2027-07-01'], false);
    assert.deepEqual((await open(id, 'Mowgli')).activities.map((a) => a.title), ['Grand jeu', 'Totémisation']);
    await publish(id, [surprise], false);
    assert.deepEqual((await open(id, 'Mowgli')).activities.map((a) => a.title), ['Grand jeu']);

    for (const [activityIds, published, field] of [[null, true, 'activityIds'], [['1'], true, 'activityIds'], [[jeu], null, 'published']]) {
      assert.equal((await publish(id, activityIds, published)).data.field, field);
    }
  });

  test('the organizers give the full address of the camp, and how one gets there and back: driven by the parents, by train or by coach, where and when to meet; the participants read it at once, and a journey emptied is to settle again', async () => {
    const { camp, change, settle, invite, open } = await withCamps();
    const address = 'Rue des Pirauds 1, 5590 Chevetogne';
    const id = (await camp({ address })).data.id;
    await invite(id, ['Mowgli']);
    assert.deepEqual([(await open(id, 'Mowgli')).address, (await open(id, 'Mowgli')).journeys], [address, []]);

    const byTrain = { mode: 'train', meetingPlace: 'Gare de Bruxelles-Central', meetsAt: '08:45', note: 'Prévoir un pique-nique' };
    assert.equal((await settle(id, 'outward', byTrain)).status, 200);
    assert.equal((await settle(id, 'homeward', { mode: 'coach' }, 'Raksha')).status, 200);
    assert.equal((await settle(id, 'homeward', { mode: 'parents', meetsAt: '14:00' }, 'Hathi')).status, 200);
    for (const who of ['Baloo', 'Mowgli']) {
      const { journeys } = await open(id, who);
      assert.deepEqual(journeys.find((j) => j.way === 'outward'), { way: 'outward', ...byTrain }, who);
      assert.deepEqual(journeys.find((j) => j.way === 'homeward'), { way: 'homeward', mode: 'parents', meetingPlace: null, meetsAt: '14:00', note: null }, who);
    }

    for (const [fields, field] of [
      [{ mode: 'plane' }, 'mode'],
      [{ meetsAt: '24:00' }, 'meetsAt'],
      [{ meetingPlace: 'x'.repeat(301) }, 'meetingPlace'],
      [{ note: 'x'.repeat(2001) }, 'note'],
    ]) {
      const refused = await settle(id, 'outward', fields);
      assert.deepEqual([refused.status, refused.data.field], [400, field]);
    }
    assert.equal((await settle(id, 'sideways', byTrain)).status, 404);
    assert.equal((await change(id, { address: 'x'.repeat(301) })).data.field, 'address');

    assert.equal((await settle(id, 'outward')).status, 200);
    assert.equal((await change(id)).status, 200);
    const emptied = await open(id, 'Mowgli');
    assert.deepEqual([emptied.address, emptied.journeys.map((j) => j.way)], [null, ['homeward']]);
  });

  test('an activity is tied to an element of the scout method, an aim of the educational ambition, each or none, and as many scout values as wanted, as the PASS of Les Scouts has it; a day type carries them onto the days it is applied to', async () => {
    const { camp, plan, dayType, apply, open, activityBody, as } = await withCamps();
    const id = (await camp()).data.id;
    const tied = (a) => [a.title, a.method, a.ambition, a.values];
    const jeu = (await plan(id, { title: 'Chasse au trésor dans les bois', method: 'nature', ambition: 'autonomous', values: ['curiosity', 'perseverance', 'respect_for_nature'] })).data.id;
    await plan(id, { title: 'Lever', startsAt: '07:30', endsAt: null, values: ['self_respect'] });
    assert.deepEqual((await open(id, 'Raksha')).activities.map(tied), [['Lever', null, null, ['self_respect']], ['Chasse au trésor dans les bois', 'nature', 'autonomous', ['curiosity', 'perseverance', 'respect_for_nature']]]);

    await as('Raksha', 'PATCH', `/api/camps/${id}/activities/${jeu}`, activityBody({ title: 'Journée piscine', method: 'relationship', ambition: 'sociable', values: ['perseverance', 'fraternity'] }));
    assert.deepEqual(tied((await open(id)).activities[1]), ['Journée piscine', 'relationship', 'sociable', ['perseverance', 'fraternity']]);
    await as('Raksha', 'PATCH', `/api/camps/${id}/activities/${jeu}`, activityBody({ title: 'Sieste' }));
    assert.deepEqual(tied((await open(id)).activities[1]), ['Sieste', null, null, []]);

    const normal = await dayType(id);
    await plan(id, { day: null, dayTypeId: normal, title: 'Conseil de sizaine', startsAt: '17:00', endsAt: null, method: 'small_group', ambition: 'inner', values: ['optimism', 'sharing'] });
    await apply(id, normal, ['2027-07-02', '2027-07-03'], false);
    assert.deepEqual(
      (await open(id)).activities.filter((a) => a.day > '2027-07-01').map((a) => [a.day, ...tied(a)]),
      ['2027-07-02', '2027-07-03'].map((day) => [day, 'Conseil de sizaine', 'small_group', 'inner', ['optimism', 'sharing']]),
    );

    for (const [fields, field] of [
      [{ method: 'perseverance' }, 'method'],
      [{ ambition: 'Sociable' }, 'ambition'],
      [{ values: ['nature'] }, 'values'],
      [{ values: ['trust', 'trust'] }, 'values'],
      [{ values: null }, 'values'],
    ]) {
      const refused = await plan(id, fields);
      assert.deepEqual([refused.status, refused.data.field], [400, field], JSON.stringify(fields));
    }
  });

  test('the organizers write what they intend for their scouts by the end of the camp, and empty it; a participant reads neither it nor what a published activity is tied to', async () => {
    const { camp, plan, invite, publish, intend, open } = await withCamps();
    const id = (await camp()).data.id;
    await invite(id, ['Mowgli', 'Kaa']);
    assert.equal((await open(id)).intentions, null);

    const intentions = [{ insert: 'Que chaque louveteau trouve sa place dans sa sizaine' }, { insert: '\n', attributes: { block: 'ul' } }];
    assert.equal((await intend(id, intentions)).status, 200);
    assert.deepEqual((await open(id, 'Raksha')).intentions, intentions);
    assert.deepEqual((await open(id, 'Hathi')).intentions, intentions);

    const jeu = (await plan(id, { method: 'action', ambition: 'partner', values: ['solidarity'] })).data.id;
    await publish(id, [jeu]);
    for (const who of ['Mowgli', 'Kaa']) {
      const read = await open(id, who);
      assert.deepEqual([read.intentions, read.activities.map((a) => [a.title, a.method, a.ambition, a.values])], [null, [['Grand jeu', null, null, []]]], who);
    }

    assert.equal((await intend(id, intentions, 'Kaa')).status, 403);
    for (const refused of [undefined, 'Grandir', [{ insert: 'sans fin de ligne' }]]) {
      assert.equal((await intend(id, refused)).data.field, 'intentions', JSON.stringify(refused));
    }
    assert.equal((await intend(id, null, 'Raksha')).status, 200);
    assert.equal((await open(id)).intentions, null);
  });

  test('a participant who is no longer a member the next scout year stays among those of the camp, in the section they were in', async () => {
    const { camp, invite, open, member, importDesk, call, admin, as } = await withCamps();
    const id = (await camp()).data.id;
    await invite(id, ['Mowgli', 'Raksha']);
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    await importDesk(csv(...UNIT.slice(1)), next.id);
    assert.equal((await call(`/api/admin/years/${next.id}/current`, { method: 'POST', token: admin, body: {} })).status, 200);

    assert.deepEqual((await open(id)).participants.map((p) => [p.name, p.sectionName, p.leader]), [['Raksha Louve', 'MEUTE FLEUR ROUGE', true], ['Mowgli Jungle', 'MEUTE FLEUR ROUGE', false]]);
    assert.equal((await as('Baloo', 'PATCH', `/api/camps/${id}/participants`, { personIds: [await member(id, 'Mowgli')] })).status, 200);
    assert.deepEqual((await open(id)).participants.map((p) => p.name), ['Mowgli Jungle']);
  });
});

describe('Camps: what the sections plan of the activities of the schedule', () => {
  test('a weekend or a camp of the schedule still to come is among the camps of who plans for its sections, to be planned: the first to open it for a section makes the section’s camp, under its title and on its days, and the others open the same', async () => {
    const { schedule, campOf, open, as, sections } = await withCamps();
    const weekend = await schedule();
    await schedule({ kind: 'meeting', title: 'Réunion 14-18', startsAt: '14:00', endsAt: '18:00', fromDay: '2098-10-05', toDay: '2098-10-05' });
    await schedule({ title: 'Weekend passé', fromDay: '2026-10-17', toDay: '2026-10-18' });
    const page = async (who) => (await as(who, 'GET', '/api/camps?year=2098')).data;
    const toPlan = { activityId: weekend, title: 'Weekend', fromDay: '2098-10-17', toDay: '2098-10-19' };
    assert.deepEqual((await page('Baloo')).planned, [{ ...toPlan, sectionIds: [sections.louveteaux] }]);
    assert.deepEqual((await page('Kaa')).planned, [{ ...toPlan, sectionIds: [sections.eclaireurs] }]);
    assert.deepEqual((await page('Hathi')).planned, [{ ...toPlan, sectionIds: [sections.louveteaux, sections.eclaireurs] }]);
    assert.deepEqual((await page('Mowgli')).planned, []);

    const { status, data } = await campOf(weekend);
    assert.equal(status, 200);
    assert.deepEqual((await campOf(weekend, 'Raksha')).data, data);
    assert.deepEqual((await campOf(weekend, 'Hathi')).data, data);
    const theirs = await page('Baloo');
    assert.deepEqual(theirs.camps, [{ id: data.id, name: 'Weekend', place: null, address: null, fromDay: '2098-10-17', toDay: '2098-10-19', sectionIds: [sections.louveteaux], scheduleActivityId: weekend, organizes: true }]);
    assert.deepEqual(theirs.planned, []);
    assert.equal((await open(data.id, 'Raksha')).name, 'Weekend');
    assert.deepEqual((await page('Hathi')).planned, [{ ...toPlan, sectionIds: [sections.eclaireurs] }]);
    assert.deepEqual((await page('Kaa')).camps, []);

    // The schedule gives each member the camps of the weekend they may open.
    const shown = async (who) => (await as(who, 'GET', '/api/schedule?year=2098')).data;
    assert.deepEqual((await shown('Baloo')).activities.map((a) => a.camps), [[], [{ id: data.id, sectionIds: [sections.louveteaux] }]]);
    assert.deepEqual((await shown('Kaa')).activities.map((a) => a.camps), [[], []]);
    assert.deepEqual((await shown('Baloo')).sections.map((s) => s.led), [true, false, false]);
    assert.deepEqual([(await shown('Baloo')).reads, (await shown('Mowgli')).reads], [true, false]);

    assert.equal((await campOf(weekend, 'Baloo', sections.eclaireurs)).status, 403);
    assert.equal((await campOf(weekend, 'Mowgli')).status, 403);
    assert.deepEqual([(await campOf(weekend, 'Hathi', sections.staff)).status, (await campOf(weekend, 'Hathi', 'meute')).data.field], [400, 'sectionId']);
    assert.equal((await campOf(999)).status, 404);
  });

  test('the camp of a weekend of the schedule is on the days the schedule has: its organizers change the rest of it, not its days; moved in the schedule, it moves with what is planned in it, and what would be after its last day is on that day', async () => {
    const { schedule, reschedule, campOf, change, plan, planned, open, sections } = await withCamps();
    const weekend = await schedule();
    const { id } = (await campOf(weekend)).data;
    await plan(id, { day: '2098-10-17', title: 'Installation', startsAt: '18:00', endsAt: null });
    await plan(id, { day: '2098-10-19', title: 'Rangement', startsAt: '10:00', endsAt: null });
    const days = { fromDay: '2098-10-17', toDay: '2098-10-19' };

    const refused = await change(id, { ...days, toDay: '2098-10-20' });
    assert.deepEqual([refused.status, refused.data.error], [409, 'camp_days_scheduled']);
    assert.equal((await change(id, { ...days, name: 'Weekend de meute', place: 'Ohey', sectionIds: [sections.louveteaux, sections.eclaireurs] })).status, 200);

    assert.equal((await reschedule(weekend, { fromDay: '2098-10-24', toDay: '2098-10-25' })).status, 200);
    const moved = await open(id);
    assert.deepEqual([moved.name, moved.fromDay, moved.toDay], ['Weekend de meute', '2098-10-24', '2098-10-25']);
    assert.deepEqual(await planned(id, '2098-10-24'), ['18:00 Installation']);
    assert.deepEqual(await planned(id, '2098-10-25'), ['10:00 Rangement']);
    // Other hours or another title leave it where it is.
    assert.equal((await reschedule(weekend, { fromDay: '2098-10-24', toDay: '2098-10-25', title: 'Weekend de Toussaint' })).status, 200);
    assert.deepEqual(await planned(id, '2098-10-24'), ['18:00 Installation']);
  });

  test('a weekend deleted from the schedule leaves its camps as they are, camps of their own from then on, whose organizers change the days', async () => {
    const { schedule, campOf, change, plan, planned, open, as } = await withCamps();
    const weekend = await schedule();
    const { id } = (await campOf(weekend)).data;
    await plan(id, { day: '2098-10-18' });
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${weekend}`)).status, 200);

    assert.equal((await open(id)).scheduleActivityId, null);
    assert.deepEqual(await planned(id, '2098-10-18'), ['14:00 Grand jeu']);
    assert.equal((await change(id, { fromDay: '2098-10-18', toDay: '2098-10-20' })).status, 200);
  });

  test('what a section plans of a meeting of the schedule is read with the meeting, by its animateurs and the unit staff, not among the camps: they put animateurs of the section in charge of it and plan its activities, tied to the PASS; the meeting moved, they move with it', async () => {
    const { schedule, reschedule, campOf, plan, detail, as, sections } = await withCamps();
    const meeting = { kind: 'meeting', title: 'Réunion 14-18', startsAt: '14:00', endsAt: '18:00', fromDay: '2098-10-05', toDay: '2098-10-05' };
    const activity = await schedule(meeting);
    const before = await detail(activity);
    assert.equal(before.activity.title, 'Réunion 14-18');
    assert.deepEqual(before.sections.map((s) => [s.id, s.led]), [[sections.louveteaux, true], [sections.eclaireurs, false]]);
    assert.deepEqual(before.plans.map((p) => [p.sectionId, p.leaders.map((l) => l.name), p.camp]), [[sections.louveteaux, ['Baloo Ours', 'Raksha Louve'], null]]);
    assert.deepEqual((await detail(activity, 'Kaa')).plans.map((p) => p.sectionId), [sections.eclaireurs]);
    assert.deepEqual((await detail(activity, 'Hathi')).plans.map((p) => p.sectionId), [sections.louveteaux, sections.eclaireurs]);
    assert.equal((await as('Mowgli', 'GET', `/api/schedule/activities/${activity}`)).status, 403);
    assert.equal((await as('Baloo', 'GET', '/api/schedule/activities/999')).status, 404);

    const { id } = (await campOf(activity)).data;
    const [baloo, raksha] = before.plans[0].leaders.map((l) => l.id);
    const kaa = (await detail(activity, 'Kaa')).plans[0].leaders[0].id;
    const inCharge = (leaderIds, who = 'Raksha') => as(who, 'PATCH', `/api/camps/${id}/leaders`, { leaderIds });
    assert.equal((await inCharge([raksha, baloo])).status, 200);
    assert.equal((await plan(id, { day: '2098-10-05', title: 'Grand jeu', method: 'action', ambition: 'sociable', values: ['fraternity'], leaderIds: [baloo] })).status, 201);
    for (const leaderIds of [[kaa], [baloo, baloo], 'Baloo']) assert.deepEqual([(await inCharge(leaderIds)).status, (await inCharge(leaderIds)).data.field], [400, 'leaderIds'], JSON.stringify(leaderIds));
    assert.equal((await inCharge([baloo], 'Kaa')).status, 403);

    const [planned] = (await detail(activity, 'Hathi')).plans;
    assert.deepEqual([planned.camp.id, planned.camp.fromDay, planned.camp.toDay, planned.camp.scheduleActivityId], [id, '2098-10-05', '2098-10-05', activity]);
    assert.deepEqual(planned.camp.inCharge.map((l) => l.name), ['Baloo Ours', 'Raksha Louve']);
    assert.deepEqual(planned.camp.activities.map((a) => [a.day, a.startsAt, a.title, a.method, a.ambition, a.values, a.leaders.map((l) => l.name)]), [['2098-10-05', '14:00', 'Grand jeu', 'action', 'sociable', ['fraternity'], ['Baloo Ours']]]);
    assert.deepEqual((await detail(activity, 'Kaa')).plans.map((p) => p.camp), [null]);
    const camps = (await as('Baloo', 'GET', '/api/camps?year=2098')).data;
    assert.deepEqual([camps.camps, camps.planned], [[], []]);

    assert.equal((await reschedule(activity, { ...meeting, fromDay: '2098-10-12', toDay: '2098-10-12' })).status, 200);
    assert.deepEqual((await detail(activity)).plans[0].camp.activities.map((a) => a.day), ['2098-10-12']);
  });

  test('a meeting deleted from the schedule leaves what a section planned in it as a camp of the section, and takes along what nothing is planned in', async () => {
    const { schedule, campOf, plan, listed, as, sections } = await withCamps();
    const activity = await schedule({ kind: 'meeting', title: 'Réunion 14-18', startsAt: '14:00', endsAt: '18:00', fromDay: '2098-10-05', toDay: '2098-10-05' });
    const { id } = (await campOf(activity)).data;
    await plan(id, { day: '2098-10-05' });
    assert.equal((await campOf(activity, 'Kaa', sections.eclaireurs)).status, 200);
    assert.equal((await as('Hathi', 'DELETE', `/api/schedule/activities/${activity}`)).status, 200);

    assert.deepEqual(await listed('Baloo', 2098), ['Réunion 14-18']);
    assert.deepEqual(await listed('Kaa', 2098), []);
  });
});

test('the scout value an activity had when it was tied to one only is the first of its values', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 84);
  db.exec(`INSERT INTO camps (id, name, from_day, to_day, created_at) VALUES (1, 'Grand camp', '2027-07-01', '2027-07-10', 1);
    INSERT INTO camp_activities (id, camp_id, day, title, starts_at, pass_value) VALUES (1, 1, '2027-07-01', 'Lever', '07:30', NULL), (2, 1, '2027-07-01', 'Grand jeu', '14:00', 'perseverance');`);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT activity_id, value FROM camp_activity_values').all().map((v) => [v.activity_id, v.value]), [[2, 'perseverance']]);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM camp_activities').get().n, 2);
});
