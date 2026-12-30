import { HttpError } from './http.js';
import { createGoogleAccount, json, revokeUnused } from './google-account.js';

// The calendars this app makes in the account, and their events: of the account's others, their names
// only, to find those it made before.
const SCOPES = ['https://www.googleapis.com/auth/calendar.app.created', 'https://www.googleapis.com/auth/calendar.calendarlist.readonly'];
const API = 'https://www.googleapis.com/calendar/v3';
const CALENDARS = `${API}/calendars`;
export const TIME_ZONE = 'Europe/Brussels';
// The colours of Google Calendar's events that no one takes for another, colour-blind or not; the app
// draws them (app/lib/ui/rooms/event_colors.dart).
export const EVENT_COLORS = [11, 2, 5, 3, 1, 8, 6];

/**
 * Sends a Google Calendar what it shows, kind by kind, each of [shows] with:
 * - next(): a change the calendar has not received, if any: { id, event, received() }, where [id] is
 *   the event's and [event] what it holds, null for one to take away;
 * - count(): how many such changes.
 * [receives]: whether a calendar takes them; [deliver] puts one change in it, and what it answers is
 * given to received().
 */
export function createSending(shows, { receives, deliver }) {
  const next = () => {
    for (const kind of shows) {
      const change = kind.next();
      if (change) return change;
    }
  };

  async function sendDue() {
    for (let change = next(); change; change = next()) {
      if (!receives()) throw new HttpError(409, 'calendar_not_linked');
      change.received(await deliver(change));
    }
  }

  /** How many changes the calendar has not received. */
  const due = () => shows.reduce((sum, kind) => sum + kind.count(), 0);

  let sending = null;
  /** Sends the calendar every change it has not received. */
  const send = () => (sending ??= sendDue().finally(() => (sending = null)));

  /** As [send], for whoever does not wait for Google: what fails stays due. */
  function sendLater() {
    if (receives()) send().catch((err) => console.error(`Google Calendar did not receive every change: ${err.message}`));
  }

  return { send, sendLater, due };
}

/**
 * The Google Calendar an administrator linked, named [calendarName]. [shows] is what it shows, kind by
 * kind (the bookings confirmed, the turns of the tasks), as [createSending] takes them, each with
 * renew({ found }) too: for a calendar just linked to receive what is to come; one [found] in the
 * account, and not just made, may show what was cancelled since, and loses it.
 */
export function createCalendar(db, { google, fetchCalendar, calendarName, shows }) {
  const linked = () => db.prepare('SELECT email, refresh_token, calendar_id, linked_at FROM calendar').get();
  const { call, callAll, accept, accessToken, accessLost } = createGoogleAccount({ google, fetchApi: fetchCalendar, api: 'calendar', scopes: SCOPES, linked });
  const calendarUrl = (id) => `${CALENDARS}/${encodeURIComponent(id)}`;

  /** The calendars named [calendarName] this app made in the account. */
  async function found(token) {
    const named = (await callAll(token, `${API}/users/me/calendarList`, { minAccessRole: 'owner', showHidden: true, maxResults: 250 })).filter(
      (c) => (c.summaryOverride ?? c.summary) === calendarName,
    );
    // The app could not write in one made by hand: Google refuses to open it.
    const opened = await Promise.all(named.map((c) => call(token, calendarUrl(c.id), {}, [403, 404, 410])));
    return named.filter((_, i) => opened[i]).map((c) => c.id);
  }

  async function create(token) {
    const made = await call(token, CALENDARS, json('POST', { summary: calendarName, timeZone: TIME_ZONE }));
    return (await made.json()).id;
  }

  const renew = (calendar) => shows.forEach((kind) => kind.renew(calendar));

  // The same account linked again keeps its calendar, unless it is gone. In an account that has some of
  // that name already, none is chosen yet.
  async function link(code) {
    const account = await accept(code);
    const before = linked();
    const kept = account.same && before.calendar_id !== null && (await call(account.accessToken, calendarUrl(before.calendar_id)));
    const made = !kept && (await found(account.accessToken)).length === 0;
    const id = kept ? before.calendar_id : made ? await create(account.accessToken) : null;
    db.prepare('INSERT OR REPLACE INTO calendar (id, email, refresh_token, calendar_id, linked_at) VALUES (1, ?, ?, ?, ?)').run(
      account.email,
      account.refreshToken,
      id,
      Date.now(),
    );
    if (made) renew({ found: false });
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  /** The calendars to choose from, each with the day of its first event, null without any. */
  async function calendars() {
    const token = await accessToken();
    const first = new URLSearchParams({ singleEvents: true, orderBy: 'startTime', maxResults: 1 });
    return Promise.all(
      (await found(token)).map(async (id) => {
        const res = await call(token, `${calendarUrl(id)}/events?${first}`);
        if (!res) throw new HttpError(409, 'calendar_gone');
        const [event] = (await res.json()).items;
        return { id, firstDay: event ? (event.start.date ?? belgianTime(new Date(event.start.dateTime)).slice(0, 10)) : null };
      }),
    );
  }

  /** Shows the bookings and the tasks in [calendarId], one of [calendars], or in a new one if null. */
  async function choose(calendarId) {
    const token = await accessToken();
    if (calendarId !== null && !(await found(token)).includes(calendarId)) throw new HttpError(400, 'invalid', { field: 'calendarId' });
    db.prepare('UPDATE calendar SET calendar_id = ?').run(calendarId ?? (await create(token)));
    renew({ found: calendarId !== null });
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM calendar');
    if (google) await revokeUnused(db, google, before);
  }

  /** Whether a calendar receives the changes: one is chosen in the account linked. */
  const receives = () => !!linked()?.calendar_id;

  async function deliver({ id, event }) {
    const token = await accessToken();
    const events = `${calendarUrl(linked().calendar_id)}/events`;
    // The id is ours, for an event sent twice to be there once.
    if (event) {
      const own = { id, status: 'confirmed', ...event };
      const sent = (await call(token, `${events}/${id}`, json('PUT', own))) ?? (await call(token, events, json('POST', own)));
      if (!sent) throw new HttpError(409, 'calendar_gone');
    } else {
      await call(token, `${events}/${id}`, { method: 'DELETE' });
    }
  }

  const { send, sendLater, due } = createSending(shows, { receives, deliver });

  return { name: calendarName, linked, receives, accessLost, link, calendars, choose, unlink, send, sendLater, due };
}

/** « 2027-01-16T14:00 », the time in Belgium at [date]. */
export const belgianTime = (date) => date.toLocaleString('sv-SE', { timeZone: TIME_ZONE }).slice(0, 16).replace(' ', 'T');
export const belgianNow = () => belgianTime(new Date());

const DAY_MS = 86_400_000;
export const dayNumber = (day) => Date.parse(`${day}T00:00:00Z`) / DAY_MS;
export const addDays = (day, n) => new Date((dayNumber(day) + n) * DAY_MS).toISOString().slice(0, 10);
/** 1 for a Monday, 7 for a Sunday. */
export const weekdayOf = (day) => new Date(`${day}T00:00:00Z`).getUTCDay() || 7;

// When members are told of what is to come, in Belgium: the day before in the evening, the day itself in the morning.
export const EVE_FROM = '18:00';
export const DAY_FROM = '08:00';

/** « 05/01/2099 ». */
export const frDay = (day) => day.split('-').reverse().join('/');
