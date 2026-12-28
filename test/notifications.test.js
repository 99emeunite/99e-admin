import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { setTimeout as wait } from 'node:timers/promises';
import { startUnit } from './unit.js';
import { fakePush } from './fake-push.js';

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
  const readAll = async (name) => as(name, 'POST', '/api/notifications/read', { upTo: (await list(name))[0].id });
  const seen = Object.fromEntries(names.map((name) => [name, 0]));
  /** Each notification the app received since the last time it was asked, « Baloo: title | body | url », by member. */
  const told = async () => {
    const fresh = [];
    for (const name of names) {
      const news = (await list(name)).filter((n) => n.id > seen[name]).reverse();
      if (news.length) seen[name] = news.at(-1).id;
      fresh.push(...news.map((n) => `${name}: ${n.title} | ${n.body} | ${n.url}`));
    }
    return fresh;
  };
  const types = async (name) => (await as(name, 'GET', '/api/notifications/types')).data.types;
  const turn = (name, type, on) => as(name, 'PATCH', `/api/notifications/types/${type}`, { on });
  // As the app sends a task.
  const plan = (task) =>
    as('Hathi', 'POST', '/api/tasks', { name: 'Poubelles', description: null, fixedTaskId: null, weekday: null, startsAt: null, endsAt: null, skippedDays: [], turnWeeks: null, turnStarts: null, sectionIds: [sections.louveteaux], ...task });
  return { ...unit, push, phones, as, list, unread, readAll, told, types, turn, plan };
}

const NEW_YEAR = { fromDay: '2099-01-05', toDay: '2099-01-05' };

describe('The notifications in the app', () => {
  test('each is in the list of whom it is for, the last first, unread until they open the list; another’s is not theirs', async () => {
    const { app, plan, as, list, unread } = await start();
    await plan(NEW_YEAR);
    const before = await unread('Baloo');
    await app.remind('2099-01-04T18:00');
    await app.remind('2099-01-05T08:00');
    const [last, eve] = await list('Baloo');
    assert.deepEqual([last.title, eve.title, last.read, last.url], ['Aujourd’hui : Poubelles', 'Demain : Poubelles', false, '/tasks']);
    assert.ok(Math.abs(last.at - Date.now()) < 60_000);
    assert.equal(await unread('Baloo'), before + 2);

    assert.equal((await as('Baloo', 'POST', '/api/notifications/read', { upTo: eve.id })).data.unread, 1);
    assert.deepEqual((await list('Baloo')).slice(0, 2).map((n) => n.read), [false, true]);
    assert.equal(await unread('Raksha'), before + 2);
    assert.ok(!(await list('Kaa')).some((n) => n.title.includes('Demain')));
  });

  test('once its turn is ticked, the reminder is no longer to read by anyone', async () => {
    const { db, app, plan, as, list, unread, readAll } = await start();
    const today = new Date().toLocaleDateString('sv-SE', { timeZone: 'Europe/Brussels' });
    await plan({ fromDay: today, toDay: today });
    for (const name of ['Baloo', 'Raksha']) if ((await list(name)).length) await readAll(name);
    await app.remind(`${today}T08:00`);
    assert.deepEqual([await unread('Baloo'), await unread('Raksha')], [1, 1]);
    const { id } = db.prepare('SELECT id FROM task_turns').get();
    await as('Raksha', 'POST', `/api/tasks/turns/${id}/done`, { doneOn: today });
    assert.deepEqual([await unread('Baloo'), await unread('Raksha')], [0, 0]);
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

describe('The settings of the notifications, in Mon compte', () => {
  test('every type is on at first; turned off, it no longer reaches the devices, and stays in the app; turned on again, it does', async () => {
    const { app, plan, phones, list, types, turn } = await start();
    await plan(NEW_YEAR);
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

  test('an administrator signed in as a member reads their notifications, and neither marks them read nor changes their settings', async () => {
    const { app, db, call, admin, plan, unread } = await start();
    await plan(NEW_YEAR);
    await app.remind('2099-01-05T08:00');
    const { id } = db.prepare(`SELECT id FROM users WHERE name = 'Baloo'`).get();
    const { token } = (await call(`/api/admin/users/${id}/impersonate`, { method: 'POST', token: admin })).data;
    const { notifications } = (await call('/api/notifications', { token })).data;
    assert.equal(notifications[0].title, 'Aujourd’hui : Poubelles');
    for (const [method, path, body] of [['POST', '/api/notifications/read', { upTo: notifications[0].id }], ['PATCH', '/api/notifications/types/turn_reminder', { on: false }]]) {
      assert.deepEqual((await call(path, { method, token, body })).data, { error: 'impersonated' });
    }
    assert.ok((await unread('Baloo')) > 0);
  });
});

describe('The notifications of the rooms', () => {
  async function withRoom({ needsApproval = true } = {}) {
    const unit = await start();
    const { as, sections, told } = unit;
    const { id: roomId } = (await as('Akela', 'POST', '/api/admin/rooms', { name: 'Grande salle', needsApproval, color: 11 })).data;
    const book = async (name, branch, startsAt, endsAt) => (await as(name, 'POST', `/api/rooms/${roomId}/bookings`, { sectionId: sections[branch], title: 'Réunion', startsAt, endsAt })).data;
    await told();
    return { ...unit, roomId, book };
  }
  const HOURS = ['2099-01-05T14:00', '2099-01-05T16:00'];

  test('a room to approve is asked of the unit staff and the administrators; once one of them answers, the others have it to read no more, and the section is told', async () => {
    const { as, book, told, unread } = await withRoom();
    const { id } = await book('Baloo', 'louveteaux', ...HOURS);
    const asked = 'À approuver : Grande salle | MEUTE FLEUR ROUGE demande ce local pour « Réunion », le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Hathi: ${asked}`, `Bagheera: ${asked}`, `Akela: ${asked}`]);
    await as('Hathi', 'POST', `/api/rooms/bookings/${id}/decision`, { accept: true });
    assert.deepEqual([await unread('Hathi'), await unread('Bagheera'), await unread('Akela')], [0, 0, 0]);
    const answer = 'Réservation acceptée : Grande salle | « Réunion » (MEUTE FLEUR ROUGE), le 05/01/2099, de 14:00 à 16:00. | /rooms';
    assert.deepEqual(await told(), [`Baloo: ${answer}`, `Raksha: ${answer}`]);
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
    assert.deepEqual(await told(), []);
    await as('Hathi', 'DELETE', `/api/rooms/bookings/${own}`);
    assert.deepEqual(await told(), ['Bagheera: Réservation annulée : Grande salle | « Réunion » (Staff d’unité), du 05/01/2099 à 14:00 au 07/01/2099 à 10:00. | /rooms']);
  });

  test('a section is reminded of its room the evening before, once, and never of one not confirmed or booked that evening', async () => {
    const { app, db, book, told } = await withRoom({ needsApproval: false });
    await book('Baloo', 'louveteaux', ...HOURS);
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
    await app.remind('2099-01-05T20:00');
    assert.deepEqual(await told(), []);
  });
});
