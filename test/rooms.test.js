import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { migrate } from '../server/db.js';
import { DatabaseSync } from 'node:sqlite';
import { startUnit } from './unit.js';
import { fakeGoogle, googleConfig } from './fake-google.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const CALENDAR = 'openid email https://www.googleapis.com/auth/calendar.app.created https://www.googleapis.com/auth/calendar.calendarlist.readonly';
const DRIVE = 'openid email https://www.googleapis.com/auth/drive.file';

// « Grand local » is booked at once, « Chalet » once approved.
async function start(config = {}) {
  const unit = await startUnit(servers, config);
  const { call, admin, tokens, sections } = unit;
  const addRoom = async (name, needsApproval, color) => (await call('/api/rooms', { method: 'POST', token: tokens.Hathi, body: { name, needsApproval, color } })).data.id;
  const hall = await addRoom('Grand local', false, 2);
  const chalet = await addRoom('Chalet', true, 11);
  const book = (firstName, branch, roomId, startsAt, endsAt, title = 'Réunion') =>
    call(`/api/rooms/${roomId}/bookings`, { method: 'POST', token: tokens[firstName], body: { sectionId: sections[branch], title, startsAt, endsAt } });
  const page = async (firstName) => (await call('/api/rooms', { token: tokens[firstName] })).data;
  const decide = (firstName, id, accept) => call(`/api/rooms/bookings/${id}/decision`, { method: 'POST', token: tokens[firstName], body: { accept } });
  const cancel = (firstName, id) => call(`/api/rooms/bookings/${id}`, { method: 'DELETE', token: tokens[firstName] });
  const link = (code) => call('/api/admin/calendar', { method: 'POST', token: admin, body: { code } });
  const calendarLink = async () => (await call('/api/admin/calendar', { token: admin })).data.calendar;
  const unlink = () => call('/api/admin/calendar', { method: 'DELETE', token: admin });
  const calendars = async () => (await call('/api/admin/calendar/calendars', { token: admin })).data.calendars;
  const choose = (calendarId) => call('/api/admin/calendar', { method: 'PATCH', token: admin, body: { calendarId } });
  // Google is written to after the answer.
  const sent = () => call('/api/admin/calendar/send', { method: 'POST', token: admin });
  return { ...unit, hall, chalet, book, page, decide, cancel, link, unlink, calendars, choose, calendarLink, sent };
}

const linkedGoogle = () => fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: CALENDAR } });
const events = (google) => [...google.calendars.values()].flatMap((c) => [...c.events.values()].map((e) => `${e.summary} ${e.start.dateTime} ${e.end.dateTime}`));

