import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { newToken } from './auth.js';
import { sectionJson } from './admin.js';
import { isDate } from './compta.js';
import { leadersOf } from './desk.js';
import { addDays, belgianNow, belgianTime, DAY_FROM, dayNumber, EVE_FROM, frDay, TIME_ZONE, weekdayOf } from './calendar.js';
import { fixedTaskJson, fixedTasks } from './fixed-tasks.js';
import { checkPeriod, periodAsked, roomRights, sectionsByBranch, unitStaffOf } from './rooms.js';
import { readRichText, richTextJson } from './rich-text.js';

const WEEKDAYS = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const MAX_TURN_WEEKS = 52;

export const isHour = (v) => typeof v === 'string' && /^([01]\d|2[0-3]):[0-5]\d$/.test(v);
const today = () => belgianNow().slice(0, 10);

/** The days from [from] to [to] that fall on [weekday]; every one for a task of any day. */
const daysBetween = (from, to, weekday) =>
  Array.from({ length: dayNumber(to) - dayNumber(from) + 1 }, (_, i) => addDays(from, i)).filter((day) => weekday === null || weekdayOf(day) === weekday);
/** The days a turn may be done on: from_day and to_day are the first and the last of them. */
const daysOf = (t) => {
  const skipped = JSON.parse(t.skipped_days);
  return daysBetween(t.from_day, t.to_day, t.weekday).filter((day) => !skipped.includes(day));
};

const TURN = `t.id, t.task_id, t.section_id, t.from_day, t.to_day, t.weekday, t.skipped_days, t.done_on, t.offer, t.calendar_due,
              k.name, k.starts_at, k.ends_at, s.name AS section, s.branch, u.name AS done_by`;
const EVERY_TURN = 'FROM task_turns t JOIN tasks k ON k.id = t.task_id JOIN sections s ON s.id = t.section_id LEFT JOIN users u ON u.id = t.done_by';
const TURNS = `${EVERY_TURN} WHERE t.removed = 0`;

const isToCome = (t) => t.done_on === null && t.to_day >= today();
/** The turns still to do, that end today at the earliest; [where] on t, a turn. */
export const turnsToCome = (db, where, ...args) =>
  db.prepare(`SELECT ${TURN} ${TURNS} AND t.done_on IS NULL AND t.to_day >= ? AND ${where} ORDER BY t.from_day, t.id`).all(today(), ...args);

/**
 * The turns as the calendar shows them (calendar.js): one to do, on each day it may be done; one
 * done, on the day it was.
 */
export function taskEvents(db) {
  const due = db.prepare(
    `SELECT t.id, t.from_day, t.to_day, t.weekday, t.skipped_days, t.done_on, t.removed, t.calendar_due, k.name, k.starts_at, k.ends_at, f.color, s.name AS section
     FROM task_turns t JOIN tasks k ON k.id = t.task_id JOIN sections s ON s.id = t.section_id LEFT JOIN fixed_tasks f ON f.id = k.fixed_task_id
     WHERE t.calendar_due > 0 ORDER BY t.id LIMIT 1`,
  );
  const on = (t, day) =>
    t.starts_at === null
      ? { start: { date: day }, end: { date: addDays(day, 1) } }
      : { start: { dateTime: `${day}T${t.starts_at}:00`, timeZone: TIME_ZONE }, end: { dateTime: `${day}T${t.ends_at}:00`, timeZone: TIME_ZONE } };
  const event = (t) => {
    const summary = `${t.name} · ${t.section}`;
    if (t.done_on !== null) return { summary: `✓ ${summary}`, ...on(t, t.done_on) };
    const days = daysOf(t);
    if (days.length === 1) return { summary, ...on(t, t.from_day) };
    const description = `À faire une seule fois, ${t.weekday === null ? 'un jour' : `un ${WEEKDAYS[t.weekday - 1]}`} entre le ${frDay(t.from_day)} et le ${frDay(t.to_day)}.`;
    const span = daysBetween(t.from_day, t.to_day, t.weekday);
    const skipped = span.filter((day) => !days.includes(day)).map((day) => day.replaceAll('-', ''));
    // Of any day and without hours, one event over the whole turn rather than one a day.
    if (t.weekday === null && t.starts_at === null && skipped.length === 0) return { summary, description, start: { date: t.from_day }, end: { date: addDays(t.to_day, 1) } };
    // COUNT counts the days EXDATE takes away too.
    const recurrence = [`RRULE:FREQ=${t.weekday === null ? 'DAILY' : 'WEEKLY'};COUNT=${span.length}`];
    if (skipped.length > 0) {
      recurrence.push(
        t.starts_at === null
          ? `EXDATE;VALUE=DATE:${skipped.join(',')}`
          : `EXDATE;TZID=${TIME_ZONE}:${skipped.map((day) => `${day}T${t.starts_at.replace(':', '')}00`).join(',')}`,
      );
    }
    return { summary, description, ...on(t, t.from_day), recurrence };
  };
  return {
    next() {
      const t = due.get();
      return (
        t && {
          id: `task${t.id}`,
          event: t.removed ? null : { ...event(t), ...(t.color === null ? {} : { colorId: String(t.color) }) },
          // Changed again meanwhile, it is still due.
          received: () => db.prepare('UPDATE task_turns SET calendar_due = 0 WHERE id = ? AND calendar_due = ?').run(t.id, t.calendar_due),
        }
      );
    },
    count: () => db.prepare('SELECT COUNT(*) AS due FROM task_turns WHERE calendar_due > 0').get().due,
    renew({ found }) {
      if (!found) db.exec('UPDATE task_turns SET calendar_due = 0 WHERE removed = 1');
      db.prepare('UPDATE task_turns SET calendar_due = calendar_due + 1 WHERE (removed = 0 OR ?) AND to_day >= ?').run(found ? 1 : 0, today());
    },
  };
}

