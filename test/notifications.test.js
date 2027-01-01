import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { setTimeout as wait } from 'node:timers/promises';
import { startUnit } from './unit.js';
import crypto from 'node:crypto';
import { fakePush } from './fake-push.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

/** The unit, each member with a phone that asked for the notifications. */
async function start(config = {}) {
  const push = fakePush();
  const unit = await startUnit(servers, { pushService: push.fetch, ...config });
  const { call, tokens, admin, sections } = unit;
  const tokenOf = (name) => (name === 'Akela' ? admin : tokens[name]);
  const names = [...Object.keys(tokens), 'Akela'];
  const phones = {};
  for (const name of names) {
    phones[name] = push.browser(name);
    await call('/api/push/devices', { method: 'POST', token: tokenOf(name), body: phones[name].subscription });
  }
  const as = (name, method, path, body) => call(path, { method, token: tokenOf(name), body });
  const list = async (name) => (await as(name, 'GET', '/api/notifications')).data.notifications;
  const unread = async (name) => (await as(name, 'GET', '/api/notifications/unread')).data.unread;
  /** The titles of those still to do in the list, which the count of the bell agrees with. */
  const toDo = async (name) => {
    const titles = (await list(name)).filter((n) => n.toDo).map((n) => n.title);
    assert.equal((await as(name, 'GET', '/api/notifications/unread')).data.toDo, titles.length);
    return titles;
  };
  const readAll = async (name) => as(name, 'POST', '/api/notifications/read', { upTo: (await list(name))[0].id });
  // The accounts made for the unit, each linked to its member since, are no longer told to Akela.
  const seen = Object.fromEntries(names.map((name) => [name, 0]));
  /** Each notification the app received since the last time it was asked, « Baloo: title | body | url », by member. */
  const told = async () => {
    const fresh = [];
    for (const name of names) {
      const news = (await list(name)).filter((n) => n.id > seen[name]).reverse();
      if (news.length) seen[name] = news.at(-1).id;
      // An amount's no-break space as a plain one.
      fresh.push(...news.map((n) => `${name}: ${n.title} | ${n.body} | ${n.url}`.replaceAll('\u00a0', ' ')));
    }
    return fresh;
  };
  const types = async (name) => (await as(name, 'GET', '/api/notifications/types')).data.types;
  const turn = (name, type, on) => as(name, 'PATCH', `/api/notifications/types/${type}`, { on });
  // As the app sends a task.
  const plan = (task) =>
    as('Hathi', 'POST', '/api/tasks', { name: 'Poubelles', description: null, fixedTaskId: null, weekday: null, startsAt: null, endsAt: null, skippedDays: [], turnWeeks: null, turnStarts: null, sectionIds: [sections.louveteaux], ...task });
  /** The half hour left to correct the tasks goes by, at midnight, when no reminder is due. */
  const settled = async () => {
    unit.db.prepare('UPDATE turn_changes SET changed_at = changed_at - ?').run(2 * 86_400_000);
    await unit.app.remind(`${new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' })}T00:00`);
  };
  return { ...unit, push, phones, as, list, unread, toDo, readAll, told, types, turn, plan, settled };
}

const NEW_YEAR = { fromDay: '2099-01-05', toDay: '2099-01-05' };

