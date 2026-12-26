import { HttpError } from './http.js';
import { createGoogleAccount, json, revokeUnused } from './google-account.js';

// The calendars this app makes in the account, and their events: none of the account's others.
const SCOPE = 'https://www.googleapis.com/auth/calendar.app.created';
const CALENDARS = 'https://www.googleapis.com/calendar/v3/calendars';
export const TIME_ZONE = 'Europe/Brussels';

/** The Google Calendar an administrator linked, named [calendarName], which shows the bookings confirmed. */
export function createCalendar(db, { google, fetchCalendar, calendarName }) {
  const linked = () => db.prepare('SELECT email, refresh_token, calendar_id, linked_at FROM calendar').get();
  const { call, accept, accessToken } = createGoogleAccount({ google, fetchApi: fetchCalendar, api: 'calendar', scope: SCOPE, linked });
  const calendarUrl = (id) => `${CALENDARS}/${encodeURIComponent(id)}`;

  // The same account linked again keeps its calendar, unless it is gone. A new one receives the
  // bookings to come.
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
    if (!kept) {
      db.exec(`UPDATE bookings SET calendar_due = 0 WHERE status <> 'confirmed'`);
      db.prepare(`UPDATE bookings SET calendar_due = calendar_due + 1 WHERE status = 'confirmed' AND ends_at > ?`).run(belgianNow());
    }
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM calendar');
    if (google) await revokeUnused(db, google, before);
  }

  const due = () =>
    db
      .prepare(
        `SELECT b.id, b.title, b.starts_at, b.ends_at, b.status, b.calendar_due, r.name AS room, r.color, s.name AS section
         FROM bookings b JOIN rooms r ON r.id = b.room_id JOIN sections s ON s.id = b.section_id
         WHERE b.calendar_due > 0 ORDER BY b.id LIMIT 1`,
      )
      .get();

  async function sendDue() {
    for (let b = due(); b; b = due()) {
      const token = await accessToken();
      const events = `${calendarUrl(linked().calendar_id)}/events`;
      // An id of ours, for an event sent twice to be there once.
      const id = `booking${b.id}`;
      if (b.status === 'confirmed') {
        const event = {
          id,
          status: 'confirmed',
          summary: `${b.room} · ${b.section} : ${b.title}`,
          location: b.room,
          colorId: String(b.color),
          start: { dateTime: `${b.starts_at}:00`, timeZone: TIME_ZONE },
          end: { dateTime: `${b.ends_at}:00`, timeZone: TIME_ZONE },
        };
        const sent = (await call(token, `${events}/${id}`, json('PUT', event))) ?? (await call(token, events, json('POST', event)));
        if (!sent) throw new HttpError(409, 'calendar_gone');
      } else {
        await call(token, `${events}/${id}`, { method: 'DELETE' });
      }
      // Changed again meanwhile, it is still due.
      db.prepare('UPDATE bookings SET calendar_due = 0 WHERE id = ? AND calendar_due = ?').run(b.id, b.calendar_due);
    }
  }

  let sending = null;
  /** Sends the calendar every change it has not received. */
  const send = () => (sending ??= sendDue().finally(() => (sending = null)));

  /** As [send], for whoever does not wait for Google: what fails stays due. */
  function sendLater() {
    if (linked()) send().catch((err) => console.error(`The bookings did not reach Google Calendar: ${err.message}`));
  }

  return { linked, link, unlink, send, sendLater };
}

/** « 2027-01-16T14:00 », the time it is in Belgium. */
export const belgianNow = () => new Date().toLocaleString('sv-SE', { timeZone: TIME_ZONE }).slice(0, 16).replace(' ', 'T');