describe('The rooms the sections book', () => {
  test('an animateur books a room for their section: every animateur sees it, at the hours typed', async () => {
    const { hall, book, page, sections } = await start();
    const booked = await book('Raksha', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    assert.equal(booked.status, 201);
    const seen = await page('Kaa');
    assert.deepEqual(seen.bookings, [
      {
        id: booked.data.id,
        roomId: hall,
        section: 'MEUTE FLEUR ROUGE',
        title: 'Réunion',
        startsAt: '2099-01-18T14:00',
        endsAt: '2099-01-18T17:00',
        status: 'confirmed',
        inCalendar: null,
        bookedBy: 'Raksha',
        canCancel: false,
      },
    ]);
    assert.deepEqual(seen.rooms.map((r) => [r.name, r.needsApproval]), [['Chalet', true], ['Grand local', false]]);
    assert.deepEqual(seen.sections.map((s) => s.id), [sections.eclaireurs]);
    assert.equal(seen.decides, false);
    assert.equal((await page('Baloo')).bookings[0].canCancel, true);
  });

  test('a cub neither sees nor books the rooms, and an animateur books for their own section only', async () => {
    const { hall, book, page } = await start();
    await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    const { reads, rooms, bookings } = await page('Mowgli');
    assert.deepEqual({ reads, rooms, bookings }, { reads: false, rooms: [], bookings: [] });
    assert.equal((await book('Mowgli', 'louveteaux', hall, '2099-01-19T14:00', '2099-01-19T17:00')).status, 403);
    assert.equal((await book('Kaa', 'louveteaux', hall, '2099-01-19T14:00', '2099-01-19T17:00')).status, 403);
  });

  test('a room is held once at a time: a booking that overlaps another is refused and names it, one that follows it is not', async () => {
    const { hall, chalet, book } = await start();
    await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    for (const [from, to] of [['14:00', '17:00'], ['16:59', '18:00'], ['13:00', '14:01'], ['15:00', '16:00'], ['12:00', '20:00']]) {
      const refused = await book('Kaa', 'eclaireurs', hall, `2099-01-18T${from}`, `2099-01-18T${to}`);
      assert.equal(refused.status, 409);
      assert.deepEqual(refused.data, { error: 'room_taken', section: 'MEUTE FLEUR ROUGE', startsAt: '2099-01-18T14:00', endsAt: '2099-01-18T17:00' });
    }
    assert.equal((await book('Kaa', 'eclaireurs', hall, '2099-01-18T17:00', '2099-01-19T10:00')).status, 201);
    assert.equal((await book('Kaa', 'eclaireurs', chalet, '2099-01-18T14:00', '2099-01-18T17:00')).status, 201);
  });

  test('a booking ends after it starts, and is not over', async () => {
    const { hall, book } = await start();
    for (const [from, to] of [['2099-01-18T17:00', '2099-01-18T14:00'], ['2099-01-18T14:00', '2099-01-18T14:00'], ['2020-01-18T14:00', '2020-01-18T17:00'], ['2099-01-18T14:00', '2099-02-30T14:00'], ['2099-01-18T14:00', '2099-01-18T24:00']]) {
      assert.deepEqual((await book('Baloo', 'louveteaux', hall, from, to)).data, { error: 'invalid', field: 'endsAt' }, to);
    }
  });

  test('a room to approve: the booking waits and holds the room, until the unit staff accepts it, or refuses it and frees the room', async () => {
    const { chalet, book, page, decide } = await start();
    const asked = await book('Baloo', 'louveteaux', chalet, '2099-01-18T14:00', '2099-01-18T17:00');
    assert.equal(asked.data.status, 'pending');
    assert.equal((await book('Kaa', 'eclaireurs', chalet, '2099-01-18T16:00', '2099-01-18T18:00')).data.error, 'room_taken');
    assert.equal((await decide('Baloo', asked.data.id, true)).status, 403);
    assert.equal((await page('Hathi')).decides, true);

    assert.equal((await decide('Hathi', asked.data.id, false)).status, 200);
    assert.deepEqual((await page('Baloo')).bookings.map((b) => b.status), ['refused']);
    assert.deepEqual((await page('Kaa')).bookings, []);

    const other = await book('Kaa', 'eclaireurs', chalet, '2099-01-18T16:00', '2099-01-18T18:00');
    assert.equal((await decide('Hathi', other.data.id, true)).status, 200);
    assert.deepEqual((await page('Kaa')).bookings.map((b) => b.status), ['confirmed']);
    assert.equal((await decide('Hathi', other.data.id, false)).data.error, 'booking_decided');
  });

  test('the bookings of any period are read by whoever reads the page, one over too, which no one cancels any more; one refused, cancelled or never answered is not', async () => {
    const { db, call, tokens, hall, chalet, book, page, decide, cancel } = await start();
    const made = async (...args) => (await book(...args)).data.id;
    const long = await made('Baloo', 'louveteaux', hall, '2099-01-30T18:00', '2099-02-01T00:00');
    const waiting = await made('Baloo', 'louveteaux', chalet, '2099-01-31T14:00', '2099-01-31T17:00');
    await decide('Hathi', await made('Kaa', 'eclaireurs', chalet, '2099-01-31T18:00', '2099-01-31T19:00'), false);
    await cancel('Kaa', await made('Kaa', 'eclaireurs', hall, '2099-01-10T18:00', '2099-01-10T19:00'));
    const over = await made('Baloo', 'louveteaux', hall, '2099-03-01T14:00', '2099-03-01T17:00');
    const unanswered = await made('Baloo', 'louveteaux', chalet, '2099-03-01T14:00', '2099-03-01T17:00');
    // Time passes.
    db.prepare(`UPDATE bookings SET starts_at = '2020-03-01T14:00', ends_at = '2020-03-01T17:00' WHERE id IN (?, ?)`).run(over, unanswered);
    assert.deepEqual((await page('Baloo')).bookings.map((b) => b.id), [long, waiting]);

    const read = (firstName, fromDay, toDay) => call(`/api/rooms/bookings?fromDay=${fromDay}&toDay=${toDay}`, { token: tokens[firstName] });
    const ids = async (...period) => (await read('Baloo', ...period)).data.bookings.map((b) => b.id);
    assert.deepEqual(await ids('2099-01-01', '2099-01-31'), [long, waiting]);
    assert.deepEqual(await ids('2099-01-01', '2099-01-30'), [long]);
    // Until midnight: not on the next day.
    assert.deepEqual(await ids('2099-02-01', '2099-02-28'), []);
    assert.deepEqual((await read('Hathi', '2020-03-01', '2020-03-31')).data.bookings.map((b) => [b.id, b.canCancel]), [[over, false]]);
    assert.equal((await read('Mowgli', '2099-01-01', '2099-01-31')).status, 403);
    assert.equal((await read('Kaa', '2099-02-01', '2099-01-01')).data.field, 'toDay');
  });

  test('the unit staff’s own booking of a room to approve is confirmed at once', async () => {
    const { chalet, book } = await start();
    assert.equal((await book('Hathi', 'staff', chalet, '2099-01-18T14:00', '2099-01-18T17:00')).data.status, 'confirmed');
  });

  test('a booking is cancelled by its section or by the unit staff, and frees the room', async () => {
    const { hall, book, cancel } = await start();
    const first = (await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00')).data.id;
    assert.equal((await cancel('Kaa', first)).status, 403);
    assert.equal((await cancel('Raksha', first)).status, 200);
    assert.equal((await cancel('Raksha', first)).status, 404);
    const second = await book('Kaa', 'eclaireurs', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    assert.equal(second.status, 201);
    assert.equal((await cancel('Hathi', second.data.id)).status, 200);
  });

  test('the unit staff and the administrators define the rooms: they add one, rename one and delete one without bookings to come; two rooms do not share a name, a section with bookings to come is kept, and an animateur changes none', async () => {
    const { call, admin, tokens, hall, chalet, book, cancel, page, sections } = await start();
    const edit = (id, name, firstName = 'Hathi') => call(`/api/rooms/${id}`, { method: 'PATCH', token: tokens[firstName], body: { name, needsApproval: false, color: 11 } });
    assert.equal((await edit(chalet, 'grand LOCAL')).data.error, 'room_name_taken');
    assert.deepEqual((await edit(chalet, 'Cabane')).data, { id: chalet, name: 'Cabane', needsApproval: false, color: 11 });

    const { id } = (await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00')).data;
    const remove = (firstName = 'Hathi') => call(`/api/rooms/${hall}`, { method: 'DELETE', token: tokens[firstName] });
    assert.equal((await remove()).data.error, 'room_has_bookings');
    assert.equal((await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin })).data.error, 'section_has_bookings');
    await cancel('Baloo', id);
    const cellar = { name: 'Cave', needsApproval: true, color: 5 };
    assert.deepEqual(
      [(await call('/api/rooms', { method: 'POST', token: tokens.Baloo, body: cellar })).status, (await edit(chalet, 'Tanière', 'Baloo')).status, (await remove('Baloo')).status],
      [403, 403, 403],
    );
    assert.equal((await remove()).status, 200);
    assert.equal((await remove()).status, 404);
    const made = await call('/api/rooms', { method: 'POST', token: admin, body: cellar });
    assert.deepEqual([made.status, made.data], [201, { id: made.data.id, ...cellar }]);
    assert.deepEqual((await page('Baloo')).rooms.map((r) => r.name), ['Cabane', 'Cave']);
  });
});

describe('The Google Calendar of the rooms', () => {
  test('an administrator links a Google account: one calendar is made in it, with the bookings confirmed until then and those after, each at Belgium’s time', async () => {
    const google = linkedGoogle();
    const { hall, chalet, book, decide, cancel, link, calendarLink, sent } = await start(googleConfig(google));
    const kept = (await book('Baloo', 'louveteaux', hall, '2099-07-18T14:00', '2099-07-18T17:00')).data.id;
    const waiting = (await book('Kaa', 'eclaireurs', chalet, '2099-07-18T14:00', '2099-07-19T10:00', 'Hike')).data.id;

    const { calendar } = (await link('code-1')).data;
    await sent();
    assert.deepEqual([calendar.email, calendar.calendarName], ['unite@gmail.com', '99e Admin – Locaux']);
    assert.deepEqual([...google.calendars.values()].map((c) => [c.summary, c.timeZone]), [['99e Admin – Locaux', 'Europe/Brussels']]);
    assert.deepEqual(events(google), ['Grand local · MEUTE FLEUR ROUGE : Réunion 2099-07-18T14:00:00 2099-07-18T17:00:00']);
    assert.equal([...google.calendars.values()][0].events.get(`booking${kept}`).start.timeZone, 'Europe/Brussels');

    await decide('Hathi', waiting, true);
    await sent();
    assert.equal(events(google).length, 2);
    assert.match(events(google)[1], /^Chalet · .+ : Hike 2099-07-18T14:00:00 2099-07-19T10:00:00$/);

    await cancel('Baloo', kept);
    await sent();
    assert.equal(events(google).length, 1);
    assert.equal((await calendarLink()).due, 0);
  });

  test('the calendar made in the account, and the one the administrator reads, have the name of the environment', async () => {
    const google = linkedGoogle();
    const { link } = await start({ ...googleConfig(google), roomsCalendar: '99e Admin Test - Locaux' });
    assert.equal((await link('code-1')).data.calendar.calendarName, '99e Admin Test - Locaux');
    assert.deepEqual([...google.calendars.values()].map((c) => c.summary), ['99e Admin Test - Locaux']);
  });

  test('a room renamed, or of another colour, is so in the calendar’s bookings to come', async () => {
    const google = linkedGoogle();
    const { call, admin, hall, book, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    await sent();
    await call(`/api/rooms/${hall}`, { method: 'PATCH', token: admin, body: { name: 'Salle', needsApproval: false, color: 5 } });
    await sent();
    assert.deepEqual(events(google), ['Salle · MEUTE FLEUR ROUGE : Réunion 2099-01-18T14:00:00 2099-01-18T17:00:00']);
    const [event] = [...google.calendars.values()][0].events.values();
    assert.equal(event.colorId, '5');
    assert.equal((await call('/api/rooms', { method: 'POST', token: admin, body: { name: 'Cave', needsApproval: false, color: 9 } })).data.field, 'color');
  });

  test('with Google not answering, a section books and cancels all the same; the calendar receives it later, and the administrator reads what it misses', async () => {
    const google = linkedGoogle();
    const { hall, chalet, book, page, cancel, link, calendarLink, sent } = await start(googleConfig(google));
    await link('code-1');
    const first = (await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00')).data.id;
    await sent();
    google.down = true;
    assert.equal((await cancel('Baloo', first)).status, 200);
    assert.equal((await book('Kaa', 'eclaireurs', hall, '2099-01-18T14:00', '2099-01-18T17:00')).status, 201);
    assert.deepEqual([(await sent()).data.error, (await calendarLink()).due], ['calendar_unavailable', 2]);
    await book('Baloo', 'louveteaux', chalet, '2099-01-18T14:00', '2099-01-18T17:00');
    const shown = async () => {
      const { calendarLinked, bookings } = await page('Baloo');
      return [calendarLinked, bookings.map((b) => [b.status, b.inCalendar])];
    };
    assert.deepEqual(await shown(), [true, [['confirmed', false], ['pending', null]]]);
    google.down = false;
    assert.equal((await sent()).data.calendar.due, 0);
    assert.equal(events(google).length, 1);
    assert.doesNotMatch(events(google)[0], /MEUTE/);
    assert.deepEqual(await shown(), [true, [['confirmed', true], ['pending', null]]]);
  });

  test('linked again, the account keeps its calendar, or gets a new one with the bookings to come if someone deleted it', async () => {
    const google = linkedGoogle();
    const { hall, book, link, sent } = await start(googleConfig(google));
    await link('code-1');
    await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00');
    await sent();
    await link('code-1');
    assert.equal(google.calendars.size, 1);

    google.calendars.clear();
    await book('Baloo', 'louveteaux', hall, '2099-01-25T14:00', '2099-01-25T17:00');
    assert.equal((await sent()).data.error, 'calendar_gone');
    await link('code-1');
    await sent();
    assert.equal(events(google).length, 2);
  });

  test('unlinked then linked again, the account has a calendar of that name: none is made, the administrator is offered it, and it shows the bookings as they are now', async () => {
    const google = linkedGoogle();
    const { hall, book, page, cancel, link, unlink, calendars, choose, calendarLink, sent } = await start(googleConfig(google));
    await link('code-1');
    const cancelled = (await book('Baloo', 'louveteaux', hall, '2099-01-18T14:00', '2099-01-18T17:00', 'Annulée')).data.id;
    await book('Baloo', 'louveteaux', hall, '2099-01-25T14:00', '2099-01-25T17:00', 'Gardée');
    await sent();
    const [first] = google.calendars.keys();

    await unlink();
    assert.equal((await link('code-1')).data.calendar.calendarId, null);
    assert.equal(google.calendars.size, 1);
    assert.equal((await page('Baloo')).calendarLinked, false);
    assert.equal((await sent()).status, 200);
    assert.deepEqual(await calendars(), [{ id: first, firstDay: '2099-01-18' }]);

    // A new one all the same: the first misses what changes meanwhile.
    const second = (await choose(null)).data.calendar.calendarId;
    await cancel('Baloo', cancelled);
    await book('Baloo', 'louveteaux', hall, '2099-02-01T14:00', '2099-02-01T17:00', 'Ajoutée');
    await sent();
    assert.equal(google.calendars.size, 2);

    await unlink();
    await link('code-1');
    assert.deepEqual(await calendars(), [{ id: first, firstDay: '2099-01-18' }, { id: second, firstDay: '2099-01-25' }]);
    assert.equal((await choose(first)).data.calendar.calendarId, first);
    await sent();
    assert.equal(google.calendars.size, 2);
    assert.deepEqual([...google.calendars.get(first).events.values()].map((e) => e.summary.split(' : ')[1]), ['Gardée', 'Ajoutée']);
    assert.equal((await calendarLink()).due, 0);
  });

  test('a calendar of that name the app did not make, or of another name, is neither offered nor taken', async () => {
    const google = linkedGoogle();
    google.calendars.set('main', { email: 'unite@gmail.com', summary: '99e Admin – Locaux', events: new Map() });
    google.calendars.set('camps', { email: 'unite@gmail.com', summary: 'Camps', events: new Map(), byApp: true });
    const { link, choose, calendars } = await start(googleConfig(google));
    assert.equal((await choose(null)).data.error, 'calendar_not_linked');
    const { calendarId } = (await link('code-1')).data.calendar;
    assert.equal(google.calendars.get(calendarId).byApp, true);
    assert.deepEqual(await calendars(), [{ id: calendarId, firstDay: null }]);
    assert.equal((await choose('main')).data.field, 'calendarId');
    assert.equal((await choose('camps')).data.field, 'calendarId');
  });

  test('the administrator reads of the linked account that Google refuses its access', async () => {
    const google = linkedGoogle();
    const { link, calendarLink } = await start(googleConfig(google));
    assert.equal((await link('code-1')).data.calendar.accessLost, false);
    assert.equal((await calendarLink()).accessLost, false);

    const other = linkedGoogle();
    const refused = await start(googleConfig(other));
    await refused.link('code-1');
    other.revoked.push('lasting-1');
    assert.equal((await refused.calendarLink()).accessLost, true);
  });

  test('without the Calendar’s access granted, nothing is linked', async () => {
    const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: DRIVE } });
    const { link, calendarLink } = await start(googleConfig(google));
    assert.equal((await link('code-1')).data.error, 'calendar_not_granted');
    assert.equal(await calendarLink(), null);
  });

  test('unlinked, the calendar leaves the receipts’ Drive its access when both are of the same account; the last one unlinked takes it back', async () => {
    const google = fakeGoogle({
      'code-drive': { email: 'unite@gmail.com', refreshToken: 'lasting-drive', scope: DRIVE },
      'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-calendar', scope: CALENDAR },
    });
    const { call, admin, link, calendarLink } = await start(googleConfig(google));
    await call('/api/admin/drive', { method: 'POST', token: admin, body: { code: 'code-drive' } });
    await link('code-1');
    await call('/api/admin/calendar', { method: 'DELETE', token: admin });
    assert.equal(await calendarLink(), null);
    assert.deepEqual(google.revoked, []);
    await call('/api/admin/drive', { method: 'DELETE', token: admin });
    assert.deepEqual(google.revoked, ['lasting-drive']);
  });
});

test('the rooms defined before they had a colour take one each', () => {
  const db = new DatabaseSync(':memory:');
  migrate(db, 45);
  for (const name of ['Chalet', 'Grand local', 'Cave']) db.prepare('INSERT INTO rooms (name, needs_approval, created_at) VALUES (?, 0, 0)').run(name);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT color FROM rooms ORDER BY id').all().map((r) => r.color), [11, 2, 5]);
});