// What the notifications of a turn to do, and of one offered, name it by (settle, notifications.js).
const turnSubject = (...ids) => `turn:${ids.join(':')}`;
const offerSubject = (id) => `offer:${id}`;
// Of turns removed or given away, which their section reads until their days.
const goneSubject = (...ids) => `turn_gone:${ids.join(':')}`;

/** What the notifications of the tasks ask for, for addNotificationRoutes. */
export function taskRequests(db) {
  const turnToDo = ([id], _subject, toldAt) => !!db.prepare('SELECT 1 FROM task_turns WHERE id = ? AND created_at <= ? AND removed = 0 AND done_on IS NULL').get(id, toldAt);
  return {
    turn_reminder: turnToDo,
    turn_late: turnToDo,
    turn_offered: ([id], _subject, toldAt) => turnsToCome(db, 't.id = ? AND t.created_at <= ? AND t.offer IS NOT NULL', id, toldAt).length > 0,
  };
}

/** Whether what those that only inform tell of turns still holds, for addNotificationRoutes. */
export function taskNews(db) {
  const TOLD = 't.id IN (SELECT value FROM json_each(?)) AND t.created_at <= ?';
  const toCome = (ids, _subject, toldAt) => turnsToCome(db, TOLD, JSON.stringify(ids), toldAt).length > 0;
  const notOver = db.prepare(`SELECT 1 FROM task_turns t WHERE t.to_day >= ? AND ${TOLD}`);
  return {
    turns_changed: (ids, subject, toldAt) => (subject === goneSubject(...ids) ? !!notOver.get(today(), JSON.stringify(ids), toldAt) : toCome(ids, subject, toldAt)),
    offer_taken: toCome,
  };
}

/** « le 05/01/2099 », « du 05/01/2099 au 11/01/2099 ». */
const whenOf = (t) => (t.from_day === t.to_day ? `le ${frDay(t.from_day)}` : `du ${frDay(t.from_day)} au ${frDay(t.to_day)}`);

/** « du SU », « de la Route », « de la section Meute », of a turn's section. */
const ofSection = ({ branch, section }) => (branch === 'staff' ? 'du SU' : branch === 'route' ? 'de la Route' : `de la section ${section}`);

// Time to correct what was planned before anyone is told of it.
export const CORRECTING_MS = 30 * 60_000;

/**
 * What the unit staff changes in the turns, told to their sections once a task was left as it is
 * for a while: only what differs then from what each section knew.
 */
