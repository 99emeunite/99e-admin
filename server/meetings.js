import { HttpError, str } from './http.js';
import { createGoogleAccount, revokeUnused } from './google-account.js';
import { addDays, belgianTime, TIME_ZONE } from './calendar.js';
import { plain } from './desk.js';

// Read only, for an administrator to pick a calendar of the account's and the app to read its events.
const SCOPES = ['https://www.googleapis.com/auth/calendar.calendarlist.readonly', 'https://www.googleapis.com/auth/calendar.events.readonly'];
const API = 'https://www.googleapis.com/calendar/v3';

// « Pour les chefs - TU », « Pour les staff, CU »: what the title of a meeting of the animateurs starts with.
const FOR_LEADERS = /^pour\s+les\s+(?:chefs|staffs?|animateurs)\s*[-–—,:]\s*/i;
const SOUPER = /^souper\b/i;
// « CU », « Pour les staff, CU de rentrée », « Conseil d'unité »: the unit's council (cu.js).
const CU = /(?<![\p{L}\p{N}])CU(?![\p{L}\p{N}])|conseil\s+d\W{0,2}unit[ée]/iu;

/**
 * The unit's meetings, kept in a Google Calendar: an administrator links an account, which may be
 * another than the rooms' (calendar.js), then chooses one of the calendars it reads.
 */
export function createMeetings(db, { google, fetchCalendar }) {
  const linked = () => db.prepare('SELECT email, refresh_token, calendar_id, calendar_name, linked_at FROM meetings_calendar').get();
  const { call, accept, accessToken, accessLost } = createGoogleAccount({ google, fetchApi: fetchCalendar, api: 'calendar', scopes: SCOPES, linked });

  // The same account linked again keeps the calendar chosen.
  async function link(code) {
    const account = await accept(code);
    const before = linked();
    const { calendar_id, calendar_name } = account.same ? before : { calendar_id: null, calendar_name: null };
    db.prepare('INSERT OR REPLACE INTO meetings_calendar (id, email, refresh_token, calendar_id, calendar_name, linked_at) VALUES (1, ?, ?, ?, ?, ?)').run(
      account.email,
      account.refreshToken,
      calendar_id,
      calendar_name,
      Date.now(),
    );
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM meetings_calendar');
    if (google) await revokeUnused(db, google, before);
  }

  /** Every item of a list Google gives page by page. */
  async function all(path, params) {
    const items = [];
    let pageToken;
    do {
      const query = new URLSearchParams({ ...params, ...(pageToken ? { pageToken } : {}) });
      const res = await call(await accessToken(), `${API}/${path}?${query}`);
      if (!res) throw new HttpError(409, 'meetings_gone');
      const page = await res.json();
      items.push(...page.items);
      pageToken = page.nextPageToken;
    } while (pageToken);
    return items;
  }

  const calendars = async () =>
    (await all('users/me/calendarList', { minAccessRole: 'reader', maxResults: 250 }))
      .map((c) => ({ id: c.id, name: c.summaryOverride ?? c.summary }))
      .sort((a, b) => a.name.localeCompare(b.name, 'fr'));

  async function choose(calendarId) {
    const chosen = (await calendars()).find((c) => c.id === calendarId);
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'calendarId' });
    db.prepare('UPDATE meetings_calendar SET calendar_id = ?, calendar_name = ?').run(chosen.id, chosen.name);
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

  /** The calendar's meetings held on a day from [fromDay] to [toDay], in Belgium, the first to start first. */
  async function inCalendar(fromDay, toDay) {
    const calendarId = linked()?.calendar_id;
    if (!calendarId) throw new HttpError(409, 'calendar_not_linked');
    const events = await all(`calendars/${encodeURIComponent(calendarId)}/events`, {
      singleEvents: true,
      orderBy: 'startTime',
      // A day more at each end: these are UTC's days, not Belgium's.
      timeMin: `${addDays(fromDay, -1)}T00:00:00Z`,
      timeMax: `${addDays(toDay, 2)}T00:00:00Z`,
      timeZone: TIME_ZONE,
      maxResults: 2500,
    });
    const sections = db.prepare('SELECT name, branch FROM sections').all();
    return events.map((event) => meetingOf(event, sections)).filter((m) => m.toDay >= fromDay && m.fromDay <= toDay);
  }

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

  return { linked, accessLost, link, unlink, calendars, choose, inCalendar, between };
}

/**
 * The calendar of the meetings as an administrator reads it; its name is null until it is chosen.
 * [accessLost] is asked of Google by the page alone: an account just linked, or read, gives access.
 */
const meetingsLinkJson = (meetings, accessLost = false) => {
  const m = meetings.linked();
  return m ? { email: m.email, calendarId: m.calendar_id, calendarName: m.calendar_name, linkedAt: m.linked_at, accessLost } : null;
};

export function addMeetingRoutes(r, meetings) {
  const admin = { auth: 'admin' };
  const answer = () => ({ meetings: meetingsLinkJson(meetings) });
  r.add('GET', '/api/admin/meetings', async () => ({ meetings: meetingsLinkJson(meetings, await meetings.accessLost()) }), admin);
  r.add(
    'POST',
    '/api/admin/meetings',
    async (ctx) => {
      await meetings.link(ctx.body.code);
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
