import { HttpError, str } from './http.js';
import { createGoogleAccount, json, revokeUnused } from './google-account.js';
import { addDays, belgianTime, createSending, TIME_ZONE } from './calendar.js';
import { plain } from './desk.js';

// For an administrator to pick a calendar of the account's, and the app to read its events and write
// those of the schedule: Google has no narrower grant for a calendar the app did not make.
const SCOPES = ['https://www.googleapis.com/auth/calendar.calendarlist.readonly', 'https://www.googleapis.com/auth/calendar.events'];
const API = 'https://www.googleapis.com/calendar/v3';

// « Pour les chefs - TU », « Pour les staff, CU »: what the title of a meeting of the animateurs starts with.
const FOR_LEADERS = /^pour\s+les\s+(?:chefs|staffs?|animateurs)\s*[-–—,:]\s*/i;
const SOUPER = /^souper\b/i;
// « CU », « Pour les staff, CU de rentrée », « Conseil d'unité »: the unit's council (cu.js).
const CU = /(?<![\p{L}\p{N}])CU(?![\p{L}\p{N}])|conseil\s+d\W{0,2}unit[ée]/iu;

/**
 * When an event is held, as Google takes it: whole days, until the day after the last, or hours in
 * Belgium. One until midnight, or past it on its only day, ends on the next.
 */
export const eventTimes = ({ fromDay, toDay, startsAt, endsAt }) => {
  if (startsAt === null) return { start: { date: fromDay }, end: { date: addDays(toDay, 1) } };
  const endDay = endsAt === '00:00' || (toDay === fromDay && endsAt <= startsAt) ? addDays(toDay, 1) : toDay;
  return { start: { dateTime: `${fromDay}T${startsAt}:00`, timeZone: TIME_ZONE }, end: { dateTime: `${endDay}T${endsAt}:00`, timeZone: TIME_ZONE } };
};

/** The event of the meetings' calendar that shows the council [id] the unit staff added in the CU (cu.js). */
export const councilEventId = (id) => `council${id}`;
const COUNCIL_EVENT = /^council\d+$/;

/** Has the meetings' calendar, or that of the drafts for [draft], lose the event [eventId], which showed something deleted here. */
export const takeAway = (db, eventId, draft = false) => db.prepare('INSERT OR IGNORE INTO meetings_gone_events (event_id, draft) VALUES (?, ?)').run(eventId, draft ? 1 : 0);

/** In SQL, of a row with a draft column: whether a calendar takes it. A draft waits for the calendar of the drafts to be chosen. */
export const HAS_CALENDAR = '(NOT draft OR (SELECT draft_calendar_id FROM meetings_calendar) IS NOT NULL)';

// What Google answers when it does not move an event: one gone already, of a type it keeps where it
// is, or one whose id the other calendar has.
const NOT_MOVED = [400, 403, 404, 409, 410];

/**
 * The unit's meetings, kept in a Google Calendar: an administrator links an account, which may be
 * another than the rooms' (calendar.js), then chooses one of the calendars it reads, and may choose
 * another of them for the drafts of the schedule (schedule.js). [shows] is what the app writes there,
 * kind by kind (the activities of the schedule, the councils added in the CU), as createSending takes
 * them:
 * - a change has the event's [id] in the calendar and the app's own for it, [ownId], and its
 *   received() is given the one it is now under; with [draft], it is for the calendar of the drafts,
 *   and [from] is the calendar its event is in, if any;
 * - renew(draft): for the meetings' calendar just chosen, or that of the drafts, to receive what is
 *   to come.
 */