describe('The notifications in the app', () => {
  test('each is in the list of whom it is for, the last first, unread until they open the list; another’s is not theirs', async () => {
    const { app, plan, as, list, unread, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    await app.remind('2099-01-04T18:00');
    const [last, planned] = await list('Baloo');
    assert.deepEqual([last.title, planned.title, last.read, last.url], ['Demain : Poubelles', 'Nouveau tour : Poubelles', false, '/tasks']);
    assert.ok(Math.abs(last.at - Date.now()) < 60_000);
    assert.equal(await unread('Baloo'), 2);

    assert.equal((await as('Baloo', 'POST', '/api/notifications/read', { upTo: planned.id })).data.unread, 1);
    assert.deepEqual((await list('Baloo')).map((n) => n.read), [false, true]);
    assert.equal(await unread('Raksha'), 2);
    assert.ok(!(await list('Kaa')).some((n) => n.title.includes('Demain')));
  });

  test('once its turn is ticked, the reminder is no longer to read by anyone', async () => {
    const { db, app, plan, as, unread, readAll, settled } = await start();
    const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
    await plan({ fromDay: today, toDay: today });
    await settled();
    for (const name of ['Baloo', 'Raksha']) await readAll(name);
    await app.remind(`${today}T08:00`);
    assert.deepEqual([await unread('Baloo'), await unread('Raksha')], [1, 1]);
    const { id } = db.prepare('SELECT id FROM task_turns').get();
    await as('Raksha', 'POST', `/api/tasks/turns/${id}/done`, { doneOn: today });
    assert.deepEqual([await unread('Baloo'), await unread('Raksha')], [0, 0]);
  });

  test('a reminder takes the place of the one before it; once its turn is ticked, what was told of it leaves the list of everyone, and is there again once the tick is taken back', async () => {
    const { db, app, plan, as, list, unread, settled } = await start();
    const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
    const yesterday = new Date(Date.now() - 86_400_000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
    await plan({ fromDay: today, toDay: today });
    await settled();
    await app.remind(`${yesterday}T18:00`);
    await app.remind(`${today}T08:00`);
    const titles = async (name) => (await list(name)).map((n) => n.title);
    assert.deepEqual(await titles('Baloo'), ['Aujourd’hui : Poubelles', 'Nouveau tour : Poubelles']);
    assert.equal(await unread('Baloo'), 2);
    const { id } = db.prepare('SELECT id FROM task_turns').get();
    const done = (doneOn) => as('Raksha', 'POST', `/api/tasks/turns/${id}/done`, { doneOn });
    await done(today);
    for (const name of ['Baloo', 'Raksha']) assert.deepEqual([await titles(name), await unread(name)], [[], 0]);
    await done(null);
    assert.deepEqual(await titles('Baloo'), ['Aujourd’hui : Poubelles', 'Nouveau tour : Poubelles']);
  });

  test('a member puts away what only informs, which leaves their list and no one else’s, and takes that back; what asks for something stays until it is done, and says what for', async () => {
    const { app, as, plan, list, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    await app.remind('2099-01-04T18:00');
    const titles = async (name) => (await list(name)).map((n) => n.title);
    const both = ['Demain : Poubelles', 'Nouveau tour : Poubelles'];
    assert.deepEqual(await titles('Baloo'), both);
    const [reminder, planned] = await list('Baloo');
    assert.deepEqual([reminder.until, planned.until], ['Jusqu’à ce que le tour soit coché', null]);
    const dismiss = (ids, dismissed) => as('Baloo', 'POST', '/api/notifications/dismissed', { ids, dismissed });
    const [, theirs] = await list('Raksha');
    assert.deepEqual((await dismiss([reminder.id, planned.id, theirs.id], true)).data, { unread: 1, toDo: 1 });
    assert.deepEqual([await titles('Baloo'), await titles('Raksha')], [['Demain : Poubelles'], both]);
    assert.deepEqual((await dismiss([planned.id], false)).data, { unread: 2, toDo: 1 });
    assert.deepEqual(await titles('Baloo'), both);
    assert.deepEqual([(await dismiss('all', true)).data.field, (await dismiss([planned.id], 'yes')).data.field], ['ids', 'dismissed']);
  });

  test('one of more than 90 days leaves the list', async () => {
    const { db, app, plan, list } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-05T08:00');
    assert.ok((await list('Baloo')).length > 0);
    db.prepare('UPDATE notifications SET created_at = ?').run(Date.now() - 91 * 86_400_000);
    await app.remind('2099-01-05T09:00');
    assert.deepEqual(await list('Baloo'), []);
  });
});

describe('The notifications still to do', () => {
  const day = (n) => new Date(Date.now() + n * 86_400_000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });

  test('a turn’s reminders count for one, read or not, until it is ticked by anyone; the tick taken back, it is to do again; what only informs never counts', async () => {
    const { app, as, plan, toDo, unread, readAll, settled } = await start();
    await plan({ fromDay: day(0), toDay: day(0) });
    await settled();
    assert.equal(await unread('Baloo'), 1);
    assert.deepEqual(await toDo('Baloo'), []);
    await app.remind(`${day(0)}T08:00`);
    await app.remind(`${day(1)}T08:00`);
    await readAll('Baloo');
    assert.equal(await unread('Baloo'), 0);
    assert.deepEqual([await toDo('Baloo'), await toDo('Raksha'), await toDo('Kaa')], [['En retard : Poubelles'], ['En retard : Poubelles'], []]);

    const [{ id }] = (await as('Baloo', 'GET', '/api/tasks')).data.turns;
    const done = (doneOn) => as('Raksha', 'POST', `/api/tasks/turns/${id}/done`, { doneOn });
    await done(day(0));
    assert.deepEqual([await toDo('Baloo'), await toDo('Raksha')], [[], []]);
    await done(null);
    assert.deepEqual(await toDo('Baloo'), ['En retard : Poubelles']);
  });

  test('a turn given to another section, or moved, is no longer to do by those reminded of it', async () => {
    const { app, as, plan, sections, toDo, settled } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-04T18:00');
    assert.deepEqual(await toDo('Baloo'), ['Demain : Poubelles']);
    const [{ id }] = (await as('Hathi', 'GET', '/api/tasks')).data.turns;
    await as('Hathi', 'POST', `/api/tasks/turns/${id}/days`, { weekday: null, fromDay: '2099-02-05', toDay: '2099-02-05', skippedDays: [] });
    await settled();
    assert.deepEqual(await toDo('Baloo'), []);
    await app.remind('2099-02-04T18:00');
    assert.deepEqual(await toDo('Baloo'), ['Demain : Poubelles']);
    await as('Hathi', 'PATCH', `/api/tasks/turns/${id}`, { sectionId: sections.eclaireurs });
    await settled();
    assert.deepEqual(await toDo('Baloo'), []);
  });

  test('a turn offered is to answer until a section takes it, it is withdrawn or it is over', async () => {
    const { db, as, plan, sections, toDo } = await start();
    await plan(NEW_YEAR);
    const [{ id }] = (await as('Baloo', 'GET', '/api/tasks')).data.turns;
    const invite = () => as('Baloo', 'POST', `/api/tasks/turns/${id}/invite`, { sectionIds: [sections.eclaireurs, sections.staff] });
    const offered = ['Tour proposé : Poubelles'];
    await invite();
    assert.deepEqual([await toDo('Kaa'), await toDo('Bagheera')], [offered, offered]);
    await as('Baloo', 'DELETE', `/api/tasks/turns/${id}/offer`);
    assert.deepEqual(await toDo('Kaa'), []);
    await as('Baloo', 'POST', `/api/tasks/turns/${id}/offer`);
    assert.deepEqual(await toDo('Kaa'), []);
    await invite();
    assert.deepEqual(await toDo('Kaa'), offered);
    db.prepare('UPDATE task_turns SET from_day = ?, to_day = ?').run(day(-1), day(-1));
    assert.deepEqual(await toDo('Kaa'), []);
    db.prepare('UPDATE task_turns SET from_day = ?, to_day = ?').run('2099-01-05', '2099-01-05');
    const { offer } = (await as('Baloo', 'GET', '/api/tasks')).data.turns[0];
    await as('Kaa', 'POST', `/api/tasks/offers/${offer}`, { sectionId: sections.eclaireurs, turnId: null });
    assert.deepEqual([await toDo('Kaa'), await toDo('Bagheera')], [[], []]);
  });

  test('one still to do stays in the list, however many came since', async () => {
    const { app, as, plan, list, toDo, sections } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-04T18:00');
    const { id } = (await as('Akela', 'POST', '/api/rooms', { name: 'Grande salle', needsApproval: false, color: 11 })).data;
    for (let i = 0; i < 200; i++) {
      const day = new Date(Date.UTC(2099, 1, 1 + i)).toISOString().slice(0, 10);
      await as('Kaa', 'POST', `/api/rooms/${id}/bookings`, { sectionId: sections.eclaireurs, title: 'Réunion', startsAt: `${day}T14:00`, endsAt: `${day}T16:00` });
    }
    assert.deepEqual(await toDo('Baloo'), ['Demain : Poubelles']);
    assert.equal((await list('Baloo')).length, 201);
  });

  test('whoever no longer leads a section has nothing of it to do', async () => {
    const { db, app, plan, toDo } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-04T18:00');
    assert.deepEqual(await toDo('Baloo'), ['Demain : Poubelles']);
    db.prepare(`DELETE FROM memberships WHERE person_id = (SELECT p.id FROM people p JOIN users u ON u.id = p.user_id WHERE u.name = 'Baloo')`).run();
    assert.deepEqual(await toDo('Baloo'), []);
  });
});

describe('The settings of the notifications, in Mon compte', () => {
  test('every type is on at first; turned off, it no longer reaches the devices, and stays in the app; turned on again, it does', async () => {
    const { app, plan, phones, list, types, turn, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    assert.ok((await types('Baloo')).every((t) => t.on));
    assert.equal((await turn('Baloo', 'turn_reminder', false)).status, 200);
    assert.equal((await types('Baloo')).find((t) => t.id === 'turn_reminder').on, false);
    assert.equal((await types('Raksha')).find((t) => t.id === 'turn_reminder').on, true);
    const reminders = (name) => phones[name].received().filter((n) => n.title.includes('Poubelles')).length;
    await wait(20);
    reminders('Baloo');
    reminders('Raksha');

    await app.remind('2099-01-04T18:00');
    assert.deepEqual([reminders('Baloo'), reminders('Raksha')], [0, 1]);
    assert.equal((await list('Baloo'))[0].title, 'Demain : Poubelles');
    await turn('Baloo', 'turn_reminder', true);
    await app.remind('2099-01-05T08:00');
    assert.deepEqual([reminders('Baloo'), reminders('Raksha')], [1, 1]);
  });

  test('Mon compte lists to each the types that concern them: a cub has none of an animateur’s, and the unit staff and the administrators alone approve bookings', async () => {
    const { types } = await start();
    const ids = async (name) => (await types(name)).map((t) => t.id);
    assert.deepEqual([(await ids('Baloo')).includes('turn_reminder'), (await ids('Mowgli')).includes('turn_reminder')], [true, false]);
    const approve = [];
    for (const name of ['Baloo', 'Mowgli', 'Hathi', 'Akela']) if ((await ids(name)).includes('booking_request')) approve.push(name);
    assert.deepEqual(approve, ['Hathi', 'Akela']);
  });

  test('a type that does not exist, or a setting that is neither on nor off, is refused', async () => {
    const { turn } = await start();
    assert.equal((await turn('Baloo', 'nothing', false)).status, 404);
    assert.equal((await turn('Baloo', 'toString', false)).status, 404);
    assert.deepEqual((await turn('Baloo', 'turn_reminder', 'no')).data, { error: 'invalid', field: 'on' });
  });

  test('an administrator signed in as a member reads their notifications, and neither marks them read, puts them away nor changes their settings', async () => {
    const { app, db, call, admin, plan, unread } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-05T08:00');
    const { id } = db.prepare(`SELECT id FROM users WHERE name = 'Baloo'`).get();
    const { token } = (await call(`/api/admin/users/${id}/impersonate`, { method: 'POST', token: admin })).data;
    const { notifications } = (await call('/api/notifications', { token })).data;
    assert.equal(notifications[0].title, 'Aujourd’hui : Poubelles');
    for (const [method, path, body] of [
      ['POST', '/api/notifications/read', { upTo: notifications[0].id }],
      ['POST', '/api/notifications/dismissed', { ids: [notifications[0].id], dismissed: true }],
      ['PATCH', '/api/notifications/types/turn_reminder', { on: false }],
    ]) {
      assert.deepEqual((await call(path, { method, token, body })).data, { error: 'impersonated' });
    }
    assert.ok((await unread('Baloo')) > 0);
  });
});

describe('The notifications of the rooms', () => {
  async function withRoom({ needsApproval = true } = {}) {
    const unit = await start();
    const { as, sections, told } = unit;
    const { id: roomId } = (await as('Akela', 'POST', '/api/rooms', { name: 'Grande salle', needsApproval, color: 11 })).data;
    const book = async (name, branch, startsAt, endsAt) => (await as(name, 'POST', `/api/rooms/${roomId}/bookings`, { sectionId: sections[branch], title: 'Réunion', startsAt, endsAt })).data;
    await told();
    return { ...unit, roomId, book };
  }
  const HOURS = ['2099-01-05T14:00', '2099-01-05T16:00'];

  test('a room to approve is asked of the unit staff and the administrators; once one of them answers, the others have it to read no more, and the section is told', async () => {
    const { as, book, told, unread, toDo } = await withRoom();
    const { id } = await book('Baloo', 'louveteaux', ...HOURS);
    assert.deepEqual([await toDo('Hathi'), await toDo('Akela'), await toDo('Baloo')], [['À approuver : Grande salle'], ['À approuver : Grande salle'], []]);
    const asked = 'À approuver : Grande salle | MEUTE FLEUR ROUGE demande ce local pour « Réunion », le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Hathi: ${asked}`, `Bagheera: ${asked}`, `Akela: ${asked}`]);
    await as('Hathi', 'POST', `/api/rooms/bookings/${id}/decision`, { accept: true });
    // The other of the unit staff has the room taken by another section to read, no longer the request.
    assert.deepEqual([await unread('Hathi'), await unread('Bagheera'), await unread('Akela')], [0, 1, 0]);
    assert.deepEqual([await toDo('Hathi'), await toDo('Bagheera'), await toDo('Akela')], [[], [], []]);
    const answer = 'Réservation acceptée : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 14:00 à 16:00. | /rooms';
    const taken = 'Local réservé : Grande salle | MEUTE FLEUR ROUGE, pour « Réunion », le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Baloo: ${answer}`, `Raksha: ${answer}`, `Kaa: ${taken}`, `Bagheera: ${taken}`]);
  });

  test('a refusal is told too, and a booking cancelled, but not to whoever cancels it; one confirmed at once is asked of no one', async () => {
    const { as, book, told } = await withRoom();
    const { id: refused } = await book('Baloo', 'louveteaux', ...HOURS);
    await told();
    await as('Hathi', 'POST', `/api/rooms/bookings/${refused}/decision`, { accept: false });
    assert.deepEqual((await told()).map((n) => n.split(' : ')[0]), ['Baloo: Réservation refusée', 'Raksha: Réservation refusée']);
    await as('Baloo', 'DELETE', `/api/rooms/bookings/${refused}`);
    assert.deepEqual(await told(), []);

    const { id: own } = await book('Hathi', 'staff', '2099-01-05T14:00', '2099-01-07T10:00');
    assert.deepEqual((await told()).map((n) => n.split(' : ')[0]), ['Baloo: Local réservé', 'Raksha: Local réservé', 'Kaa: Local réservé']);
    await as('Hathi', 'DELETE', `/api/rooms/bookings/${own}`);
    assert.deepEqual(await told(), ['Bagheera: Réservation annulée : Grande salle | « Réunion » (Staff d’unité), du 05/01/2099 à 14:00 au 07/01/2099 à 10:00. | /rooms']);
  });

  test('a room booked without approval is told to the animateurs of the other sections, not to its own; cancelled, they have it to read no more', async () => {
    const { as, book, told, unread } = await withRoom({ needsApproval: false });
    const { id } = await book('Baloo', 'louveteaux', ...HOURS);
    const taken = 'Local réservé : Grande salle | MEUTE FLEUR ROUGE, pour « Réunion », le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Kaa: ${taken}`, `Hathi: ${taken}`, `Bagheera: ${taken}`]);
    assert.equal(await unread('Kaa'), 1);
    await as('Baloo', 'DELETE', `/api/rooms/bookings/${id}`);
    assert.equal(await unread('Kaa'), 0);
  });

  test('what is told of a booking is to read until its hours are over: the answer to its section, then its reminder in place of it, and the room taken to the others; once it is cancelled, only that it is', async () => {
    const { app, db, as, book, list } = await withRoom();
    const read = async (name) => (await list(name)).map((n) => n.title);
    const { id } = await book('Baloo', 'louveteaux', ...HOURS);
    await as('Hathi', 'POST', `/api/rooms/bookings/${id}/decision`, { accept: true });
    assert.deepEqual([await read('Raksha'), await read('Kaa')], [['Réservation acceptée : Grande salle'], ['Local réservé : Grande salle']]);
    await app.remind('2099-01-04T18:00');
    assert.deepEqual(await read('Raksha'), ['Demain : Grande salle']);
    await as('Hathi', 'DELETE', `/api/rooms/bookings/${id}`);
    assert.deepEqual([await read('Raksha'), await read('Kaa')], [['Réservation annulée : Grande salle'], []]);

    const { id: refused } = await book('Baloo', 'louveteaux', '2099-01-06T14:00', '2099-01-06T16:00');
    await as('Hathi', 'POST', `/api/rooms/bookings/${refused}/decision`, { accept: false });
    const { id: taken } = await book('Kaa', 'eclaireurs', '2099-01-07T14:00', '2099-01-07T16:00');
    await as('Hathi', 'POST', `/api/rooms/bookings/${taken}/decision`, { accept: true });
    assert.deepEqual(await read('Raksha'), ['Local réservé : Grande salle', 'Réservation refusée : Grande salle', 'Réservation annulée : Grande salle']);
    // Time passes.
    db.prepare(`UPDATE bookings SET starts_at = '2020-01-05T14:00', ends_at = '2020-01-05T16:00'`).run();
    assert.deepEqual([await read('Raksha'), await read('Kaa')], [[], []]);
  });

  test('a section is reminded of its room the evening before, once, and never of one not confirmed or booked that evening', async () => {
    const { app, db, book, told } = await withRoom({ needsApproval: false });
    await book('Baloo', 'louveteaux', ...HOURS);
    await told();
    await app.remind('2099-01-04T17:55');
    assert.deepEqual(await told(), []);
    await app.remind('2099-01-04T18:00');
    await app.remind('2099-01-04T18:05');
    const said = 'Demain : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Baloo: ${said}`, `Raksha: ${said}`]);

    const { id: late } = await book('Kaa', 'eclaireurs', '2099-01-06T14:00', '2099-01-06T16:00');
    db.prepare('UPDATE bookings SET created_at = ? WHERE id = ?').run(Date.parse('2099-01-05T18:30:00Z'), late);
    const { id: asked } = await book('Kaa', 'eclaireurs', '2099-01-06T17:00', '2099-01-06T18:00');
    db.prepare(`UPDATE bookings SET status = 'pending' WHERE id = ?`).run(asked);
    await told();
    await app.remind('2099-01-05T20:00');
    assert.deepEqual(await told(), []);
  });

  test('the reminder of a room leaves the list of its section once the booking is cancelled or over; the cancellation it was told stays', async () => {
    const { app, db, as, book, list } = await withRoom({ needsApproval: false });
    const { id: over } = await book('Baloo', 'louveteaux', ...HOURS);
    const { id: cancelled } = await book('Baloo', 'louveteaux', '2099-01-05T17:00', '2099-01-05T18:00');
    await app.remind('2099-01-04T18:00');
    const read = async () => (await list('Raksha')).map((n) => `${n.title} | ${n.body}`);
    const morning = 'Demain : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 14:00 à 16:00.';
    const evening = 'Demain : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 17:00 à 18:00.';
    assert.deepEqual(await read(), [evening, morning]);
    await as('Baloo', 'DELETE', `/api/rooms/bookings/${cancelled}`);
    const answer = 'Réservation annulée : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 17:00 à 18:00.';
    assert.deepEqual(await read(), [answer, morning]);
    // Time passes.
    db.prepare(`UPDATE bookings SET starts_at = '2020-01-05T14:00', ends_at = '2020-01-05T16:00' WHERE id = ?`).run(over);
    await app.remind('2099-01-05T16:05');
    assert.deepEqual(await read(), [answer]);
  });
});

describe('The notifications of the tasks', () => {
  const day = (n) => new Date(Date.now() + n * 86_400_000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
  const fr = (iso) => iso.split('-').reverse().join('/');

  test('the sections of a task planned are told of their turns, all at once, and not whoever plans it', async () => {
    const { plan, sections, told, settled } = await start();
    await plan({ weekday: 1, fromDay: '2099-01-05', toDay: '2099-01-25', turnWeeks: 1, sectionIds: [sections.louveteaux, sections.staff] });
    await settled();
    const pack = 'Nouveaux tours : Poubelles | MEUTE FLEUR ROUGE en a 2, le premier le 05/01/2099. | /tasks';
    assert.deepEqual(await told(), [`Baloo: ${pack}`, `Raksha: ${pack}`, 'Bagheera: Nouveau tour : Poubelles | C’est le tour du SU, le 12/01/2099. | /tasks']);
  });

  test('a section is told when its turn is moved, given to another section or removed, and when the hours change; not when nothing changes for it', async () => {
    const { as, plan, sections, told, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    await told();
    const { turns: [turn], tasks: [task] } = (await as('Hathi', 'GET', '/api/tasks')).data;
    const days = { weekday: null, fromDay: '2099-01-06', toDay: '2099-01-07', skippedDays: [] };
    await as('Hathi', 'POST', `/api/tasks/turns/${turn.id}/days`, days);
    const one = async () => {
      await settled();
      return (await told()).filter((n) => !n.startsWith('Raksha'));
    };
    assert.deepEqual(await one(), ['Baloo: Tour déplacé : Poubelles | Le tour de la section MEUTE FLEUR ROUGE, prévu le 05/01/2099, est maintenant du 06/01/2099 au 07/01/2099. | /tasks']);
    await as('Hathi', 'POST', `/api/tasks/turns/${turn.id}/days`, days);
    assert.deepEqual(await one(), []);

    const change = (body) => as('Hathi', 'PATCH', `/api/tasks/${task.id}`, { name: 'Poubelles', description: null, fixedTaskId: null, startsAt: null, endsAt: null, ...body });
    await change({ name: 'Les poubelles' });
    assert.deepEqual(await one(), []);
    await change({ startsAt: '18:00', endsAt: '19:00' });
    assert.deepEqual(await one(), ['Baloo: Horaire changé : Poubelles | Cette tâche se fait maintenant de 18:00 à 19:00. Le prochain tour de la section MEUTE FLEUR ROUGE : du 06/01/2099 au 07/01/2099. | /tasks']);

    await as('Hathi', 'PATCH', `/api/tasks/turns/${turn.id}`, { sectionId: sections.eclaireurs });
    assert.deepEqual(await one(), [
      'Baloo: Tour confié à une autre section : Poubelles | Le tour de la section MEUTE FLEUR ROUGE, du 06/01/2099 au 07/01/2099, est maintenant celui de la section LA TROUPE RANGERS. | /tasks',
      'Kaa: Nouveau tour : Poubelles | C’est le tour de la section LA TROUPE RANGERS, du 06/01/2099 au 07/01/2099. | /tasks',
    ]);
    await as('Hathi', 'DELETE', `/api/tasks/turns/${turn.id}`);
    assert.deepEqual(await one(), ['Kaa: Tour supprimé : Poubelles | Le tour de la section LA TROUPE RANGERS, du 06/01/2099 au 07/01/2099, n’est plus à faire. | /tasks']);
  });

  test('the turn is « du SU » for the unit staff and « de la Route » for the Route, whatever their sections are named', async () => {
    const { app, as, plan, sections, told, settled } = await start();
    await as('Akela', 'PATCH', `/api/admin/sections/${sections.staff}`, { name: 'SU', branch: 'staff' });
    const route = (await as('Akela', 'POST', '/api/admin/sections', { name: 'ROUTE', branch: 'route' })).data;
    await plan({ ...NEW_YEAR, sectionIds: [sections.staff] });
    await settled();
    await told();
    await app.remind('2099-01-04T18:00');
    const eve = 'Demain : Poubelles | C’est le tour du SU. | /tasks';
    assert.deepEqual(await told(), [`Hathi: ${eve}`, `Bagheera: ${eve}`]);

    const [turn] = (await as('Hathi', 'GET', '/api/tasks')).data.turns;
    await as('Hathi', 'PATCH', `/api/tasks/turns/${turn.id}`, { sectionId: route.id });
    await settled();
    assert.deepEqual(await told(), ['Bagheera: Tour confié à une autre section : Poubelles | Le tour du SU, le 05/01/2099, est maintenant celui de la Route. | /tasks']);
  });

  test('a task to do once is told to each section it is given to', async () => {
    const { plan, sections, told, settled } = await start();
    await plan({ ...NEW_YEAR, sectionIds: [sections.louveteaux, sections.eclaireurs] });
    await settled();
    const of = (section) => `Nouveau tour : Poubelles | C’est le tour de la section ${section}, le 05/01/2099. | /tasks`;
    assert.deepEqual(await told(), [`Baloo: ${of('MEUTE FLEUR ROUGE')}`, `Raksha: ${of('MEUTE FLEUR ROUGE')}`, `Kaa: ${of('LA TROUPE RANGERS')}`]);
  });

  test('what the unit staff corrects is told half an hour after the last change of the task, once, as it is by then', async () => {
    const { app, as, db, plan, sections, told } = await start();
    const later = async (minutes) => {
      db.prepare('UPDATE turn_changes SET changed_at = changed_at - ?').run(minutes * 60_000);
      await app.remind();
      return (await told()).filter((n) => !n.startsWith('Raksha'));
    };
    await plan({ weekday: 1, fromDay: '2099-01-05', toDay: '2099-01-12', turnWeeks: 1, sectionIds: [sections.louveteaux, sections.eclaireurs] });
    assert.deepEqual([await told(), await later(20)], [[], []]);
    const [first, second] = (await as('Hathi', 'GET', '/api/tasks')).data.turns;
    await as('Hathi', 'POST', `/api/tasks/turns/${first.id}/days`, { weekday: null, fromDay: '2099-01-06', toDay: '2099-01-06', skippedDays: [] });
    // The other turn of the task waits for the correction too.
    assert.deepEqual(await later(20), []);
    assert.deepEqual(await later(10), [
      'Baloo: Nouveau tour : Poubelles | C’est le tour de la section MEUTE FLEUR ROUGE, le 06/01/2099. | /tasks',
      'Kaa: Nouveau tour : Poubelles | C’est le tour de la section LA TROUPE RANGERS, le 12/01/2099. | /tasks',
    ]);
    assert.deepEqual(await later(60), []);

    // Given by mistake, then back: nothing changed for either section.
    const give = (id, branch) => as('Hathi', 'PATCH', `/api/tasks/turns/${id}`, { sectionId: sections[branch] });
    await give(first.id, 'eclaireurs');
    await give(first.id, 'louveteaux');
    assert.deepEqual(await later(30), []);

    // Given, then moved, then removed: its section alone had it, on the day it knew.
    await give(second.id, 'louveteaux');
    await as('Hathi', 'POST', `/api/tasks/turns/${second.id}/days`, { weekday: null, fromDay: '2099-01-13', toDay: '2099-01-13', skippedDays: [] });
    await as('Hathi', 'DELETE', `/api/tasks/turns/${second.id}`);
    assert.deepEqual(await later(30), ['Kaa: Tour supprimé : Poubelles | Le tour de la section LA TROUPE RANGERS, le 12/01/2099, n’est plus à faire. | /tasks']);
  });

  test('a task planned then removed within the half hour is told to no one', async () => {
    const { as, plan, told, settled } = await start();
    const { id } = (await plan(NEW_YEAR)).data;
    await as('Hathi', 'DELETE', `/api/tasks/${id}`);
    await settled();
    assert.deepEqual(await told(), []);
  });

  test('a turn of today just planned is told with its reminder after the half hour, not by the reminder before it', async () => {
    const { app, db, plan, told } = await start();
    await plan({ fromDay: day(0), toDay: day(0) });
    // This very morning, for the change to be of less than half an hour ago whatever the time.
    db.prepare('UPDATE turn_changes SET changed_at = ?').run(Date.parse(`${day(0)}T23:00:00Z`));
    await app.remind(`${day(0)}T09:00`);
    assert.deepEqual(await told(), []);
    db.prepare('UPDATE turn_changes SET changed_at = ?').run(Date.parse(`${day(0)}T00:00:00Z`));
    await app.remind(`${day(0)}T09:00`);
    assert.deepEqual((await told()).filter((n) => n.startsWith('Baloo')).map((n) => n.split(' | ')[0]), ['Baloo: Nouveau tour : Poubelles', 'Baloo: Aujourd’hui : Poubelles']);
  });

  test('a turn just given to a section, which another takes over at once: each is told of it before the exchange', async () => {
    const { db, as, plan, sections, list, told, settled, phones } = await start();
    await plan(NEW_YEAR);
    await settled();
    await told();
    const [{ id }] = (await as('Hathi', 'GET', '/api/tasks')).data.turns;
    await as('Hathi', 'PATCH', `/api/tasks/turns/${id}`, { sectionId: sections.eclaireurs });
    const { offer } = (await as('Kaa', 'POST', `/api/tasks/turns/${id}/offer`)).data;
    await wait(20);
    phones.Kaa.received();
    await as('Bagheera', 'POST', `/api/tasks/offers/${offer}`, { sectionId: sections.staff, turnId: null });
    await wait(20);
    assert.deepEqual(phones.Kaa.received().map((n) => n.title), ['Nouveau tour : Poubelles', 'Échange accepté : Poubelles']);
    // The turn Kaa's section was given is no longer its own: its list only has the exchange.
    const titles = (await told()).map((n) => n.split(' | ')[0]);
    const given = 'Tour confié à une autre section : Poubelles';
    assert.deepEqual(titles, [`Baloo: ${given}`, `Raksha: ${given}`, 'Kaa: Échange accepté : Poubelles', 'Hathi: Nouveau tour : Poubelles']);
    await settled();
    assert.deepEqual(await told(), []);
    // Time passes: none of it is to read once the day of the turn is over.
    db.prepare(`UPDATE task_turns SET from_day = '2020-01-05', to_day = '2020-01-05'`).run();
    for (const name of ['Baloo', 'Kaa', 'Hathi']) assert.deepEqual(await list(name), [], name);
  });

  test('what was told of a turn is to read until the turn is over: once it is moved, only where it is now; once removed, only that it is, until its days', async () => {
    const { db, as, plan, list, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    const titles = async () => (await list('Baloo')).map((n) => n.title);
    assert.deepEqual(await titles(), ['Nouveau tour : Poubelles']);
    const { turns: [turn] } = (await as('Hathi', 'GET', '/api/tasks')).data;
    await as('Hathi', 'POST', `/api/tasks/turns/${turn.id}/days`, { weekday: null, fromDay: '2099-01-06', toDay: '2099-01-07', skippedDays: [] });
    await settled();
    assert.deepEqual(await titles(), ['Tour déplacé : Poubelles']);
    await as('Hathi', 'DELETE', `/api/tasks/turns/${turn.id}`);
    await settled();
    assert.deepEqual(await titles(), ['Tour supprimé : Poubelles']);
    // Time passes.
    db.prepare(`UPDATE task_turns SET from_day = '2020-01-06', to_day = '2020-01-07'`).run();
    assert.deepEqual(await titles(), []);
  });

  test('a turn offered to other sections: their animateurs are told, the first to accept takes it, the others have it to read no more, and its section reads who accepted', async () => {
    const { as, plan, sections, told, unread, settled } = await start();
    await plan(NEW_YEAR);
    await settled();
    await told();
    const page = (await as('Baloo', 'GET', '/api/tasks')).data;
    const turn = page.turns[0];
    assert.deepEqual(page.invitable.map((s) => s.id).sort(), [sections.louveteaux, sections.eclaireurs, sections.staff].sort());
    assert.equal((await as('Baloo', 'POST', `/api/tasks/turns/${turn.id}/invite`, { sectionIds: [sections.eclaireurs, sections.staff] })).status, 200);
    const { offer } = (await as('Baloo', 'GET', '/api/tasks')).data.turns[0];
    const said = `Tour proposé : Poubelles | MEUTE FLEUR ROUGE propose son tour à ta section, le 05/01/2099. La première section qui l’accepte le reprend. | /tasks/offers/${offer}`;
    assert.deepEqual(await told(), [`Kaa: ${said}`, `Hathi: ${said}`, `Bagheera: ${said}`]);
    assert.equal(await unread('Bagheera'), 1);

    await as('Kaa', 'POST', `/api/tasks/offers/${offer}`, { sectionId: sections.eclaireurs, turnId: null });
    assert.equal(await unread('Bagheera'), 0);
    const { name } = (await as('Kaa', 'GET', '/api/me')).data.user;
    const taken = `LA TROUPE RANGERS reprend le tour de la section MEUTE FLEUR ROUGE, le 05/01/2099 (accepté par ${name}). | /tasks`;
    assert.deepEqual(await told(), [`Baloo: Échange accepté : Poubelles | ${taken}`, `Raksha: Échange accepté : Poubelles | ${taken}`]);
  });

  test('an offer withdrawn is to read no more; only the turn’s own section offers it, to others than itself', async () => {
    const { as, plan, sections, unread } = await start();
    await plan(NEW_YEAR);
    const { id } = (await as('Baloo', 'GET', '/api/tasks')).data.turns[0];
    const invite = (name, sectionIds) => as(name, 'POST', `/api/tasks/turns/${id}/invite`, { sectionIds });
    assert.equal((await invite('Kaa', [sections.staff])).status, 403);
    for (const wrong of [[], [sections.louveteaux], [9999], null]) assert.deepEqual((await invite('Baloo', wrong)).status, 400);
    await invite('Baloo', [sections.eclaireurs]);
    assert.equal(await unread('Kaa'), 1);
    await as('Baloo', 'DELETE', `/api/tasks/turns/${id}/offer`);
    assert.equal(await unread('Kaa'), 0);
  });

  test('a turn no one ticked is told to its section the day after, to the unit staff three days after, once each, and never once ticked', async () => {
    const { app, as, plan, told, unread, readAll, settled } = await start();
    await plan({ fromDay: day(0), toDay: day(0) });
    await settled();
    await told();
    for (const name of ['Baloo', 'Raksha']) await readAll(name);
    await app.remind(`${day(1)}T07:55`);
    assert.deepEqual(await told(), []);
    await app.remind(`${day(1)}T08:00`);
    await app.remind(`${day(2)}T08:00`);
    const late = `En retard : Poubelles | Le tour de la section MEUTE FLEUR ROUGE, le ${fr(day(0))}, n’est pas coché. S’il est fait, coche « Fait ». | /tasks`;
    assert.deepEqual(await told(), [`Baloo: ${late}`, `Raksha: ${late}`]);
    await app.remind(`${day(3)}T08:00`);
    await app.remind(`${day(4)}T08:00`);
    const still = `En retard : Poubelles | Le tour de la section MEUTE FLEUR ROUGE, le ${fr(day(0))}, n’est toujours pas coché. | /tasks`;
    assert.deepEqual(await told(), [`Hathi: ${still}`, `Bagheera: ${still}`]);
    await as('Baloo', 'POST', `/api/tasks/turns/${(await as('Baloo', 'GET', '/api/tasks')).data.turns[0].id}/done`, { doneOn: day(0) });
    assert.deepEqual([await unread('Raksha'), await unread('Hathi')], [0, 0]);

    await plan({ fromDay: day(0), toDay: day(0) });
    await settled();
    await told();
    const other = (await as('Baloo', 'GET', '/api/tasks')).data.turns.find((t) => t.doneOn === null);
    await as('Baloo', 'POST', `/api/tasks/turns/${other.id}/done`, { doneOn: day(0) });
    await app.remind(`${day(1)}T08:00`);
    assert.deepEqual(await told(), []);
  });

  test('the turn of a section deleted is no longer late for the unit staff, whatever is planned after it', async () => {
    const { db, app, as, plan, sections, toDo, settled } = await start();
    await plan({ fromDay: day(0), toDay: day(0), sectionIds: [sections.eclaireurs] });
    await settled();
    await app.remind(`${day(3)}T08:00`);
    assert.deepEqual(await toDo('Hathi'), ['En retard : Poubelles']);
    const [{ id }] = (await as('Hathi', 'GET', '/api/tasks')).data.turns;
    // Time passes: a section with a turn of today is kept.
    db.prepare(`UPDATE task_turns SET from_day = '2020-01-05', to_day = '2020-01-05'`).run();
    assert.equal((await as('Akela', 'DELETE', `/api/admin/sections/${sections.eclaireurs}`)).status, 200);
    assert.deepEqual(await toDo('Hathi'), []);
    // The next turn has the id the section's leaves.
    await plan(NEW_YEAR);
    assert.equal((await as('Hathi', 'GET', '/api/tasks')).data.turns[0].id, id);
    assert.deepEqual(await toDo('Hathi'), []);
  });

  test('a turn over for more than a week is told to no one: those never ticked before are not all told at once', async () => {
    const { app, plan, told, settled } = await start();
    await plan({ fromDay: day(0), toDay: day(0) });
    await settled();
    await told();
    await app.remind(`${day(8)}T08:00`);
    assert.deepEqual(await told(), []);
  });
});

describe('The notifications of the money', () => {
  const day = (n) => new Date(Date.now() + n * 86_400_000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
  const IBAN = 'BE68539007547034';

  /** The meute, Baloo its treasurer, with its account, an activity, and what its treasurer enters as the app sends it. */
  async function withBooks() {
    const unit = await start();
    const { as, sections, year, designate, people, told, app } = unit;
    await designate('louveteaux', 'Baloo');
    await designate('staff', 'Hathi');
    const section = `/api/compta/sections/${sections.louveteaux}`;
    const account = (await as('Hathi', 'POST', `${section}/bank-accounts`, { name: 'Compte courant', holder: 'Meute', iban: IBAN, openingBalance: 0 })).data;
    const activity = (await as('Baloo', 'POST', `${section}/activities`, { yearId: year.id, name: 'Camp' })).data;
    const personOf = async (branch, firstName) => (await people(branch)).find((p) => p.firstName === firstName).id;
    const party = async (kind, name, personId = null) => (await as('Baloo', 'POST', '/api/compta/counterparties', { kind, personId, name, email: null, iban: null })).data;
    const enter = async (kind, amount, description, counterparty, cells = {}) =>
      (await as('Baloo', 'POST', `${section}/entries`, { kind, date: '2026-11-02', amount, activityId: activity.id, categories: [{ categoryId: null, amount }], description, counterpartyId: counterparty.id, repaidOn: null, bankAccountId: null, ...cells })).data;
    const repaid = (entry, repaidOn) => as('Baloo', 'PATCH', `/api/compta/entries/${entry.id}/repaid`, { repaidOn });
    const at = async (now) => {
      await app.remind(now);
      return told();
    };
    const raksha = await personOf('louveteaux', 'Raksha');
    return { ...unit, section, account, activity, party, enter, repaid, at, raksha };
  }

  test('a member is told what they owe a section the day after it is entered, then every two weeks until they pay it; the amount stays off their locked screen', async () => {
    const { enter, party, repaid, at, raksha, phones, toDo } = await withBooks();
    const entry = await enter('income', 3500, 'Week-end', await party('income', 'Raksha Louve', raksha));
    assert.deepEqual(await at(`${day(0)}T09:00`), []);
    assert.deepEqual(await at(`${day(1)}T07:55`), []);
    phones.Raksha.received();
    const said = 'Raksha: Tu dois de l’argent à MEUTE FLEUR ROUGE | Il te reste 35,00 € à payer. Le détail et le QR code de paiement sont ici. | /account/debts';
    assert.deepEqual(await at(`${day(1)}T08:00`), [said]);
    assert.deepEqual(phones.Raksha.received(), [{ title: 'Tu dois de l’argent à MEUTE FLEUR ROUGE', body: 'Le détail et le QR code de paiement sont dans 99e Admin.', url: '/account/debts' }]);
    assert.deepEqual(await at(`${day(14)}T08:00`), []);
    assert.deepEqual(await at(`${day(15)}T08:00`), [said]);
    assert.deepEqual(await toDo('Raksha'), ['Tu dois de l’argent à MEUTE FLEUR ROUGE']);
    await repaid(entry, '2026-11-20');
    assert.deepEqual(await toDo('Raksha'), []);
    assert.deepEqual(await at(`${day(29)}T08:00`), []);
  });

  test('a sum entered since is told the next day; what the section owes them makes up for it', async () => {
    const { db, enter, party, at, raksha } = await withBooks();
    const debtor = await party('income', 'Raksha Louve', raksha);
    await enter('income', 3500, 'Week-end', debtor);
    assert.equal((await at(`${day(1)}T08:00`)).length, 1);
    const later = await enter('income', 1000, 'Tee-shirt', debtor);
    db.prepare('UPDATE entries SET created_at = ? WHERE id = ?').run(Date.now() + 2 * 86_400_000, later.id);
    assert.deepEqual(await at(`${day(2)}T08:00`), []);
    assert.match((await at(`${day(3)}T08:00`))[0], /45,00 €/);
    await enter('expense', 4500, 'Bois', await party('expense', 'Raksha Louve', raksha));
    assert.deepEqual(await at(`${day(30)}T08:00`), []);
  });

  test('« Ce que je dois »: each section with what it is owed and owes over the years, the balance and the QR code that pays it; another’s is never shown', async () => {
    const { as, enter, party, raksha } = await withBooks();
    await enter('income', 3500, 'Week-end', await party('income', 'Raksha Louve', raksha));
    await enter('expense', 1000, 'Bois', await party('expense', 'Raksha Louve', raksha));
    const [mine, ...others] = (await as('Raksha', 'GET', '/api/me/debts')).data.sections;
    assert.deepEqual(others, []);
    assert.equal(mine.section.name, 'MEUTE FLEUR ROUGE');
    assert.deepEqual([mine.due, mine.owed, mine.balance, mine.account], [
      [{ date: '2026-11-02', amount: 3500, description: 'Week-end', activity: 'Camp' }],
      [{ date: '2026-11-02', amount: 1000, description: 'Bois', activity: 'Camp' }],
      2500,
      { holder: 'Meute', iban: IBAN },
    ]);
    assert.deepEqual(mine.qr.split('\n').slice(5), ['Meute', IBAN, 'EUR25.00', '', '', 'Raksha Louve']);
    assert.deepEqual((await as('Kaa', 'GET', '/api/me/debts')).data.sections, []);
    assert.deepEqual((await as('Akela', 'GET', '/api/me/debts')).data.sections, []);
  });

  test('a member is told once the expense they advanced is repaid, by hand or matched with the bank’s line, several at once in one, and no longer once it is not; not of its day corrected', async () => {
    const { as, account, enter, party, repaid, told, list, raksha } = await withBooks();
    const creditor = await party('expense', 'Raksha Louve', raksha);
    const [wood, rope, food] = [await enter('expense', 1000, 'Bois', creditor), await enter('expense', 2000, 'Corde', creditor), await enter('expense', 500, 'Pain', creditor)];
    await told();
    await repaid(food, '2026-11-20');
    assert.deepEqual(await told(), ['Raksha: MEUTE FLEUR ROUGE t’a remboursé | 5,00 € pour « Pain ». | /account/debts']);
    await repaid(food, '2026-11-21');
    assert.equal((await list('Raksha')).length, 1);
    await repaid(food, null);
    assert.deepEqual([await told(), await list('Raksha')], [[], []]);

    const path = `/api/compta/bank-accounts/${account.id}`;
    await as('Baloo', 'POST', `${path}/lines`, {
      iban: IBAN,
      lines: [{ reference: 'C6H13AG0AT00021B', date: '2026-11-22', amount: -3000, label: 'Virement', counterpartyName: null, counterpartyIban: null, communication: null }],
    });
    const { lines } = (await as('Baloo', 'GET', `${path}/years/1/lines`)).data;
    const matched = await as('Baloo', 'POST', `${path}/matches`, { matches: [{ lineId: lines[0].id, entryIds: [wood.id, rope.id], transferIds: [], ignored: false }] });
    assert.equal(matched.status, 200);
    assert.deepEqual(await told(), ['Raksha: MEUTE FLEUR ROUGE t’a remboursé | 30,00 € pour « Bois », « Corde ». | /account/debts']);
  });

  test('a section’s treasurers are told of an invoice three days before it is due and once it is over, once each, and no one else', async () => {
    const { sections, year, enter, party, repaid, at, toDo } = await withBooks();
    const bakery = await party('expense', 'Boulangerie');
    const bread = await enter('expense', 4000, 'Pain', bakery, { dueOn: '2099-02-10' });
    const cakes = await enter('expense', 4000, 'Gâteaux', bakery, { dueOn: '2099-02-11' });
    const url = `/compta/sections/${sections.louveteaux}/years/${year.id}`;
    assert.deepEqual(await at('2099-02-06T09:00'), []);
    assert.deepEqual(await at('2099-02-07T09:00'), [`Baloo: Facture à payer | MEUTE FLEUR ROUGE : Boulangerie, pour le 10/02/2099. | ${url}`]);
    await repaid(bread, '2026-11-20');
    assert.deepEqual((await at('2099-02-08T09:00')).length, 1);
    assert.deepEqual(await at('2099-02-11T09:00'), []);
    assert.deepEqual(await at('2099-02-12T09:00'), [`Baloo: Facture en retard | MEUTE FLEUR ROUGE : Boulangerie, pour le 11/02/2099. | ${url}`]);
    assert.deepEqual(await at('2099-02-13T09:00'), []);
    assert.deepEqual(await toDo('Baloo'), ['Facture en retard']);
    await repaid(cakes, '2026-11-20');
    assert.deepEqual(await toDo('Baloo'), []);

    for (const supplier of ['Colruyt', 'Delhaize', 'Aldi', 'Lidl', 'Spar']) await enter('expense', 4000, 'Courses', await party('expense', supplier), { dueOn: '2099-03-01' });
    assert.deepEqual(await at('2099-03-01T09:00'), [`Baloo: 5 factures à payer | MEUTE FLEUR ROUGE : Colruyt, pour le 01/03/2099 ; Delhaize, pour le 01/03/2099 ; Aldi, pour le 01/03/2099 et 2 autres. | ${url}`]);
    assert.deepEqual(await toDo('Baloo'), ['5 factures à payer']);
  });

  test('an invoice deleted is no longer to pay, whatever is entered after it', async () => {
    const { as, enter, party, at, toDo } = await withBooks();
    const bakery = await party('expense', 'Boulangerie');
    const bread = await enter('expense', 4000, 'Pain', bakery, { dueOn: '2099-02-10' });
    await at('2099-02-07T09:00');
    assert.deepEqual(await toDo('Baloo'), ['Facture à payer']);
    await as('Baloo', 'DELETE', `/api/compta/entries/${bread.id}`);
    assert.deepEqual(await toDo('Baloo'), []);
    // The next entry has the id the invoice leaves.
    const wood = await enter('expense', 1000, 'Bois', bakery);
    assert.equal(wood.id, bread.id);
    assert.deepEqual(await toDo('Baloo'), []);
  });

  test('on Mondays, a section’s treasurers are told of its sales, paid or on credit, still to validate; once they all are, the list no longer says so', async () => {
    const { as, sections, activity, at, toDo, list: notificationsOf, unread } = await withBooks();
    const shop = `/api/sales/sections/${sections.louveteaux}`;
    const list = (await as('Raksha', 'POST', `${shop}/lists`, { name: 'Bar', onSale: true })).data;
    const article = (await as('Raksha', 'POST', `${shop}/articles`, { listIds: [list.id], name: 'Gaufres', price: 350, activityId: null, categoryId: null, onSale: true })).data;
    const sale = (await as('Raksha', 'POST', `${shop}/sales`, { date: '2026-12-12', lines: [{ articleId: article.id, quantity: 1 }] })).data;
    assert.ok(sale.id);
    assert.deepEqual(await at('2099-01-05T09:00'), []);
    await as('Raksha', 'POST', `/api/sales/${sale.id}/paid`, { cash: true });
    const said = `Baloo: Une vente à valider | MEUTE FLEUR ROUGE : elle n’est pas encore dans la Compta. | /sales/sections/${sections.louveteaux}`;
    assert.deepEqual(await at('2099-01-06T09:00'), []);
    assert.deepEqual(await at('2099-01-12T09:00'), [said]);
    assert.deepEqual(await at('2099-01-12T10:00'), []);
    assert.deepEqual(await at('2099-01-19T09:00'), [said]);
    assert.deepEqual(await toDo('Baloo'), ['Une vente à valider']);
    const { status } = await as('Baloo', 'POST', `${shop}/validate`, { lines: [{ id: sale.lines[0].id, activityId: activity.id, categoryId: null }] });
    assert.equal(status, 200);
    assert.deepEqual([await notificationsOf('Baloo'), await unread('Baloo')], [[], 0]);

    const { members } = (await as('Raksha', 'GET', shop)).data;
    const onCredit = (await as('Raksha', 'POST', `${shop}/sales`, { date: '2026-12-12', lines: [{ articleId: article.id, quantity: 1 }] })).data;
    await as('Raksha', 'POST', `/api/sales/${onCredit.id}/credit`, { personId: members[0].id });
    assert.deepEqual(await at('2099-01-26T09:00'), [said]);
  });
});

describe('The notifications of the administrators', () => {
  const day = (n) => new Date(Date.now() + n * 86_400_000).toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });

  async function withDrive() {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' }, 'code-2': { email: 'unite@gmail.com', refreshToken: 'lasting-2' } });
    const unit = await start({ ...googleConfig(google), backupKey: crypto.randomBytes(32) });
    const link = (code) => unit.as('Akela', 'POST', '/api/admin/drive', { code });
    assert.equal((await link('code-1')).status, 200);
    await unit.told();
    const at = async (n) => {
      await unit.app.remind(`${day(n)}T09:00`);
      return unit.told();
    };
    return { ...unit, google, link, at };
  }

  test('they are told once an invited person made their account, and whose it is, until it is deleted; one linked to no member is told while it is so; the first account of the server is told to no one', async () => {
    const { as, call, admin, list, told, people } = await start();
    const titles = async () => (await list('Akela')).map((n) => n.title);
    // The accounts of the unit were each told as linked to no member, and linked since.
    assert.deepEqual(await titles(), []);
    const register = async (name, personId = null) => {
      const { data } = await call('/api/admin/invites', { method: 'POST', token: admin, body: personId === null ? {} : { personId } });
      return (await call('/api/auth/register', { method: 'POST', body: { email: `${name}@example.be`, name, password: 'correct horse', inviteCode: data.code } })).data.user.id;
    };
    const link = (personId, userId) => as('Akela', 'PATCH', `/api/admin/people/${personId}`, { userId });
    const chil = await register('Chil');
    assert.deepEqual(await told(), [`Akela: Nouveau compte : Chil | Ce compte n’est lié à aucun membre : lie-le depuis sa page. | /admin/users/${chil}`]);
    const raksha = (await people('louveteaux')).find((p) => p.firstName === 'Raksha');
    // Chil's account takes Raksha's member: Raksha's own is linked to none again.
    await link(raksha.id, chil);
    assert.deepEqual(await titles(), ['Nouveau compte : Raksha']);
    await link(raksha.id, null);
    assert.deepEqual(await titles(), ['Nouveau compte : Chil', 'Nouveau compte : Raksha']);
    await as('Akela', 'DELETE', `/api/admin/users/${chil}`);
    await as('Akela', 'DELETE', `/api/admin/users/${raksha.user.id}`);
    assert.deepEqual(await titles(), []);

    const mang = await register('Mang', raksha.id);
    assert.deepEqual((await list('Akela')).map((n) => `${n.title} | ${n.body} | ${n.url}`), [`Nouveau compte : Mang | Ce compte est lié à Raksha Louve. | /admin/users/${mang}`]);
    await link(raksha.id, null);
    assert.deepEqual(await titles(), ['Nouveau compte : Mang']);
    await as('Akela', 'DELETE', `/api/admin/users/${mang}`);
    assert.deepEqual(await titles(), []);
  });

  test('the database not copied to the Drive for two days is told, then every week; a copy made is told no more', async () => {
    const { app, at, toDo } = await withDrive();
    assert.deepEqual(await at(1), []);
    const said = await at(2);
    assert.equal(said.length, 1);
    assert.match(said[0], /^Akela: La sauvegarde ne se fait plus \| Google Drive est lié depuis le .*aucune copie/);
    assert.deepEqual(await at(3), []);
    assert.equal((await at(9)).length, 1);
    assert.deepEqual(await toDo('Akela'), ['La sauvegarde ne se fait plus']);
    await app.backUp(new Date(Date.now() + 9 * 86_400_000));
    assert.deepEqual(await toDo('Akela'), []);
    assert.deepEqual(await at(10), []);
    assert.match((await at(11))[0], /La dernière copie de la base de données date du/);
  });

  test('a Google account that no longer gives access is told after two days, in place of the backups it stops, until it is linked again', async () => {
    const { google, link, at, toDo } = await withDrive();
    google.revoked.push('lasting-1');
    assert.deepEqual(await at(0), []);
    assert.deepEqual(await at(1), []);
    assert.deepEqual(await at(2), ['Akela: Google Drive n’est plus accessible | Google refuse l’accès au compte lié : les tickets, les attestations, les images des articles et la sauvegarde n’y arrivent plus. Lie-le à nouveau. | /admin/connections']);
    assert.deepEqual(await at(3), []);
    assert.deepEqual(await toDo('Akela'), ['Google Drive n’est plus accessible']);
    await link('code-2');
    assert.deepEqual(await toDo('Akela'), []);
    assert.deepEqual((await at(4)).filter((n) => n.includes('accessible')), []);
  });
});

test('the new accounts told before their notifications named them are still told of, each by the account of the page it opens', () => {
  const db = new DatabaseSync(':memory:');
  migrate(db, 93);
  db.prepare(`INSERT INTO users (id, email, name, password_hash, is_admin, created_at) VALUES (1, 'akela@example.be', 'Akela', '', 1, 0)`).run();
  const tell = db.prepare(`INSERT INTO notifications (user_id, type, title, body, url, created_at) VALUES (1, 'account_created', 'Nouveau compte', ?, ?, 0)`);
  tell.run('Ce compte n’est lié à aucun membre : lie-le depuis sa page.', '/admin/users/12');
  tell.run('Ce compte est lié à Raksha Louve.', '/admin/users/7');
  migrate(db);
  assert.deepEqual(db.prepare('SELECT subject FROM notifications ORDER BY id').all().map((n) => n.subject), ['unlinked_account:12', 'account:7']);
});
