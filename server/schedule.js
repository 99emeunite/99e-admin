import { setTimeout as wait } from 'node:timers/promises';
import { isDeepStrictEqual } from 'node:util';
import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { isDate } from './compta.js';
import { belgianNow, dayNumber } from './calendar.js';
import { CAMP_KINDS, campReader } from './camps.js';
import { currentYearId, membersOf, plain } from './desk.js';
import { explorersAt } from './explos.js';
import { eventTimes, HAS_CALENDAR, takeAway } from './meetings.js';
import { scoutYearOf } from './receipts.js';
import { roomRights, sectionsByBranch } from './rooms.js';
import { isHour } from './tasks.js';

const KINDS = ['meeting', 'souper', 'christmas', 'weekend', 'camp', 'other'];
// The two months of the summer holidays, as a camp (camps.js).
const MAX_DAYS = 62;
// Every Saturday and Sunday of a scout year.
const MAX_PLANNED = 105;
const MAX_ID = Number.MAX_SAFE_INTEGER;
// Google Calendar opened in 2006: the scout year under way then.
const FIRST_YEAR = 2005;
// The app reads a page it has kept rather than wait six seconds (app_state.dart).
const GOOGLE_WAIT_MS = 3000;

const today = () => belgianNow().slice(0, 10);
const yearDays = (year) => [`${year}-09-01`, `${year + 1}-08-31`];
/** The scout years the administrators added (admin.js). */
const addedYears = (db) => db.prepare('SELECT start_year FROM scout_years').all().map((y) => y.start_year);
/** Whether an activity is for [section] unless the unit staff says otherwise: one of animés. */
const usual = (section) => !['staff', 'route', 'iama'].includes(section.branch);

const eventId = (activityId) => `schedule${activityId}`;
const OWN_EVENT = /^schedule\d+$/;

// How the title of an event made by hand says what it is, and whom it is for, without its accents.
const word = (words) => new RegExp(`(?<![a-z0-9])(?:${words})(?![a-z0-9])`);
const KIND_WORDS = [
  ['meeting', /^reunion/],
  ['souper', /^souper\b/],
  ['christmas', /^veillee de noel\b/],
  ['weekend', word('we|week-?end')],
  ['camp', word('camp')],
];
const BRANCH_WORDS = { baladins: /baladin/, louveteaux: /louveteau|meute/, eclaireurs: /eclaireu|troupe/, pionniers: /pionnier/ };
const EXCEPT = word('sauf');
const kindIn = (title) => KIND_WORDS.find(([, words]) => words.test(title))?.[0] ?? 'other';
/**
 * Those of [sections], of animés, a title names, by their name or by their branch's, all of them when
 * it names none; but those it names after « sauf ».
 */
const sectionsIn = (title, sections) => {
  const named = (text) => sections.filter((s) => word(plain(s.name).replace(/[^a-z0-9 ]/g, '.')).test(text) || BRANCH_WORDS[s.branch].test(text));
  const [stated, ...excepted] = title.split(EXCEPT);
  const out = named(excepted.join(' '));
  const left = (named(stated).length ? named(stated) : sections).filter((s) => !out.includes(s));
  return left.length ? left : sections;
};

const toldSections = (db, title) => sectionsIn(title, sectionsByBranch(db).filter(usual)).map((s) => s.id);

const sectionIdsOf = (db, activityId) => db.prepare('SELECT section_id FROM schedule_activity_sections WHERE activity_id = ?').all(activityId).map((s) => s.section_id);
const setSections = (db, activityId, sectionIds) => {
  db.prepare('DELETE FROM schedule_activity_sections WHERE activity_id = ?').run(activityId);
  for (const id of sectionIds) db.prepare('INSERT INTO schedule_activity_sections (activity_id, section_id) VALUES (?, ?)').run(activityId, id);
};

/**
 * The first day of each camp the schedule publishes, to come or under way, for a section the member
 * the account [userId] is linked to is in this scout year: the home page dresses for the departure.
 */
