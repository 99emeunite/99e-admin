import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit } from './unit.js';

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
    as(who, 'POST', '/api/camps', { name: 'Grand camp', place: 'Chevetogne', fromDay: '2027-07-01', toDay: '2027-07-10', sectionIds: [sections.louveteaux], ...fields });
  const change = (id, fields = {}, who = 'Baloo') =>
    as(who, 'PATCH', `/api/camps/${id}`, {
      name: 'Grand camp',
      place: 'Chevetogne',
      fromDay: '2027-07-01',
      toDay: '2027-07-10',
      sectionIds: [sections.louveteaux],
      moveActivities: false,
      ...fields,
    });
  const activityBody = (fields) => ({ day: '2027-07-01', dayTypeId: null, title: 'Grand jeu', startsAt: '14:00', endsAt: '16:30', place: '', description: null, material: '', leaderIds: [], ...fields });
  const plan = (id, fields = {}, who = 'Baloo') => as(who, 'POST', `/api/camps/${id}/activities`, activityBody(fields));
  const dayType = async (id, name = 'Journée normale', who = 'Baloo') => (await as(who, 'POST', `/api/camps/${id}/day-types`, { name })).data.id;
  const apply = (id, typeId, days, replace, who = 'Baloo') => as(who, 'POST', `/api/camps/${id}/day-types/${typeId}/apply`, { days, replace });
  const open = async (id, who = 'Baloo') => (await as(who, 'GET', `/api/camps/${id}`)).data;
  const listed = async (who) => (await as(who, 'GET', '/api/camps')).data.camps.map((c) => c.name);
  /** « 08:00 Déjeuner » for each activity of a day, or of a day type. */
  const planned = async (id, on, who = 'Baloo') =>
    (await open(id, who)).activities.filter((a) => (typeof on === 'number' ? a.dayTypeId === on : a.day === on)).map((a) => `${a.startsAt} ${a.title}`);
  const leader = async (id, firstName) => (await open(id, 'Hathi')).leaders.find((p) => p.name.startsWith(firstName)).id;
  return { ...s, as, camp, change, activityBody, plan, dayType, apply, open, listed, planned, leader };
}

describe('Camps: the camps of the sections', () => {
  test('an animateur makes a camp of their section, alone or with other sections; the animateurs of its sections, the unit staff and the administrators open it, the other animateurs and a cub do not', async () => {
    const { camp, listed, open, as, call, admin, sections } = await withCamps();
    const { status, data } = await camp();
    assert.equal(status, 201);
    await camp({ name: 'Camp d’unité', fromDay: '2027-04-03', toDay: '2027-04-04', sectionIds: [sections.louveteaux, sections.eclaireurs] });

    const page = (await as('Baloo', 'GET', '/api/camps')).data;
    assert.deepEqual([page.reads, page.decides, page.linked], [true, false, true]);
    assert.deepEqual(page.camps, [
      { id: 2, name: 'Camp d’unité', place: 'Chevetogne', fromDay: '2027-04-03', toDay: '2027-04-04', sectionIds: [sections.louveteaux, sections.eclaireurs] },
      { id: 1, name: 'Grand camp', place: 'Chevetogne', fromDay: '2027-07-01', toDay: '2027-07-10', sectionIds: [sections.louveteaux] },
    ]);
    assert.deepEqual(
      page.sections.map((s) => [s.id, s.led]),
      [[sections.louveteaux, true], [sections.eclaireurs, false], [sections.staff, false]],
    );

    assert.deepEqual(await listed('Raksha'), ['Camp d’unité', 'Grand camp']);
    assert.deepEqual(await listed('Kaa'), ['Camp d’unité']);
    assert.deepEqual(await listed('Hathi'), ['Camp d’unité', 'Grand camp']);
    assert.deepEqual((await call('/api/camps', { token: admin })).data.camps.length, 2);
    const mowgli = (await as('Mowgli', 'GET', '/api/camps')).data;
    assert.deepEqual([mowgli.reads, mowgli.camps, mowgli.sections], [false, [], []]);

    assert.equal((await open(data.id, 'Raksha')).name, 'Grand camp');
    assert.equal((await as('Kaa', 'GET', `/api/camps/${data.id}`)).status, 403);
    assert.equal((await as('Mowgli', 'GET', `/api/camps/${data.id}`)).status, 403);
    assert.equal((await as('Mowgli', 'POST', '/api/camps', { name: 'Camp', place: '', fromDay: '2027-07-01', toDay: '2027-07-02', sectionIds: [sections.louveteaux] })).status, 403);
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
    assert.deepEqual(lever, { id: 2, day: '2027-07-01', dayTypeId: null, title: 'Lever', startsAt: '07:30', endsAt: null, place: null, description: null, material: null, leaders: [] });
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

  test('an animateur of another section changes nothing of a camp; one of its sections deletes it, with all that was planned', async () => {
    const { camp, change, plan, dayType, apply, listed, activityBody, as, db } = await withCamps();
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
    ]) {
      assert.equal((await as('Kaa', method, path, body)).status, 403, `${method} ${path}`);
    }
    assert.equal((await change(id, {}, 'Kaa')).status, 403);
    // An activity or a day type of another camp is not this one's.
    const other = (await camp({ name: 'Petit camp' })).data.id;
    assert.equal((await as('Baloo', 'DELETE', `/api/camps/${other}/activities/${activity}`)).status, 404);
    assert.equal((await apply(other, normal, ['2027-07-02'], false)).status, 404);
    assert.equal((await plan(other, { day: null, dayTypeId: normal })).data.field, 'dayTypeId');

    assert.equal((await as('Raksha', 'DELETE', `/api/camps/${id}`)).status, 200);
    assert.deepEqual(await listed('Baloo'), ['Petit camp']);
    assert.deepEqual(
      ['camp_activities', 'camp_day_types', 'camp_sections'].map((table) => db.prepare(`SELECT COUNT(*) AS n FROM ${table} WHERE camp_id = ?`).get(id).n),
      [0, 0, 0],
    );
  });
});