function createTurnChanges(db, notifications) {
  const add = db.prepare(
    `INSERT INTO turn_changes (turn_id, known, changed_by, changed_at) VALUES (?, ?, ?, ?)
     ON CONFLICT (turn_id) DO UPDATE SET changed_by = excluded.changed_by, changed_at = excluded.changed_at`,
  );
  /** [by] is about to change these turns. */
  const note = (turns, by) => turns.forEach((t) => add.run(t.id, JSON.stringify(t), by, Date.now()));
  const noteNew = (ids, by) => ids.forEach((id) => add.run(id, null, by, Date.now()));

  /** Tells what the turns [where], on t, have become; resolves once the devices were told. */
  function tell(where, ...args) {
    const changed = db
      .prepare(`SELECT ${TURN}, t.removed, c.known, c.changed_by, c.changed_at ${EVERY_TURN} JOIN turn_changes c ON c.turn_id = t.id WHERE ${where} ORDER BY t.from_day, t.id`)
      .all(...args)
      .map((t) => ({ ...t, known: JSON.parse(t.known) }));
    const forget = db.prepare('DELETE FROM turn_changes WHERE turn_id = ?');
    changed.forEach((t) => forget.run(t.id));

    const isNew = (t) => t.known === null;
    const isGiven = (t) => !isNew(t) && t.known.section_id !== t.section_id;
    const isMoved = (t) => !isNew(t) && daysOf(t.known).join() !== daysOf(t).join();
    changed.filter((t) => !isNew(t) && (t.removed || isGiven(t) || isMoved(t))).forEach((t) => notifications.settle(turnSubject(t.id)));

    const by = changed.toSorted((a, b) => a.changed_at - b.changed_at).at(-1)?.changed_by;
    const told = [];
    const say = (sectionId, subject, title, body) => told.push(notifications.tell('turns_changed', leadersOf(db, sectionId), { title, body, url: '/tasks', subject, by }));
    const idsOf = (turns) => turns.map((t) => t.id);
    const bySection = (turns) => Object.values(Object.groupBy(turns, (t) => t.section_id));

    // One removed, as its section knew it: it may have been moved or given first.
    const removed = changed.filter((t) => t.removed && !isNew(t) && t.done_on === null && isToCome(t.known)).map((t) => ({ ...t.known, name: t.name }));
    for (const own of bySection(removed)) {
      const [{ section_id, name }] = own;
      if (own.length === 1) say(section_id, goneSubject(...idsOf(own)), `Tour supprimé : ${name}`, `Le tour ${ofSection(own[0])}, ${whenOf(own[0])}, n’est plus à faire.`);
      else say(section_id, goneSubject(...idsOf(own)), `Tours supprimés : ${name}`, `Les ${own.length} tours à venir ${ofSection(own[0])} ne sont plus à faire.`);
    }
    const kept = changed.filter((t) => !t.removed && isToCome(t));
    for (const t of kept.filter((t) => isGiven(t) && isToCome(t.known))) {
      say(t.known.section_id, goneSubject(t.id), `Tour confié à une autre section : ${t.name}`, `Le tour ${ofSection(t.known)}, ${whenOf(t.known)}, est maintenant celui ${ofSection(t)}.`);
    }
    for (const own of bySection(kept.filter((t) => isNew(t) || isGiven(t)))) {
      const [{ section_id, section, name }] = own;
      if (own.length === 1) say(section_id, turnSubject(...idsOf(own)), `Nouveau tour : ${name}`, `C’est le tour ${ofSection(own[0])}, ${whenOf(own[0])}.`);
      else say(section_id, turnSubject(...idsOf(own)), `Nouveaux tours : ${name}`, `${section} en a ${own.length}, le premier ${whenOf(own[0])}.`);
    }
    const same = kept.filter((t) => !isNew(t) && !isGiven(t));
    for (const t of same.filter(isMoved)) say(t.section_id, turnSubject(t.id), `Tour déplacé : ${t.name}`, `Le tour ${ofSection(t)}, prévu ${whenOf(t.known)}, est maintenant ${whenOf(t)}.`);
    for (const [first] of bySection(same.filter((t) => t.starts_at !== t.known.starts_at || t.ends_at !== t.known.ends_at))) {
      const hours = first.starts_at === null ? 'n’a plus d’heure fixe' : `se fait maintenant de ${first.starts_at} à ${first.ends_at}`;
      // Not turnSubject: the same turn may be moved too, and both are to read.
      say(first.section_id, `hours:${first.id}`, `Horaire changé : ${first.name}`, `Cette tâche ${hours}. Le prochain tour ${ofSection(first)} : ${whenOf(first)}.`);
    }
    return Promise.all(told);
  }

  /** Tells of the tasks no one has changed for CORRECTING_MS at [now], in Belgium. */
  async function tellDue(now) {
    const tasks = db.prepare('SELECT t.task_id, MAX(c.changed_at) AS changed_at FROM turn_changes c JOIN task_turns t ON t.id = c.turn_id GROUP BY t.task_id').all();
    for (const task of tasks) if (belgianTime(new Date(task.changed_at + CORRECTING_MS)) <= now) await tell('t.task_id = ?', task.task_id);
  }

  return { note, noteNew, tell, tellDue };
}

// Those ticked by no one for longer are left alone: the server may have been without notifications then.
const LATE_DAYS = 7;
const LATE_FOR_STAFF_DAYS = 3;

/**
 * The notifications of the turns: a section's animateurs are told the day before and on each day
 * their turn may be done, until it is, once each; then the day after it, and the unit staff later,
 * if no one ticked it. [notifications] tells them (notifications.js).
 */
