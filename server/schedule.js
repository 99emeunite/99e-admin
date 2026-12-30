import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { isDate } from './compta.js';
import { belgianNow, dayNumber } from './calendar.js';
import { plain } from './desk.js';
import { eventTimes, takeAway } from './meetings.js';
import { scoutYearOf } from './receipts.js';
import { roomRights, sectionsByBranch } from './rooms.js';
import { isHour } from './tasks.js';

const KINDS = ['meeting', 'weekend', 'camp', 'other'];
// The two months of the summer holidays, as a camp (camps.js).
const MAX_DAYS = 62;
// Every Saturday and Sunday of a scout year.
const MAX_PLANNED = 105;
const MAX_ID = Number.MAX_SAFE_INTEGER;

const today = () => belgianNow().slice(0, 10);
const yearDays = (year) => [`${year}-09-01`, `${year + 1}-08-31`];
/** Whether an activity is for [section] unless the unit staff says otherwise: one of animés. */
const usual = (section) => !['staff', 'route', 'iama'].includes(section.branch);

// An event of the meetings' calendar the app made: of the schedule, or a council's (cu.js).
const eventId = (activityId) => `schedule${activityId}`;
const OWN_EVENT = /^(schedule|council)\d+$/;

// How the title of an event made by hand says what it is, and whom it is for, without its accents.
const word = (words) => new RegExp(`(?<![a-z0-9])(?:${words})(?![a-z0-9])`);
const KIND_WORDS = [
  ['meeting', /^reunion/],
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

/** The activities as the meetings' calendar shows them (meetings.js), each under its title. */
export function scheduleEvents(db) {
  const due = db.prepare('SELECT id, from_day, to_day, starts_at, ends_at, title, event_id, calendar_due FROM schedule_activities WHERE calendar_due > 0 ORDER BY id LIMIT 1');
  return {
    next() {
      const a = due.get();
      return (
        a && {
          id: a.event_id ?? eventId(a.id),
          ownId: eventId(a.id),
          event: { summary: a.title, ...eventTimes({ fromDay: a.from_day, toDay: a.to_day, startsAt: a.starts_at, endsAt: a.ends_at }) },
          // Changed again meanwhile, it is still due.
          received: (id) =>
            db
              .prepare('UPDATE schedule_activities SET event_id = ?, calendar_due = CASE calendar_due WHEN ? THEN 0 ELSE calendar_due END WHERE id = ?')
              .run(id === eventId(a.id) ? null : id, a.calendar_due, a.id),
        }
      );
    },
    count: () => db.prepare('SELECT COUNT(*) AS due FROM schedule_activities WHERE calendar_due > 0').get().due,
    renew: () => db.prepare('UPDATE schedule_activities SET calendar_due = calendar_due + 1 WHERE to_day >= ?').run(today()),
  };
}

/**
 * The unit's schedule, a scout year at a time: its meetings, weekends, camps and other activities,
 * each for some sections, among the councils added in the CU (cu.js); and the meeting templates,
 * hours the unit staff plans meetings with. The unit staff and the administrators write; every
 * member reads. It starts from the meetings' calendar (meetings.js), whose events the unit staff
 * takes into it, and the calendar shows each activity from then on.
 */
export function addScheduleRoutes(r, db, meetings) {
  const writes = (ctx) => roomRights(db, ctx.user).decides;
  const writer = (ctx) => {
    if (!writes(ctx)) throw new HttpError(403, 'forbidden');
  };

  const sectionIdsOf = (activityId) => db.prepare('SELECT section_id FROM schedule_activity_sections WHERE activity_id = ?').all(activityId).map((s) => s.section_id);
  const activities = (where, ...args) =>
    db.prepare(`SELECT id, kind, from_day, to_day, starts_at, ends_at, title, event_id FROM schedule_activities WHERE ${where} ORDER BY from_day, starts_at, id`).all(...args);
  const activityJson = (a) => ({ id: a.id, kind: a.kind, fromDay: a.from_day, toDay: a.to_day, startsAt: a.starts_at, endsAt: a.ends_at, title: a.title, sectionIds: sectionIdsOf(a.id) });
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
  // On one day, an activity ends after it starts; on several, at any hour of its last.
  const readPeriod = ({ fromDay, toDay }, [, startsAt, endsAt]) => {
    if (!isDate(fromDay)) throw new HttpError(400, 'invalid', { field: 'fromDay' });
    if (!isDate(toDay) || toDay < fromDay || dayNumber(toDay) - dayNumber(fromDay) >= MAX_DAYS) throw new HttpError(400, 'invalid', { field: 'toDay' });
    if (startsAt !== null && toDay === fromDay && endsAt <= startsAt) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [fromDay, toDay];
  };
  const readTemplate = (b) => {
    const name = str(b.name, { min: 1, max: 60, field: 'name' });
    const hours = readHours(b);
    if (hours[0] === null) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (hours[1] <= hours[0]) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [name, ...hours];
  };
  const setSections = (activityId, sectionIds) => {
    db.prepare('DELETE FROM schedule_activity_sections WHERE activity_id = ?').run(activityId);
    for (const id of sectionIds) db.prepare('INSERT INTO schedule_activity_sections (activity_id, section_id) VALUES (?, ?)').run(activityId, id);
  };

  // An activity is of the scout year of its first day. The years to choose from: those that hold
  // something, the one under way and, for who plans it before it starts, the next.
  r.add('GET', '/api/schedule', (ctx) => {
    const day = today();
    const current = scoutYearOf(day);
    const asked = ctx.query.get('year');
    const year = asked === null ? current : int(asked, 1900, 2100, 'year');
    const held = db.prepare('SELECT from_day AS day FROM schedule_activities UNION SELECT day FROM cu_meetings WHERE added').all();
    const plans = writes(ctx);
    return {
      writes: plans,
      today: day,
      year,
      years: [...new Set([current, ...(plans ? [current + 1] : []), ...held.map((h) => scoutYearOf(h.day))])].sort((a, b) => b - a),
      sections: sectionsByBranch(db).map((s) => ({ id: s.id, name: s.name, branch: s.branch, usual: usual(s) })),
      templates: db.prepare('SELECT id, name, starts_at, ends_at FROM schedule_templates ORDER BY starts_at, ends_at, id').all().map(templateJson),
      activities: activities('from_day BETWEEN ? AND ?', ...yearDays(year)).map(activityJson),
      councils: db.prepare('SELECT day, starts_at AS startsAt, ends_at AS endsAt, place FROM cu_meetings WHERE added AND day BETWEEN ? AND ? ORDER BY day').all(...yearDays(year)),
      agenda: { linked: !!meetings.linked()?.calendar_id, receives: meetings.receives(), due: meetings.due() },
    };
  });

  // What the meetings' calendar holds in a scout year and the schedule does not: each event becomes
  // an activity under its title, of the kind and for the sections its title tells, and stays the
  // event that shows it.
  r.add('POST', '/api/schedule/import', async (ctx) => {
    writer(ctx);
    const [fromDay, toDay] = yearDays(int(ctx.body.year, 1900, 2100, 'year'));
    const held = await meetings.events(fromDay, toDay);
    const sections = sectionsByBranch(db).filter(usual);
    const known = new Set(db.prepare('SELECT event_id FROM schedule_activities WHERE event_id IS NOT NULL UNION SELECT event_id FROM meetings_gone_events').all().map((e) => e.event_id));
    const taken = held.filter((e) => !OWN_EVENT.test(e.id) && !known.has(e.id) && e.meeting.fromDay >= fromDay);
    tx(db, () => {
      for (const { id, summary, meeting: m } of taken) {
        const title = plain(summary);
        const made = db
          .prepare('INSERT INTO schedule_activities (kind, from_day, to_day, starts_at, ends_at, title, event_id, calendar_due) VALUES (?, ?, ?, ?, ?, ?, ?, 0) RETURNING id')
          .get(kindIn(title), m.fromDay, m.toDay, m.startsAt, m.endsAt, summary.slice(0, 200) || 'Sans titre', id);
        setSections(made.id, sectionsIn(title, sections).map((s) => s.id));
      }
    });
    return { imported: taken.length };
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
        const { id } = db.prepare('INSERT INTO schedule_activities (from_day, to_day, kind, starts_at, ends_at, title) VALUES (?, ?, ?, ?, ?, ?) RETURNING id').get(...period, ...fields);
        setSections(id, sectionIds);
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
      setSections(id, sectionIds);
    });
    meetings.sendLater();
    return { ok: true };
  });

  r.add('DELETE', '/api/schedule/activities/:id', (ctx) => {
    writer(ctx);
    const a = activityOf(ctx);
    tx(db, () => {
      takeAway(db, a.event_id ?? eventId(a.id));
      db.prepare('DELETE FROM schedule_activities WHERE id = ?').run(a.id);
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
