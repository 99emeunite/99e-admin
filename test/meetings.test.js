import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit } from './unit.js';
import { fakeGoogle, googleConfig } from './fake-google.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const LIST = 'https://www.googleapis.com/auth/calendar.calendarlist.readonly';
const EVENTS = 'https://www.googleapis.com/auth/calendar.events.readonly';
const SCOPE = `openid email ${LIST} ${EVENTS}`;

async function start(codes = {}) {
  const google = fakeGoogle({
    'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: SCOPE },
    'code-2': { email: 'autre@gmail.com', refreshToken: 'lasting-2', scope: SCOPE },
    ...codes,
  });
  const calendar = (id, email, summary, events = [], more = {}) =>
    google.calendars.set(id, { email, summary, events: new Map(events.map((e, i) => [String(i), e])), ...more });
  const timed = (summary, from, to) => ({ summary, start: { dateTime: from }, end: { dateTime: to } });
  const days = (summary, from, to) => ({ summary, start: { date: from }, end: { date: to } });
  calendar('perso', 'unite@gmail.com', 'unite@gmail.com', [days('Dentiste', '2099-01-05', '2099-01-06')]);
  calendar('camps', 'unite@gmail.com', 'Camps');
  calendar('reunions', 'unite@gmail.com', 'reunions 99', [
    days('Conseil', '2098-12-31', '2099-01-01'),
    timed('Réunion', '2099-01-04T13:00:00Z', '2099-01-04T16:00:00Z'),
    timed(undefined, '2099-01-10T19:00:00Z', '2099-01-10T23:00:00Z'),
    timed('Veillée', '2099-01-31T23:30:00Z', '2099-02-01T01:00:00Z'),
    days('Hike', '2099-01-31', '2099-02-02'),
  ], { summaryOverride: 'Réunions' });
  calendar('ailleurs', 'autre@gmail.com', 'Ailleurs');

  const unit = await startUnit(servers, googleConfig(google));
  const { call, admin, tokens } = unit;
  const link = (code) => call('/api/admin/meetings', { method: 'POST', token: admin, body: { code } });
  const choose = (calendarId) => call('/api/admin/meetings', { method: 'PATCH', token: admin, body: { calendarId } });
  const calendars = () => call('/api/admin/meetings/calendars', { token: admin });
  const meetings = (firstName, fromDay = '2099-01-01', toDay = '2099-01-31') =>
    call(`/api/tasks/meetings?fromDay=${fromDay}&toDay=${toDay}`, { token: tokens[firstName] });
  const linked = async () => (await call('/api/admin/meetings', { token: admin })).data.meetings;
  return { ...unit, google, link, choose, calendars, meetings, linked };
}