export const campDaysOf = (db, userId) =>
  db
    .prepare(
      `SELECT DISTINCT a.from_day FROM people p JOIN memberships m ON m.person_id = p.id
         JOIN schedule_activity_sections s ON s.section_id = m.section_id JOIN schedule_activities a ON a.id = s.activity_id
       WHERE p.user_id = ? AND m.scout_year_id = ? AND a.kind = 'camp' AND a.draft = 0 AND a.to_day >= ? ORDER BY a.from_day`,
    )
    .all(userId, currentYearId(db), today())
    .map((a) => a.from_day);

const PASSAGES = word('passages?');
/**
 * The first day of each activity the schedule publishes, to come or under way, whose title names the
 * passages, when the members move up to the next section: the home page dresses for it.
 */
export const passageDaysOf = (db) => [
  ...new Set(
    db
      .prepare('SELECT from_day, title FROM schedule_activities WHERE draft = 0 AND to_day >= ? ORDER BY from_day')
      .all(today())
      .filter((a) => PASSAGES.test(plain(a.title)))
      .map((a) => a.from_day),
  ),
];

/**
 * The activities as the meetings' calendar shows them (meetings.js), each under its title, and the
 * drafts among them as the calendar of the drafts does.
 */
export function scheduleEvents(db) {
  const due = db.prepare(
    `SELECT id, from_day, to_day, starts_at, ends_at, title, event_id, calendar_id, draft, calendar_due FROM schedule_activities WHERE calendar_due > 0 AND ${HAS_CALENDAR} ORDER BY id LIMIT 1`,
  );
  return {
    next() {
      const a = due.get();
      return (
        a && {
          id: a.event_id ?? eventId(a.id),
          ownId: eventId(a.id),
          draft: a.draft === 1,
          from: a.calendar_id,
          event: { summary: a.title, ...eventTimes({ fromDay: a.from_day, toDay: a.to_day, startsAt: a.starts_at, endsAt: a.ends_at }) },
          // Changed again meanwhile, or published, it is still due.
          received: (id) =>
            db
              .prepare(
                `UPDATE schedule_activities SET event_id = ?, calendar_id = (SELECT ${a.draft ? 'draft_calendar_id' : 'calendar_id'} FROM meetings_calendar), calendar_due = CASE calendar_due WHEN ? THEN 0 ELSE calendar_due END WHERE id = ?`,
              )
              .run(id === eventId(a.id) ? null : id, a.calendar_due, a.id),
        }
      );
    },
    count: () => db.prepare(`SELECT COUNT(*) AS due FROM schedule_activities WHERE calendar_due > 0 AND ${HAS_CALENDAR}`).get().due,
    // Those a calendar no longer chosen brought are its own, and leave with it.
    renew() {
      db.exec(
        `DELETE FROM schedule_activities WHERE event_id IS NOT NULL
           AND calendar_id NOT IN (SELECT calendar_id FROM meetings_calendar UNION ALL SELECT draft_calendar_id FROM meetings_calendar WHERE draft_calendar_id IS NOT NULL)`,
      );
      db.prepare(
        `UPDATE schedule_activities SET calendar_due = calendar_due + 1
         WHERE calendar_id IS NOT (SELECT CASE WHEN schedule_activities.draft THEN draft_calendar_id ELSE calendar_id END FROM meetings_calendar) AND to_day >= ?`,
      ).run(today());
    },
  };
}

/**
 * Brings the schedule and the meetings' calendar to the same, both ways: the calendar receives what
 * was planned here, then what was added, changed or deleted there is here too. An event added there
 * is an activity under its title, of the kind and for the sections its title tells. What changed on
 * both sides since is as the app has it. The calendar of the drafts and the drafts are brought to
 * the same likewise. Answers whether the calendars were read.
 */