export function createMeetings(db, { google, fetchCalendar, shows }) {
  const linked = () => db.prepare('SELECT email, refresh_token, calendar_id, calendar_name, draft_calendar_id, draft_calendar_name, linked_at, writes FROM meetings_calendar').get();
  const { call, callAll, accept, accessToken, accessLost } = createGoogleAccount({ google, fetchApi: fetchCalendar, api: 'calendar', scopes: SCOPES, linked });

  // The same account linked again keeps the calendars chosen.
  async function link(code) {
    const account = await accept(code);
    const before = linked();
    const kept = account.same ? before : { calendar_id: null, calendar_name: null, draft_calendar_id: null, draft_calendar_name: null };
    db.prepare(
      'INSERT OR REPLACE INTO meetings_calendar (id, email, refresh_token, calendar_id, calendar_name, draft_calendar_id, draft_calendar_name, linked_at, writes) VALUES (1, ?, ?, ?, ?, ?, ?, ?, 1)',
    ).run(account.email, account.refreshToken, kept.calendar_id, kept.calendar_name, kept.draft_calendar_id, kept.draft_calendar_name, Date.now());
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM meetings_calendar');
    if (google) await revokeUnused(db, google, before);
  }

  async function all(path, params) {
    const items = await callAll(await accessToken(), `${API}/${path}`, params);
    if (!items) throw new HttpError(409, 'meetings_gone');
    return items;
  }

  const calendars = async () =>
    (await all('users/me/calendarList', { minAccessRole: 'reader', maxResults: 250 }))
      .map((c) => ({ id: c.id, name: c.summaryOverride ?? c.summary }))
      .sort((a, b) => a.name.localeCompare(b.name, 'fr'));

  // The meetings and the drafts are in two calendars.
  async function choose(calendarId) {
    const chosen = (await calendars()).find((c) => c.id === calendarId);
    const before = linked();
    if (!chosen || chosen.id === before.draft_calendar_id) throw new HttpError(400, 'invalid', { field: 'calendarId' });
    db.prepare('UPDATE meetings_calendar SET calendar_id = ?, calendar_name = ?').run(chosen.id, chosen.name);
    if (chosen.id !== before.calendar_id) shows.forEach((kind) => kind.renew(false));
  }

  /** Keeps the drafts of the schedule in [calendarId], another of the account's than the meetings'; in none if null. */
  async function chooseDraft(calendarId) {
    const before = linked();
    if (!before?.calendar_id) throw new HttpError(409, 'calendar_not_linked');
    const chosen = calendarId === null ? { id: null, name: null } : (await calendars()).find((c) => c.id === calendarId && c.id !== before.calendar_id);
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'calendarId' });
    db.prepare('UPDATE meetings_calendar SET draft_calendar_id = ?, draft_calendar_name = ?').run(chosen.id, chosen.name);
    if (chosen.id !== before.draft_calendar_id) shows.forEach((kind) => kind.renew(true));
  }

  // Google ends an event of whole days the day after its last, and one until midnight on the next day.
  const periodOf = ({ start, end }) => {
    if (start.date) return { fromDay: start.date, toDay: addDays(end.date, -1), startsAt: null, endsAt: null };
    const from = belgianTime(new Date(start.dateTime));
    const last = belgianTime(new Date(Math.max(Date.parse(start.dateTime), Date.parse(end.dateTime) - 1)));
    return {
      fromDay: from.slice(0, 10),
      toDay: last.slice(0, 10),
      startsAt: from.slice(11),
      endsAt: belgianTime(new Date(end.dateTime)).slice(11),
    };
  };
  // Its title says whom a meeting is for, without the words that say it, and whose souper it is:
  // the section's whose name it holds, the longest if several do. Of a council alone the place is read.
  const meetingOf = (event, sections) => {
    const summary = event.summary ?? '';
    const cu = CU.test(summary);
    const title = summary.replace(FOR_LEADERS, '').trim();
    const [section = null] = SOUPER.test(title) ? sections.filter((s) => plain(title).includes(plain(s.name))).sort((a, b) => b.name.length - a.name.length) : [];
    return { title: title || null, forLeaders: FOR_LEADERS.test(summary), section, cu, place: (cu && event.location?.trim()) || null, ...periodOf(event) };
  };

  const namedSections = () => db.prepare('SELECT name, branch FROM sections').all();
  const eventOf = (event, sections) => ({ id: event.id, summary: event.summary?.trim() ?? '', meeting: meetingOf(event, sections) });
  const eventsOf = (calendarId) => `calendars/${encodeURIComponent(calendarId)}/events`;

  /**
   * The events of the calendar [calendarId], the one chosen unless told, held on a day from [fromDay]
   * to [toDay], in Belgium, the first to start first: the [id] and the [summary] of each, and the
   * [meeting] it is read as.
   */
  async function events(fromDay, toDay, calendarId = linked()?.calendar_id) {
    if (!calendarId) throw new HttpError(409, 'calendar_not_linked');
    const held = await all(eventsOf(calendarId), {
      singleEvents: true,
      orderBy: 'startTime',
      // A day more at each end: these are UTC's days, not Belgium's.
      timeMin: `${addDays(fromDay, -1)}T00:00:00Z`,
      timeMax: `${addDays(toDay, 2)}T00:00:00Z`,
      timeZone: TIME_ZONE,
      maxResults: 2500,
    });
    const sections = namedSections();
    // A council the app wrote there is read from the app, where the unit staff changes it.
    return held
      .filter((event) => !COUNCIL_EVENT.test(event.id))
      .map((event) => eventOf(event, sections))
      .filter(({ meeting }) => meeting.toDay >= fromDay && meeting.fromDay <= toDay);
  }

  /** The event [id] of the calendar [calendarId] as [events] has it, on any day; null once it is deleted. */
  async function event(id, calendarId) {
    const res = await call(await accessToken(), `${API}/${eventsOf(calendarId)}/${encodeURIComponent(id)}`);
    const held = res && (await res.json());
    // Google still answers for a while with an event deleted.
    return held && held.status !== 'cancelled' ? eventOf(held, namedSections()) : null;
  }

  /** The meetings of [events]. */
  const inCalendar = async (fromDay, toDay) => (await events(fromDay, toDay)).map((event) => event.meeting);

  const startOf = (m) => `${m.fromDay}T${m.startsAt ?? ''}`;
  /**
   * The meetings held on a day from [fromDay] to [toDay]: the calendar's, and each council added in
   * the app (cu.js) on a day the calendar has none.
   */
  async function between(fromDay, toDay) {
    const held = await inCalendar(fromDay, toDay);
    const councilDays = new Set(held.filter((m) => m.cu).map((m) => m.fromDay));
    const added = db
      .prepare('SELECT day, starts_at, ends_at, place FROM cu_meetings WHERE added AND day BETWEEN ? AND ?')
      .all(fromDay, toDay)
      .filter((c) => !councilDays.has(c.day))
      .map((c) => ({ title: 'CU', forLeaders: true, section: null, cu: true, place: c.place, fromDay: c.day, toDay: c.day, startsAt: c.starts_at, endsAt: c.ends_at }));
    return [...held, ...added].sort((a, b) => (startOf(a) < startOf(b) ? -1 : startOf(a) > startOf(b) ? 1 : 0));
  }

  /** Whether the calendar takes what the app writes: one is chosen, in an account that lets the app write. */
  const receives = () => {
    const m = linked();
    return !!m?.calendar_id && m.writes === 1;
  };

  // PATCH keeps the day of an event that now has hours, and the other way round, unless told to lose it.
  const only = (when) => ({ date: null, dateTime: null, timeZone: null, ...when });
  /**
   * An event taken from the calendar keeps what the app does not say of it, its description and its
   * reminders. One the app makes is under its own id, to be there once when sent twice; so is one
   * taken from the calendar and gone from it since, made anew. An event in the other calendar, a
   * draft just published, is moved with all it holds; one Google does not move is made anew too, and
   * leaves the calendar it was in.
   */
  async function deliver({ id, ownId, event, draft = false, from = null }) {
    const token = await accessToken();
    const { calendar_id: meetingsId, draft_calendar_id: draftsId } = linked();
    const [calendarId, other] = draft ? [draftsId, meetingsId] : [meetingsId, draftsId];
    const url = `${API}/${eventsOf(calendarId)}`;
    const at = (eventId) => `${url}/${encodeURIComponent(eventId)}`;
    if (!event) {
      await call(token, at(id), { method: 'DELETE' });
      return null;
    }
    if (from !== null && from === other) {
      const moved = await call(token, `${API}/${eventsOf(other)}/${encodeURIComponent(id)}/move?${new URLSearchParams({ destination: calendarId })}`, { method: 'POST' }, NOT_MOVED);
      if (!moved) takeAway(db, id, !draft);
    }
    const taken = id !== ownId && (await call(token, at(id), json('PATCH', { status: 'confirmed', ...event, start: only(event.start), end: only(event.end) })));
    if (taken) return id;
    const own = { id: ownId, status: 'confirmed', ...event };
    const sent = (await call(token, at(ownId), json('PUT', own))) ?? (await call(token, url, json('POST', own)));
    if (!sent) throw new HttpError(409, 'meetings_gone');
    return ownId;
  }

  const gone = {
    next() {
      const e = db.prepare(`SELECT event_id, draft FROM meetings_gone_events WHERE ${HAS_CALENDAR} LIMIT 1`).get();
      return (
        e && {
          id: e.event_id,
          event: null,
          draft: e.draft === 1,
          received: () => db.prepare('DELETE FROM meetings_gone_events WHERE event_id = ? AND draft = ?').run(e.event_id, e.draft),
        }
      );
    },
    count: () => db.prepare(`SELECT COUNT(*) AS due FROM meetings_gone_events WHERE ${HAS_CALENDAR}`).get().due,
  };
  // What is gone first: the id of a council deleted may be given to the next one added.
  const { send, sendLater, due } = createSending([gone, ...shows], { receives, deliver });

  return { linked, accessLost, link, unlink, calendars, choose, chooseDraft, events, event, inCalendar, between, receives, send, sendLater, due };
}

