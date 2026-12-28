import { HttpError } from './http.js';
import { createGoogleAccount, json, revokeUnused } from './google-account.js';

// The calendars this app makes in the account, and their events: none of the account's others.
const SCOPE = 'https://www.googleapis.com/auth/calendar.app.created';
const CALENDARS = 'https://www.googleapis.com/calendar/v3/calendars';
export const TIME_ZONE = 'Europe/Brussels';
// The colours of Google Calendar's events that no one takes for another, colour-blind or not; the app
// draws them (app/lib/ui/rooms/event_colors.dart).
export const EVENT_COLORS = [11, 2, 5, 3, 1, 8, 6];

/**
 * The Google Calendar an administrator linked, named [calendarName]. [shows] is what it shows, kind by
 * kind (the bookings confirmed, the turns of the tasks), each with:
 * - next(): a change the calendar has not received, if any: { id, event, received() }, where [id] is
 *   the event's and [event] what it holds, null for one to take away;
 * - count(): how many such changes;
 * - renew(): for a calendar just made to receive what is to come.
 */
export function createCalendar(db, { google, fetchCalendar, calendarName, shows }) {
  const linked = () => db.prepare('SELECT email, refresh_token, calendar_id, linked_at FROM calendar').get();
  const { call, accept, accessToken, accessLost } = createGoogleAccount({ google, fetchApi: fetchCalendar, api: 'calendar', scopes: [SCOPE], linked });
  const calendarUrl = (id) => `${CALENDARS}/${encodeURIComponent(id)}`;

  // The same account linked again keeps its calendar, unless it is gone.
  async function link(code) {
    const account = await accept(code);
    const before = linked();
    const kept = account.same && (await call(account.accessToken, calendarUrl(before.calendar_id)));
    const { id } = kept
      ? { id: before.calendar_id }
      : await (await call(account.accessToken, CALENDARS, json('POST', { summary: calendarName, timeZone: TIME_ZONE }))).json();
    db.prepare('INSERT OR REPLACE INTO calendar (id, email, refresh_token, calendar_id, linked_at) VALUES (1, ?, ?, ?, ?)').run(
      account.email,
      account.refreshToken,
      id,
      Date.now(),
    );
    if (!kept) shows.forEach((kind) => kind.renew());
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM calendar');
    if (google) await revokeUnused(db, google, before);
  }

  const next = () => {
    for (const kind of shows) {
      const change = kind.next();
      if (change) return change;
    }
  };

  async function sendDue() {
    for (let change = next(); change; change = next()) {
      const token = await accessToken();
      const events = `${calendarUrl(linked().calendar_id)}/events`;
      // The id is ours, for an event sent twice to be there once.
      const { id } = change;
      if (change.event) {
        const event = { id, status: 'confirmed', ...change.event };
        const sent = (await call(token, `${events}/${id}`, json('PUT', event))) ?? (await call(token, events, json('POST', event)));
        if (!sent) throw new HttpError(409, 'calendar_gone');
      } else {
        await call(token, `${events}/${id}`, { method: 'DELETE' });
      }
      change.received();
    }
  }

  /** How many changes the calendar has not received. */
  const due = () => shows.reduce((sum, kind) => sum + kind.count(), 0);

  let sending = null;
  /** Sends the calendar every change it has not received. */
  const send = () => (sending ??= sendDue().finally(() => (sending = null)));

  /** As [send], for whoever does not wait for Google: what fails stays due. */
  function sendLater() {
    if (linked()) send().catch((err) => console.error(`Google Calendar did not receive every change: ${err.message}`));
  }

  return { name: calendarName, linked, accessLost, link, unlink, send, sendLater, due };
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