export function createTaskReminders(db, notifications) {
  const changes = createTurnChanges(db, notifications);
  // A turn whose section is yet to be told of a change is not due a reminder: it may be corrected.
  const SETTLED = 'NOT EXISTS (SELECT 1 FROM turn_changes c WHERE c.turn_id = t.id)';
  const toDo = db.prepare(`SELECT ${TURN} ${TURNS} AND ${SETTLED} AND t.done_on IS NULL AND t.from_day <= ? AND t.to_day >= ? ORDER BY t.id`);
  const told = db.prepare('INSERT INTO task_reminders (turn_id, section_id, day, eve, sent_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT DO NOTHING');
  const message = (t, day, eve) => {
    const hours = t.starts_at === null ? '' : `, de ${t.starts_at} à ${t.ends_at}`;
    const once =
      t.from_day === t.to_day
        ? ''
        : day === t.to_day
          ? ' C’est le dernier jour pour la faire.'
          : ` À faire une seule fois, d’ici le ${frDay(t.to_day)} : coche « Fait » pour ne plus recevoir de rappel.`;
    return { title: `${eve ? 'Demain' : 'Aujourd’hui'} : ${t.name}`, body: `C’est le tour ${ofSection(t)}${hours}.${once}`, url: '/tasks', subject: turnSubject(t.id) };
  };

  const over = db.prepare(`SELECT ${TURN} ${TURNS} AND ${SETTLED} AND t.done_on IS NULL AND t.to_day < ? AND t.to_day >= ? ORDER BY t.id`);
  async function remindOfLate(date) {
    for (const t of over.all(date, addDays(date, -LATE_DAYS))) {
      const late = (audience, userIds, still) => {
        // Moved to other days, it may be late again.
        if (!notifications.due(`late:${t.id}:${t.to_day}:${audience}`, date)) return null;
        return notifications.tell('turn_late', userIds, { title: `En retard : ${t.name}`, body: `Le tour ${ofSection(t)}, ${whenOf(t)}, ${still}`, url: '/tasks', subject: turnSubject(t.id) });
      };
      await late('section', leadersOf(db, t.section_id), 'n’est pas coché. S’il est fait, coche « Fait ».');
      if (t.branch !== 'staff' && addDays(t.to_day, LATE_FOR_STAFF_DAYS) <= date) await late('staff', unitStaffOf(db), 'n’est toujours pas coché.');
    }
  }

  return async function remind(now) {
    await changes.tellDue(now);
    const date = now.slice(0, 10);
    const hour = now.slice(11);
    const due = [...(hour >= DAY_FROM ? [{ day: date, eve: 0 }] : []), ...(hour >= EVE_FROM ? [{ day: addDays(date, 1), eve: 1 }] : [])];
    for (const { day, eve } of due) {
      for (const turn of toDo.all(day, day).filter((t) => daysOf(t).includes(day))) {
        if (!told.run(turn.id, turn.section_id, day, eve, Date.now()).changes) continue;
        await notifications.tell('turn_reminder', leadersOf(db, turn.section_id), message(turn, day, eve));
      }
    }
    if (hour >= DAY_FROM) await remindOfLate(date);
  };
}