describe('The unit’s meetings, read from a Google Calendar', () => {
  test('an administrator links an account and chooses one of its calendars, by the names it gives them, for the tasks and the rooms to show it', async () => {
    const { call, tokens, link, choose, calendars, linked } = await start();
    assert.equal(await linked(), null);
    const { data } = await link('code-1');
    assert.deepEqual([data.meetings.email, data.meetings.calendarId, data.meetings.calendarName], ['unite@gmail.com', null, null]);
    assert.deepEqual((await calendars()).data.calendars, [
      { id: 'camps', name: 'Camps' },
      { id: 'reunions', name: 'Réunions' },
      { id: 'perso', name: 'unite@gmail.com' },
    ]);
    const shown = () => Promise.all(['tasks', 'rooms'].map(async (page) => (await call(`/api/${page}`, { token: tokens.Hathi })).data.meetingsLinked));
    assert.deepEqual(await shown(), [false, false]);
    assert.equal((await choose('ailleurs')).data.field, 'calendarId');
    assert.equal((await choose('reunions')).data.meetings.calendarName, 'Réunions');
    assert.deepEqual(await shown(), [true, true]);
  });

  test('the unit staff and the animateurs read the meetings of a period on their days and hours in Belgium, one of whole days until its last; a cub does not', async () => {
    const { link, choose, meetings } = await start();
    await link('code-1');
    assert.equal((await meetings('Hathi')).data.error, 'calendar_not_linked');
    await choose('reunions');
    const read = async (...period) => (await meetings('Hathi', ...period)).data.meetings.map((m) => [m.title, m.fromDay, m.toDay, m.startsAt, m.endsAt]);
    assert.deepEqual(await read(), [
      ['Réunion', '2099-01-04', '2099-01-04', '14:00', '17:00'],
      [null, '2099-01-10', '2099-01-10', '20:00', '00:00'],
      ['Hike', '2099-01-31', '2099-02-01', null, null],
    ]);
    assert.deepEqual((await read('2099-02-01', '2099-02-01')).map(([title]) => title), ['Hike', 'Veillée']);
    assert.deepEqual((await meetings('Baloo')).data, (await meetings('Hathi')).data);
    assert.equal((await meetings('Mowgli')).status, 403);
    assert.equal((await meetings('Hathi', 'x')).data.field, 'fromDay');
    assert.equal((await meetings('Hathi', '2099-01-02', '2099-01-01')).data.field, 'toDay');
    assert.equal((await meetings('Hathi', '2099-01-01', '2101-01-02')).data.field, 'toDay');
  });

  test('a meeting says whom it is for, without the words of its title that say it, and whose souper it is, by the name the unit gives the section', async () => {
    const { google, call, admin, sections, link, choose, meetings } = await start();
    await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'PATCH', token: admin, body: { name: 'Fleur Rouge', branch: 'louveteaux' } });
    await call(`/api/admin/sections/${sections.eclaireurs}`, { method: 'PATCH', token: admin, body: { name: 'TBL', branch: 'eclaireurs' } });
    const day = (summary, date) => ({ summary, start: { date }, end: { date: date.replace(/\d\d$/, (d) => String(Number(d) + 1).padStart(2, '0')) } });
    google.calendars.get('reunions').events = new Map(
      [day('Pour les chefs - TU', '2099-03-05'), day('Pour les staff, CU', '2099-03-06'), day('Souper fleur rouge', '2099-03-07'), day('Souper TBL', '2099-03-08'), day('Souper des parents', '2099-03-09'), day('Pour les chefs -', '2099-03-10')].map((e, i) => [String(i), e]),
    );
    await link('code-1');
    await choose('reunions');
    assert.deepEqual(
      (await meetings('Baloo', '2099-03-01', '2099-03-31')).data.meetings.map((m) => [m.title, m.forLeaders, m.section]),
      [
        ['TU', true, null],
        ['CU', true, null],
        ['Souper fleur rouge', false, { name: 'Fleur Rouge', branch: 'louveteaux' }],
        ['Souper TBL', false, { name: 'TBL', branch: 'eclaireurs' }],
        ['Souper des parents', false, null],
        [null, true, null],
      ],
    );
  });

  test('the same account linked again keeps the calendar chosen; another one has yet to choose, and the first loses its access', async () => {
    const { google, link, choose, linked } = await start();
    await link('code-1');
    await choose('reunions');
    await link('code-1');
    assert.equal((await linked()).calendarId, 'reunions');
    await link('code-2');
    const { email, calendarId } = await linked();
    assert.deepEqual([email, calendarId, google.revoked], ['autre@gmail.com', null, ['lasting-1']]);
  });

  test('a calendar deleted and Google not answering are each told', async () => {
    const { google, link, choose, meetings } = await start();
    await link('code-1');
    await choose('reunions');
    google.down = true;
    assert.equal((await meetings('Hathi')).data.error, 'calendar_unavailable');
    google.down = false;
    google.calendars.delete('reunions');
    assert.equal((await meetings('Hathi')).data.error, 'meetings_gone');
  });

  test('with only one of the two accesses granted, nothing is linked', async () => {
    const { link, linked } = await start({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1', scope: `openid email ${LIST}` } });
    assert.equal((await link('code-1')).data.error, 'calendar_not_granted');
    assert.equal(await linked(), null);
  });

  test('the administrator reads of the linked account that Google refuses its access', async () => {
    const { google, link, linked } = await start();
    assert.equal((await link('code-1')).data.meetings.accessLost, false);
    google.revoked.push('lasting-1');
    assert.equal((await linked()).accessLost, true);
  });

  test('unlinked, the meetings leave the rooms’ calendar its access when both are of the same account', async () => {
    const { call, admin, google, link, linked } = await start({
      'code-rooms': { email: 'unite@gmail.com', refreshToken: 'lasting-rooms', scope: `openid email https://www.googleapis.com/auth/calendar.app.created ${LIST}` },
    });
    await call('/api/admin/calendar', { method: 'POST', token: admin, body: { code: 'code-rooms' } });
    await link('code-1');
    await call('/api/admin/meetings', { method: 'DELETE', token: admin });
    assert.deepEqual([await linked(), google.revoked], [null, []]);
    await link('code-1');
    await call('/api/admin/calendar', { method: 'DELETE', token: admin });
    assert.deepEqual(google.revoked, []);
    await call('/api/admin/meetings', { method: 'DELETE', token: admin });
    assert.deepEqual(google.revoked, ['lasting-1']);
  });
});