export function createScheduleSync(db, meetings) {
  /** The calendars the schedule is in: the meetings', then that of the drafts, if chosen. */
  const chosen = () => {
    const m = meetings.linked();
    return [
      { id: m?.calendar_id, draft: 0 },
      { id: m?.draft_calendar_id, draft: 1 },
    ].filter((calendar) => calendar.id);
  };
  /** The activities the calendar [calendarId] shows, by the id of their event. */
  const shownIn = (calendarId) =>
    new Map(
      db
        .prepare('SELECT id, kind, from_day, to_day, starts_at, ends_at, title, event_id, calendar_due FROM schedule_activities WHERE calendar_id = ?')
        .all(calendarId)
        .map((a) => [a.event_id ?? eventId(a.id), a]),
    );
  const titleOf = (event) => event.summary.slice(0, 200) || 'Sans titre';

  function add(event, calendar) {
    const { fromDay, toDay, startsAt, endsAt } = event.meeting;
    const title = titleOf(event);
    const { id } = db
      .prepare('INSERT INTO schedule_activities (kind, from_day, to_day, starts_at, ends_at, title, event_id, calendar_id, draft, calendar_due) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0) RETURNING id')
      .get(kindIn(plain(title)), fromDay, toDay, startsAt, endsAt, title, event.id, calendar.id, calendar.draft);
    setSections(db, id, toldSections(db, plain(title)));
  }

  // Under a new title, its kind and its sections stay those the unit staff chose, if they are not
  // what the title before told.
  function change(a, event) {
    const { fromDay, toDay, startsAt, endsAt } = event.meeting;
    const title = titleOf(event);
    const [before, now] = [plain(a.title), plain(title)];
    const kind = a.kind === kindIn(before) ? kindIn(now) : a.kind;
    if (title !== a.title && isDeepStrictEqual(new Set(sectionIdsOf(db, a.id)), new Set(toldSections(db, before)))) setSections(db, a.id, toldSections(db, now));
    db.prepare('UPDATE schedule_activities SET kind = ?, from_day = ?, to_day = ?, starts_at = ?, ends_at = ?, title = ? WHERE id = ?').run(kind, fromDay, toDay, startsAt, endsAt, title, a.id);
  }

  /** The events the calendar [calendarId] holds, by their id: those of every year, and those of [shown], wherever they are. */
  async function heldIn(calendarId, shown) {
    const lastYear = Math.max(scoutYearOf(today()) + 1, ...addedYears(db));
    const held = new Map((await meetings.events(yearDays(FIRST_YEAR)[0], yearDays(lastYear)[1], calendarId)).map((e) => [e.id, e]));
    // One the list lacks may only be on a day it does not go to.
    for (const id of shown.keys()) {
      const event = held.has(id) ? null : await meetings.event(id, calendarId);
      if (event) held.set(id, event);
    }
    return held;
  }

  async function read() {
    const calendars = chosen();
    if (!calendars.length) return;
    // What it does not take stays due, and does not keep the app from reading.
    if (meetings.receives()) await meetings.send().catch((err) => console.error(`Google Calendar did not receive every change: ${err.message}`));
    const sides = [];
    for (const calendar of calendars) {
      const before = shownIn(calendar.id);
      const leaving = new Set(db.prepare('SELECT event_id FROM meetings_gone_events WHERE draft = ?').all(calendar.draft).map((e) => e.event_id));
      sides.push({ ...calendar, before, leaving, held: await heldIn(calendar.id, before) });
    }
    if (!isDeepStrictEqual(chosen(), calendars)) return;
    tx(db, () => {
      for (const calendar of sides) {
        const now = shownIn(calendar.id);
        for (const [id, a] of calendar.before) {
          // Changed here while Google answered, or not received yet: the app has the last word.
          if (a.calendar_due > 0 || !isDeepStrictEqual(a, now.get(id))) continue;
          // An event moved by hand to the other calendar is the same activity, a draft there and no longer one here.
          const at = calendar.held.has(id) ? calendar : sides.find((other) => other.held.has(id) && !other.before.has(id) && !other.leaving.has(id));
          if (!at) {
            db.prepare('DELETE FROM schedule_activities WHERE id = ?').run(a.id);
            continue;
          }
          if (at !== calendar) {
            db.prepare('UPDATE schedule_activities SET calendar_id = ?, draft = ? WHERE id = ?').run(at.id, at.draft, a.id);
            at.before.set(id, a);
          }
          change(a, at.held.get(id));
        }
      }
      for (const calendar of sides) {
        for (const [id, event] of calendar.held) {
          if (!calendar.before.has(id) && !calendar.leaving.has(id) && !OWN_EVENT.test(id)) add(event, calendar);
        }
      }
    });
  }

  let reading = null;
  return () =>
    (reading ??= read()
      .then(
        () => true,
        (err) => {
          console.error(`The calendars of the meetings were not read into the schedule: ${err.message}`);
          return false;
        },
      )
      .finally(() => (reading = null)));
}