/**
 * The calendar of the meetings as an administrator reads it; its name is null until it is chosen,
 * and so is that of the calendar of the drafts, which may never be. [accessLost] is asked of Google
 * by the page alone: an account just linked, or read, gives access. [writes]: whether the account
 * lets the app write there, and [due] how many changes it has to.
 */
const meetingsLinkJson = (meetings, accessLost = false) => {
  const m = meetings.linked();
  if (!m) return null;
  return {
    email: m.email,
    calendarId: m.calendar_id,
    calendarName: m.calendar_name,
    draftCalendarId: m.draft_calendar_id,
    draftCalendarName: m.draft_calendar_name,
    linkedAt: m.linked_at,
    accessLost,
    writes: m.writes === 1,
    due: meetings.due(),
  };
};

/** [sync] brings the schedule and the calendar to the same (schedule.js), once one is linked or chosen. */
export function addMeetingRoutes(r, meetings, sync) {
  const admin = { auth: 'admin' };
  const answer = () => ({ meetings: meetingsLinkJson(meetings) });
  r.add('GET', '/api/admin/meetings', async () => ({ meetings: meetingsLinkJson(meetings, await meetings.accessLost()) }), admin);
  r.add(
    'POST',
    '/api/admin/meetings',
    async (ctx) => {
      await meetings.link(ctx.body.code);
      sync();
      return answer();
    },
    admin,
  );
  r.add('GET', '/api/admin/meetings/calendars', async () => ({ calendars: await meetings.calendars() }), admin);
  r.add(
    'PATCH',
    '/api/admin/meetings',
    async (ctx) => {
      await meetings.choose(str(ctx.body.calendarId, { min: 1, max: 1024, field: 'calendarId' }));
      sync();
      return answer();
    },
    admin,
  );
  r.add(
    'PATCH',
    '/api/admin/meetings/draft',
    async (ctx) => {
      const { calendarId } = ctx.body;
      await meetings.chooseDraft(calendarId === null ? null : str(calendarId, { min: 1, max: 1024, field: 'calendarId' }));
      sync();
      return answer();
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/meetings/send',
    async () => {
      await meetings.send();
      return answer();
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/meetings',
    async () => {
      await meetings.unlink();
      return { ok: true };
    },
    admin,
  );
}