export function addTaskRoutes(r, db, calendar, meetings, notifications) {
  const changes = createTurnChanges(db, notifications);
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');
  const rightsOf = (user) => roomRights(db, user);
  const planner = (ctx) => {
    if (!rightsOf(ctx.user).decides) throw new HttpError(403, 'forbidden');
  };

  const turns = (where, ...args) => db.prepare(`SELECT ${TURN} ${TURNS} AND ${where} ORDER BY t.from_day, t.id`).all(...args);
  const turnOf = (ctx) => {
    const [turn] = turns('t.id = ?', readId(ctx));
    if (!turn) throw new HttpError(404, 'not_found');
    return turn;
  };
  const turnJson = (t, { leads, decides }) => {
    const own = leads(t.section_id);
    return {
      id: t.id,
      taskId: t.task_id,
      sectionId: t.section_id,
      section: t.section,
      branch: t.branch,
      fromDay: t.from_day,
      toDay: t.to_day,
      weekday: t.weekday,
      skippedDays: JSON.parse(t.skipped_days),
      doneOn: t.done_on,
      doneBy: t.done_by,
      inCalendar: calendar.receives() ? t.calendar_due === 0 : null,
      canDo: own || decides,
      canOffer: own && isToCome(t),
      // The link is its section's to pass on.
      offer: own ? t.offer : null,
    };
  };
  const taskJson = (k) => ({
    id: k.id,
    name: k.name,
    description: richTextJson(k.description),
    fixed: k.fixed_task_id === null ? null : fixedTaskJson({ ...k, id: k.fixed_task_id }),
    weekday: k.weekday,
    // An app installed before each turn had its own reads them here.
    skippedDays: JSON.parse(k.skipped_days),
    startsAt: k.starts_at,
    endsAt: k.ends_at,
  });

  /** The turn is no longer its section's to do, nor to offer. */
  const settleTurn = (id) => {
    notifications.settle(turnSubject(id));
    notifications.settle(offerSubject(id));
  };

  const tasksOf = (listed) => {
    const ids = [...new Set(listed.map((t) => t.task_id))];
    return db
      .prepare(
        `SELECT k.id, k.name, k.description, k.fixed_task_id, k.weekday, k.skipped_days, k.starts_at, k.ends_at, f.icon, f.color
         FROM tasks k LEFT JOIN fixed_tasks f ON f.id = k.fixed_task_id
         WHERE k.id IN (SELECT value FROM json_each(?)) ORDER BY k.name COLLATE NOCASE, k.id`,
      )
      .all(JSON.stringify(ids))
      .map(taskJson);
  };

  // A turn done stays four weeks after its last day, for whoever ticked the wrong one to see it.
  const DONE_SHOWN_DAYS = 28;
  r.add('GET', '/api/tasks', (ctx) => {
    const rights = rightsOf(ctx.user);
    const sections = sectionsByBranch(db);
    const led = sections.filter((s) => rights.leads(s.id));
    const listed = rights.reads ? turns('(t.done_on IS NULL OR t.to_day >= ?)', addDays(today(), -DONE_SHOWN_DAYS)) : [];
    return {
      reads: rights.reads,
      plans: rights.decides,
      sections: led.map(sectionJson),
      everySection: rights.decides ? sections.map(sectionJson) : [],
      // Those where someone else would be told of a turn offered to them.
      invitable: led.length === 0 ? [] : sections.filter((s) => leadersOf(db, s.id).some((id) => id !== ctx.user.id)).map(sectionJson),
      fixedTasks: rights.decides ? fixedTasks(db) : [],
      tasks: tasksOf(listed),
      turns: listed.map((t) => turnJson(t, rights)),
      today: today(),
      calendarLinked: calendar.receives(),
      meetingsLinked: !!meetings.linked()?.calendar_id,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  // Those over long ago too, which the page above no longer lists: for a calendar to show any month.
  r.add('GET', '/api/tasks/turns', (ctx) => {
    const rights = rightsOf(ctx.user);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    const { fromDay, toDay } = periodAsked(ctx);
    const listed = turns('t.from_day <= ? AND t.to_day >= ?', toDay, fromDay);
    return { tasks: tasksOf(listed), turns: listed.map((t) => turnJson(t, rights)) };
  });
  r.add('GET', '/api/tasks/meetings', async (ctx) => {
    if (!rightsOf(ctx.user).reads) throw new HttpError(403, 'forbidden');
    const { fromDay, toDay } = periodAsked(ctx);
    return { meetings: await meetings.between(fromDay, toDay) };
  });

  const readFixedTask = (id) => {
    const fixed = Number.isInteger(id) && db.prepare('SELECT id, name, description FROM fixed_tasks WHERE id = ?').get(id);
    if (!fixed) throw new HttpError(400, 'invalid', { field: 'fixedTaskId' });
    return fixed;
  };
  // A fixed task, or one of whoever plans it, under the name and with the description they give it.
  const readTask = (body) => {
    const { name: given, description: written = null, fixedTaskId = null, startsAt = null, endsAt = null } = body;
    const { name, description } =
      fixedTaskId === null ? { name: str(given, { min: 1, max: 60, field: 'name' }), description: readRichText(written, 'description') } : readFixedTask(fixedTaskId);
    if (startsAt !== null && !isHour(startsAt)) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if ((endsAt === null) !== (startsAt === null) || (endsAt !== null && !(isHour(endsAt) && endsAt > startsAt))) {
      throw new HttpError(400, 'invalid', { field: 'endsAt' });
    }
    return { name, description, fixedTaskId, startsAt, endsAt };
  };
  const readSectionId = (sectionId) => {
    if (!Number.isInteger(sectionId) || !db.prepare('SELECT 1 FROM sections WHERE id = ?').get(sectionId)) throw new HttpError(400, 'invalid', { field: 'sectionId' });
    return sectionId;
  };

  // The days of a period a task is done on, or a turn may be.
  const readDays = ({ weekday = null, fromDay, toDay, skippedDays = [] }) => {
    if (weekday !== null && !(Number.isInteger(weekday) && weekday >= 1 && weekday <= 7)) throw new HttpError(400, 'invalid', { field: 'weekday' });
    checkPeriod(fromDay, toDay);
    if (toDay < today()) throw new HttpError(400, 'invalid', { field: 'toDay' });
    const possible = daysBetween(fromDay, toDay, weekday);
    if (!Array.isArray(skippedDays) || !skippedDays.every((day) => possible.includes(day))) throw new HttpError(400, 'invalid', { field: 'skippedDays' });
    return { weekday, fromDay, toDay, skippedDays: [...new Set(skippedDays)].sort(), days: possible.filter((day) => !skippedDays.includes(day)) };
  };
  /** The turn whose days are [days], of those of a period but the [skippedDays]. */
  const turnOn = (days, skippedDays) => {
    const [fromDay, toDay] = [days[0], days.at(-1)];
    return { fromDay, toDay, skippedDays: JSON.stringify(skippedDays.filter((day) => day > fromDay && day < toDay)) };
  };

  // The sections take the turns one after the other, each [turnWeeks] long; or each from one of the
  // [turnStarts], the days the unit meets, to the next: the task is then done once after a meeting
  // and before the next. A turn without a day of the task's, at either end of the period or because
  // its days are skipped, is left out: the next one is still the next section's. With neither, the
  // task is done once by every section, each with a turn of its own over the whole period.
  r.add('POST', '/api/tasks', (ctx) => {
    planner(ctx);
    const { name, description, fixedTaskId, startsAt, endsAt } = readTask(ctx.body);
    const { weekday, fromDay, toDay, skippedDays, days } = readDays(ctx.body);
    const { turnWeeks = null, turnStarts = null, sectionIds } = ctx.body;
    if (turnWeeks !== null && !(Number.isInteger(turnWeeks) && turnWeeks >= 1 && turnWeeks <= MAX_TURN_WEEKS)) throw new HttpError(400, 'invalid', { field: 'turnWeeks' });
    if (turnStarts !== null && (turnWeeks !== null || !Array.isArray(turnStarts) || !turnStarts.every((day) => isDate(day) && day >= fromDay && day <= toDay))) {
      throw new HttpError(400, 'invalid', { field: 'turnStarts' });
    }
    if (!Array.isArray(sectionIds) || sectionIds.length === 0 || new Set(sectionIds).size !== sectionIds.length) throw new HttpError(400, 'invalid', { field: 'sectionIds' });
    sectionIds.forEach(readSectionId);

    // The first day of each turn, which lasts until the next one's.
    const length = turnWeeks === null ? dayNumber(toDay) - dayNumber(fromDay) + 1 : turnWeeks * 7;
    const starts = [];
    for (let start = fromDay; start <= toDay; start = addDays(start, length)) starts.push(start);
    // The period's first turn waits for no meeting.
    if (turnStarts !== null) starts.splice(0, 1, ...[...new Set([fromDay, ...turnStarts])].sort());
    const planned = starts
      .map((start, i) => days.filter((day) => day >= start && (i + 1 === starts.length || day < starts[i + 1])))
      .filter((own) => own.length > 0)
      .map((own) => turnOn(own, skippedDays));
    const added = turnWeeks === null && turnStarts === null
      ? planned.flatMap((turn) => sectionIds.map((sectionId) => ({ ...turn, sectionId })))
      : planned.map((turn, i) => ({ ...turn, sectionId: sectionIds[i % sectionIds.length] }));
    if (planned.length === 0) throw new HttpError(400, 'task_without_day');

    const id = tx(db, () => {
      const task = db
        .prepare('INSERT INTO tasks (name, description, fixed_task_id, weekday, skipped_days, starts_at, ends_at, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?) RETURNING id')
        .get(name, description, fixedTaskId, weekday, JSON.stringify(skippedDays), startsAt, endsAt, Date.now());
      const add = db.prepare('INSERT INTO task_turns (task_id, section_id, from_day, to_day, weekday, skipped_days, calendar_due, created_at) VALUES (?, ?, ?, ?, ?, ?, 1, ?) RETURNING id');
      const ids = added.map((turn) => add.get(task.id, turn.sectionId, turn.fromDay, turn.toDay, weekday, turn.skippedDays, Date.now()).id);
      changes.noteNew(ids, ctx.user.id);
      return task.id;
    });
    calendar.sendLater();
    return { status: 201, body: { id, turns: added.length } };
  });

  const changed = (where, ...args) => {
    db.prepare(`UPDATE task_turns SET calendar_due = calendar_due + 1 WHERE removed = 0 AND ${where}`).run(...args);
    calendar.sendLater();
  };

  r.add('PATCH', '/api/tasks/:id', (ctx) => {
    planner(ctx);
    const id = readId(ctx);
    const { name, description, fixedTaskId, startsAt, endsAt } = readTask(ctx.body);
    if (!db.prepare('SELECT 1 FROM tasks WHERE id = ?').get(id)) throw new HttpError(404, 'not_found');
    changes.note(turns('t.task_id = ?', id), ctx.user.id);
    db.prepare('UPDATE tasks SET name = ?, description = ?, fixed_task_id = ?, starts_at = ?, ends_at = ? WHERE id = ?').run(name, description, fixedTaskId, startsAt, endsAt, id);
    changed('task_id = ?', id);
    return { ok: true };
  });

  // A turn removed stays, for the calendar to lose its event; a task is gone with its last turn.
  const remove = (where, id, by) => {
    const removed = turns(where, id);
    if (removed.length === 0) throw new HttpError(404, 'not_found');
    changes.note(removed, by);
    db.prepare(`UPDATE task_turns AS t SET removed = 1, offer = NULL, calendar_due = calendar_due + 1 WHERE t.removed = 0 AND ${where}`).run(id);
    calendar.sendLater();
    removed.forEach((t) => notifications.settle(offerSubject(t.id)));
    return { ok: true };
  };
  r.add('DELETE', '/api/tasks/:id', (ctx) => {
    planner(ctx);
    return remove('t.task_id = ?', readId(ctx), ctx.user.id);
  });
  r.add('DELETE', '/api/tasks/turns/:id', (ctx) => {
    planner(ctx);
    return remove('t.id = ?', readId(ctx), ctx.user.id);
  });

  r.add('PATCH', '/api/tasks/turns/:id', (ctx) => {
    planner(ctx);
    const turn = turnOf(ctx);
    const sectionId = readSectionId(ctx.body.sectionId);
    changes.note([turn], ctx.user.id);
    db.prepare('UPDATE task_turns SET section_id = ?, offer = NULL WHERE id = ?').run(sectionId, turn.id);
    changed('id = ?', turn.id);
    notifications.settle(offerSubject(turn.id));
    return { ok: true };
  });

  // This turn alone, on any weekday; one done was on a day of its own, which stays among its days.
  r.add('POST', '/api/tasks/turns/:id/days', (ctx) => {
    planner(ctx);
    const before = turnOf(ctx);
    const { id } = before;
    if (before.done_on !== null) throw new HttpError(409, 'turn_done');
    const { weekday, skippedDays, days } = readDays(ctx.body);
    if (days.length === 0) throw new HttpError(400, 'task_without_day');
    const turn = turnOn(days, skippedDays);
    changes.note([before], ctx.user.id);
    db.prepare('UPDATE task_turns SET from_day = ?, to_day = ?, weekday = ?, skipped_days = ? WHERE id = ?').run(turn.fromDay, turn.toDay, weekday, turn.skippedDays, id);
    changed('id = ?', id);
    return { ok: true };
  });

  // Done on one of the turn's days, not one to come; a null day takes the tick back.
  r.add('POST', '/api/tasks/turns/:id/done', (ctx) => {
    const turn = turnOf(ctx);
    const { leads, decides } = rightsOf(ctx.user);
    if (!decides && !leads(turn.section_id)) throw new HttpError(403, 'forbidden');
    const { doneOn } = ctx.body;
    if (doneOn !== null) {
      if (!isDate(doneOn) || !daysOf(turn).includes(doneOn) || doneOn > today()) throw new HttpError(400, 'invalid', { field: 'doneOn' });
    }
    db.prepare('UPDATE task_turns SET done_on = ?, done_by = ?, offer = NULL WHERE id = ?').run(doneOn, doneOn === null ? null : ctx.user.id, turn.id);
    if (doneOn !== null) {
      notifications.markRead(turnSubject(turn.id));
      notifications.settle(offerSubject(turn.id));
    }
    changed('id = ?', turn.id);
    return { ok: true };
  });

  // The same link each time its section asks for it, until the turn is taken over, done, or the
  // offer withdrawn.
  const ownTurnToCome = (ctx) => {
    const [turn] = turnsToCome(db, 't.id = ?', readId(ctx));
    if (!turn) throw new HttpError(404, 'not_found');
    if (!rightsOf(ctx.user).leads(turn.section_id)) throw new HttpError(403, 'forbidden');
    return turn;
  };
  const offerOf = (turn) => {
    const offer = turn.offer ?? newToken();
    db.prepare('UPDATE task_turns SET offer = ? WHERE id = ?').run(offer, turn.id);
    return offer;
  };
  r.add('POST', '/api/tasks/turns/:id/offer', (ctx) => ({ offer: offerOf(ownTurnToCome(ctx)) }));
  r.add('DELETE', '/api/tasks/turns/:id/offer', (ctx) => {
    const { id } = ownTurnToCome(ctx);
    db.prepare('UPDATE task_turns SET offer = NULL WHERE id = ?').run(id);
    notifications.settle(offerSubject(id));
    return { ok: true };
  });
  // The first of the sections told that accepts takes the turn over.
  r.add('POST', '/api/tasks/turns/:id/invite', (ctx) => {
    const turn = ownTurnToCome(ctx);
    const { sectionIds } = ctx.body;
    if (!Array.isArray(sectionIds) || sectionIds.length === 0 || sectionIds.includes(turn.section_id)) throw new HttpError(400, 'invalid', { field: 'sectionIds' });
    sectionIds.forEach(readSectionId);
    notifications.tell('turn_offered', sectionIds.flatMap((id) => leadersOf(db, id)), {
      title: `Tour proposé : ${turn.name}`,
      body: `${turn.section} propose son tour à ta section, ${whenOf(turn)}. La première section qui l’accepte le reprend.`,
      url: `/tasks/offers/${offerOf(turn)}`,
      subject: offerSubject(turn.id),
      by: ctx.user.id,
    });
    return { ok: true };
  });

  const offered = (ctx) => {
    const [turn] = turnsToCome(db, 't.offer = ?', ctx.params.token);
    if (!turn) throw new HttpError(404, 'offer_gone');
    return turn;
  };
  // What whoever opens the link reads: the turn offered, and, for the other sections they lead,
  // the turns one of which may be given in return.
  r.add('GET', '/api/tasks/offers/:token', (ctx) => {
    const turn = offered(ctx);
    const rights = rightsOf(ctx.user);
    const others = sectionsByBranch(db).filter((s) => rights.leads(s.id) && s.id !== turn.section_id);
    const theirs = turnsToCome(db, 't.section_id IN (SELECT value FROM json_each(?))', JSON.stringify(others.map((s) => s.id)));
    return {
      turn: turnJson(turn, rights),
      own: rights.leads(turn.section_id),
      sections: others.map(sectionJson),
      turns: theirs.map((t) => turnJson(t, rights)),
      tasks: tasksOf([turn, ...theirs]),
    };
  });

  // The section that accepts takes the turn over, and gives one of its own in return if it names
  // one: done at once, as both agreed when the link was passed on.
  r.add('POST', '/api/tasks/offers/:token', (ctx) => {
    const { sectionId, turnId } = ctx.body;
    const rights = rightsOf(ctx.user);
    const [turn, given] = tx(db, () => {
      const turn = offered(ctx);
      if (!rights.leads(sectionId)) throw new HttpError(403, 'forbidden');
      if (sectionId === turn.section_id) throw new HttpError(400, 'invalid', { field: 'sectionId' });
      const move = db.prepare('UPDATE task_turns SET section_id = ?, offer = NULL, calendar_due = calendar_due + 1 WHERE id = ?');
      let given = null;
      if (turnId !== null) {
        [given] = Number.isInteger(turnId) ? turnsToCome(db, 't.id = ? AND t.section_id = ?', turnId, sectionId) : [];
        if (!given) throw new HttpError(400, 'invalid', { field: 'turnId' });
      }
      // What the unit staff had just changed in them is told first: the exchange starts from there.
      changes.tell('t.id IN (?, ?)', turn.id, given && given.id);
      if (given) move.run(turn.section_id, given.id);
      move.run(sectionId, turn.id);
      return [turn, given];
    });
    calendar.sendLater();
    settleTurn(turn.id);
    if (given) settleTurn(given.id);
    const { name } = db.prepare('SELECT name FROM sections WHERE id = ?').get(sectionId);
    const inReturn = given ? ` En retour, ${turn.section} fait « ${given.name} », ${whenOf(given)}.` : '';
    const body = `${name} reprend le tour ${ofSection(turn)}, ${whenOf(turn)} (accepté par ${ctx.user.name}).${inReturn}`;
    // Not turnSubject: the turn is no longer this section's, whatever becomes of it.
    notifications.tell('offer_taken', leadersOf(db, turn.section_id), { title: `Échange accepté : ${turn.name}`, body, url: '/tasks', subject: `taken:${turn.id}`, by: ctx.user.id });
    notifications.tell('turns_changed', leadersOf(db, sectionId), { title: `Nouveau tour : ${turn.name}`, body, url: '/tasks', subject: turnSubject(turn.id), by: ctx.user.id });
    return { ok: true };
  });
}