/**
 * The unit's schedule, a scout year at a time: its meetings, weekends, camps and other activities,
 * each for some sections, among the councils added in the CU (cu.js); and the meeting templates,
 * hours the unit staff plans meetings with. The unit staff and the administrators write; every
 * member reads, but the drafts, which are theirs alone until they publish them. [sync] keeps it the
 * same as the meetings' calendar and that of the drafts (createScheduleSync). Those who read the
 * explos (explos.js) read which activities pionniers explore a section at; and an activity opens on
 * what each section plans of it, a camp (camps.js).
 */
export function addScheduleRoutes(r, db, meetings, sync) {
  const writer = (ctx) => {
    if (!roomRights(db, ctx.user).decides) throw new HttpError(403, 'forbidden');
  };

  const reader = campReader(db);
  const activities = (where, ...args) =>
    db
      .prepare(
        `SELECT id, kind, from_day, to_day, starts_at, ends_at, title, event_id, calendar_id, draft,
           EXISTS (SELECT 1 FROM explo_meetings m WHERE m.activity_id = schedule_activities.id) AS explored
         FROM schedule_activities WHERE ${where} ORDER BY from_day, starts_at, id`,
      )
      .all(...args);
  /**
   * An activity as the member reads it. [explo]: pionniers explore a section there, for who reads
   * the explos; [camps]: those of a weekend or a camp the member may open, each with its sections.
   */
  const activityJson = (user, rights) => (a) => ({
    id: a.id,
    kind: a.kind,
    fromDay: a.from_day,
    toDay: a.to_day,
    startsAt: a.starts_at,
    endsAt: a.ends_at,
    title: a.title,
    draft: a.draft === 1,
    sectionIds: sectionIdsOf(db, a.id),
    explo: rights.reads && a.explored === 1,
    camps: CAMP_KINDS.includes(a.kind)
      ? reader
          .camps('schedule_activity_id = ?', a.id)
          .filter((c) => reader.organizes(rights, c) || reader.participates(user, c))
          .map((c) => ({ id: c.id, sectionIds: c.sectionIds }))
      : [],
  });
  /**
   * Whether what is planned for the scout year [year] is a draft: a year to come, until it is
   * published, while there is a calendar of the drafts.
   */
  const draftYear = (year) =>
    !!meetings.linked()?.draft_calendar_id && year > scoutYearOf(today()) && !db.prepare('SELECT 1 FROM schedule_published_years WHERE year = ?').get(year);
  const activityOf = (ctx) => {
    const [activity] = activities('id = ?', int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!activity) throw new HttpError(404, 'not_found');
    return activity;
  };
  const templateJson = (t) => ({ id: t.id, name: t.name, startsAt: t.starts_at, endsAt: t.ends_at });
  const templateOf = (ctx) => {
    const template = db.prepare('SELECT id FROM schedule_templates WHERE id = ?').get(int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!template) throw new HttpError(404, 'not_found');
    return template;
  };

  const readHours = ({ startsAt, endsAt }) => {
    if (startsAt !== null && !isHour(startsAt)) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (startsAt === null ? endsAt !== null : !isHour(endsAt)) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [startsAt, endsAt];
  };
  const readSectionIds = (v) => {
    const known = new Set(sectionsByBranch(db).map((s) => s.id));
    if (!Array.isArray(v) || !v.length || new Set(v).size !== v.length || !v.every((id) => known.has(id))) throw new HttpError(400, 'invalid', { field: 'sectionIds' });
    return v;
  };
  const readTyped = (b) => {
    if (!KINDS.includes(b.kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    return { fields: [b.kind, ...readHours(b), str(b.title, { min: 1, max: 200, field: 'title' })], sectionIds: readSectionIds(b.sectionIds) };
  };
  // On one day, an activity ends after it starts, at midnight at the latest; on several, at any hour
  // of its last.
  const readPeriod = ({ fromDay, toDay }, [, startsAt, endsAt]) => {
    if (!isDate(fromDay)) throw new HttpError(400, 'invalid', { field: 'fromDay' });
    if (!isDate(toDay) || toDay < fromDay || dayNumber(toDay) - dayNumber(fromDay) >= MAX_DAYS) throw new HttpError(400, 'invalid', { field: 'toDay' });
    if (startsAt !== null && toDay === fromDay && endsAt <= startsAt && endsAt !== '00:00') throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [fromDay, toDay];
  };
  const readTemplate = (b) => {
    const name = str(b.name, { min: 1, max: 60, field: 'name' });
    const hours = readHours(b);
    if (hours[0] === null) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (hours[1] <= hours[0]) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [name, ...hours];
  };

  // An activity is of the scout year of its first day. The years to choose from: those that hold
  // something, the one under way and, for who plans them, the next and those the administrators
  // added. A year ends in practice about the middle of September: [beside] is what its months show of
  // the years beside it, the September after it and what goes on into its first. What Google answers
  // too late is there the next time.
  r.add('GET', '/api/schedule', async (ctx) => {
    const synced = await Promise.race([sync(), wait(GOOGLE_WAIT_MS, null, { ref: false })]);
    const day = today();
    const current = scoutYearOf(day);
    const asked = ctx.query.get('year');
    const year = asked === null ? current : int(asked, 1900, 2100, 'year');
    const rights = roomRights(db, ctx.user);
    const plans = rights.decides;
    const theirs = plans ? '1' : 'NOT draft';
    const json = activityJson(ctx.user, rights);
    const [first, last] = yearDays(year);
    const september = [`${year + 1}-09-01`, `${year + 1}-09-30`];
    const councils = db.prepare('SELECT day, starts_at AS startsAt, ends_at AS endsAt, place FROM cu_meetings WHERE added AND day BETWEEN ? AND ? ORDER BY day');
    const held = db.prepare(`SELECT from_day AS day FROM schedule_activities WHERE ${theirs} UNION SELECT day FROM cu_meetings WHERE added`).all();
    return {
      writes: plans,
      reads: rights.reads,
      today: day,
      year,
      drafts: plans && draftYear(year),
      years: [...new Set([current, ...(plans ? [current + 1, ...addedYears(db)] : []), ...held.map((h) => scoutYearOf(h.day))])].sort((a, b) => b - a),
      sections: sectionsByBranch(db).map((s) => ({ id: s.id, name: s.name, branch: s.branch, usual: usual(s), led: rights.leads(s.id) })),
      templates: db.prepare('SELECT id, name, starts_at, ends_at FROM schedule_templates ORDER BY starts_at, ends_at, id').all().map(templateJson),
      activities: activities(`${theirs} AND from_day BETWEEN ? AND ?`, first, last).map(json),
      councils: councils.all(first, last),
      beside: {
        activities: activities(`${theirs} AND (from_day BETWEEN ? AND ? OR (from_day < ? AND to_day >= ?))`, ...september, first, first).map(json),
        councils: councils.all(...september),
      },
      agenda: { linked: !!meetings.linked()?.calendar_id, receives: meetings.receives(), due: meetings.due(), failed: synced === false },
    };
  });

  // An activity, for who reads the explos: who explores each of its sections there and, for each
  // section the member plans for, the animateurs to put in charge and the camp it has of it, if any.
  r.add('GET', '/api/schedule/activities/:id', (ctx) => {
    const rights = roomRights(db, ctx.user);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    const activity = activityOf(ctx);
    if (activity.draft && !rights.decides) throw new HttpError(404, 'not_found');
    const sectionIds = sectionIdsOf(db, activity.id);
    const sections = sectionsByBranch(db).filter((s) => sectionIds.includes(s.id));
    const camps = reader.camps('schedule_activity_id = ?', activity.id);
    return {
      today: today(),
      activity: activityJson(ctx.user, rights)(activity),
      sections: sections.map((s) => ({ id: s.id, name: s.name, branch: s.branch, led: rights.leads(s.id) })),
      explorers: explorersAt(db, activity.id),
      plans: sections
        .filter((s) => rights.decides || rights.leads(s.id))
        .map((s) => {
          const camp = camps.find((c) => c.sectionIds.includes(s.id));
          return { sectionId: s.id, leaders: membersOf(db, s.id, false).map((p) => ({ id: p.id, name: p.name })), camp: camp ? reader.planning(camp, rights) : null };
        }),
    };
  });

  // One activity for each of the periods: the meetings of a year are planned together.
  r.add('POST', '/api/schedule/activities', (ctx) => {
    writer(ctx);
    const { fields, sectionIds } = readTyped(ctx.body);
    const { periods } = ctx.body;
    if (!Array.isArray(periods) || !periods.length || periods.length > MAX_PLANNED) throw new HttpError(400, 'invalid', { field: 'periods' });
    const days = periods.map((period) => readPeriod(period ?? {}, fields));
    tx(db, () => {
      for (const period of days) {
        const { id } = db
          .prepare('INSERT INTO schedule_activities (from_day, to_day, kind, starts_at, ends_at, title, draft) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id')
          .get(...period, ...fields, draftYear(scoutYearOf(period[0])) ? 1 : 0);
        setSections(db, id, sectionIds);
      }
    });
    meetings.sendLater();
    return { status: 201, body: { ok: true } };
  });

  r.add('PATCH', '/api/schedule/activities/:id', (ctx) => {
    writer(ctx);
    const { id } = activityOf(ctx);
    const { fields, sectionIds } = readTyped(ctx.body);
    const period = readPeriod(ctx.body, fields);
    tx(db, () => {
      db.prepare('UPDATE schedule_activities SET from_day = ?, to_day = ?, kind = ?, starts_at = ?, ends_at = ?, title = ?, calendar_due = calendar_due + 1 WHERE id = ?').run(...period, ...fields, id);
      setSections(db, id, sectionIds);
    });
    meetings.sendLater();
    return { ok: true };
  });

  r.add('DELETE', '/api/schedule/activities/:id', (ctx) => {
    writer(ctx);
    const a = activityOf(ctx);
    tx(db, () => {
      // A draft just published may still be in the calendar of the drafts.
      takeAway(db, a.event_id ?? eventId(a.id), a.calendar_id !== null && a.calendar_id === meetings.linked()?.draft_calendar_id);
      db.prepare('DELETE FROM schedule_activities WHERE id = ?').run(a.id);
    });
    meetings.sendLater();
    return { ok: true };
  });

  // The drafts of a scout year go to the meetings' calendar, for every member to read, and what is
  // planned in that year from then on is there at once.
  r.add('POST', '/api/schedule/published', (ctx) => {
    writer(ctx);
    const year = int(ctx.body.year, 1900, 2100, 'year');
    tx(db, () => {
      db.prepare('UPDATE schedule_activities SET draft = 0, calendar_due = calendar_due + 1 WHERE draft AND from_day BETWEEN ? AND ?').run(...yearDays(year));
      db.prepare('INSERT OR IGNORE INTO schedule_published_years (year) VALUES (?)').run(year);
    });
    meetings.sendLater();
    return { ok: true };
  });

  r.add('POST', '/api/schedule/templates', (ctx) => {
    writer(ctx);
    db.prepare('INSERT INTO schedule_templates (name, starts_at, ends_at) VALUES (?, ?, ?)').run(...readTemplate(ctx.body));
    return { status: 201, body: { ok: true } };
  });

  r.add('PATCH', '/api/schedule/templates/:id', (ctx) => {
    writer(ctx);
    const { id } = templateOf(ctx);
    db.prepare('UPDATE schedule_templates SET name = ?, starts_at = ?, ends_at = ? WHERE id = ?').run(...readTemplate(ctx.body), id);
    return { ok: true };
  });

  r.add('DELETE', '/api/schedule/templates/:id', (ctx) => {
    writer(ctx);
    db.prepare('DELETE FROM schedule_templates WHERE id = ?').run(templateOf(ctx).id);
    return { ok: true };
  });
}
