import { isDeepStrictEqual } from 'node:util';
import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { ledOf, leadersOf, postsOf } from './desk.js';
import { belgianNow, belgianTime, frDay } from './calendar.js';
import { scoutYearOf } from './receipts.js';
import { roomRights, sectionsByBranch } from './rooms.js';

const MAX_ID = Number.MAX_SAFE_INTEGER;
/** The branches of the animés younger than the pionniers, whose sections take them in. */
const HOSTS = ['baladins', 'louveteaux', 'eclaireurs'];
/** What a pionnier explores a section at: neither its soupers, nor the « Veillée de Noël », nor anything else. */
const KINDS = ['meeting', 'weekend', 'camp'];
const MAX_FEEDBACK = 4000;

const today = () => belgianNow().slice(0, 10);
const toCome = (meetings, day) => meetings.filter((m) => m.toDay > day);
/** Where an explo stands: done once the last of its meetings is over, undated once the schedule holds none of them any more. */
const stateOf = (meetings, day) => (!meetings.length ? 'undated' : toCome(meetings, day).length ? 'planned' : 'done');
/** « le 04/10/2026 », « à 3 activités, dès le 04/10/2026 ». */
const whenOf = (meetings) => (meetings.length === 1 ? `le ${frDay(meetings[0].fromDay)}` : `à ${meetings.length} activités, dès le ${frDay(meetings[0].fromDay)}`);

/** Whether what is told of an explo still holds, for addNotificationRoutes. */
export const exploNews = (db) => ({
  // One cancelled may be gone: it is read until the last day it was for, which its subject ends with.
  explo_planned: ([id], subject, toldAt) =>
    subject.startsWith('explo_off:')
      ? subject.split(':')[2] > today()
      : !!db
          .prepare(
            `SELECT 1 FROM explos e JOIN explo_meetings m ON m.explo_id = e.id LEFT JOIN schedule_activities a ON a.id = m.activity_id
             WHERE e.id = ? AND e.created_at <= ? AND COALESCE(a.to_day, m.to_day) > ?`,
          )
          .get(id, toldAt, today()),
  explo_feedback: ([id], _subject, toldAt) => !!db.prepare('SELECT 1 FROM explos WHERE id = ? AND created_at <= ? AND feedback IS NOT NULL').get(id, toldAt),
});

/** The pionniers who explore a section at an activity of the schedule, by name, each with that section. */
export const explorersAt = (db, activityId) =>
  db
    .prepare(
      `SELECT e.section_id AS sectionId, p.id, p.first_name || ' ' || p.last_name AS name, p.totem
       FROM explo_meetings m JOIN explos e ON e.id = m.explo_id JOIN people p ON p.id = e.person_id
       WHERE m.activity_id = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
    )
    .all(activityId);

/**
 * The explos of the pionniers: their stays in the sections of the younger branches, where they learn
 * to lead. An explo is a pionnier in a section during a scout year, at some of its meetings,
 * weekends and camps of the schedule (schedule.js). The aim is every branch, then every section.
 * The animateurs of the pionniers plan those of their own, the unit staff and the administrators
 * anyone's, from an activity: who explores which section there. The animateurs, the Route and the
 * unit staff read them. The animateurs of the section that takes a pionnier in write how it went,
 * which they, the pionnier's animateurs and the unit staff read.
 */
export function addExploRoutes(r, db, notifications) {
  const rightsOf = (ctx) => {
    const rights = roomRights(db, ctx.user);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    return rights;
  };
  const hostSections = () => sectionsByBranch(db).filter((s) => HOSTS.includes(s.branch));
  const nameOf = (personId) => db.prepare(`SELECT first_name || ' ' || last_name AS name FROM people WHERE id = ?`).get(personId).name;

  /** The meetings of an explo by date, each as the schedule has it now, or as it was when it left it. */
  const meetingsOf = (exploId) =>
    db
      .prepare(
        `SELECT m.activity_id AS activityId, COALESCE(a.from_day, m.from_day) AS fromDay, COALESCE(a.to_day, m.to_day) AS toDay,
           COALESCE(a.starts_at, m.starts_at) AS startsAt, COALESCE(a.ends_at, m.ends_at) AS endsAt, COALESCE(a.title, m.title) AS title
         FROM explo_meetings m LEFT JOIN schedule_activities a ON a.id = m.activity_id WHERE m.explo_id = ? ORDER BY fromDay, startsAt, m.id`,
      )
      .all(exploId);
  const explos = (where, ...args) =>
    db
      .prepare(
        `SELECT e.id, e.person_id, e.section_id, e.feedback, e.feedback_at, u.name AS feedback_by
         FROM explos e LEFT JOIN users u ON u.id = e.feedback_by WHERE ${where} ORDER BY e.id`,
      )
      .all(...args)
      .map((e) => ({ ...e, meetings: meetingsOf(e.id) }));
  const exploOf = (ctx) => {
    const [explo] = explos('e.id = ?', int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!explo) throw new HttpError(404, 'not_found');
    return explo;
  };
  const plans = (rights, personId) => rights.decides || postsOf(db, personId).some(rights.leads);
  const hosts = (rights, explo) => rights.decides || rights.leads(explo.section_id);
  const planner = (ctx, explo) => {
    if (!plans(rightsOf(ctx), explo.person_id)) throw new HttpError(403, 'forbidden');
  };
  const exploJson = (e, rights, day) => {
    const [mine, theirs] = [plans(rights, e.person_id), hosts(rights, e)];
    return {
      id: e.id,
      personId: e.person_id,
      sectionId: e.section_id,
      state: stateOf(e.meetings, day),
      meetings: e.meetings,
      canPlan: mine,
      canEvaluate: theirs && e.meetings.some((m) => m.fromDay <= day),
      evaluated: e.feedback !== null,
      feedback: e.feedback !== null && (mine || theirs) ? { text: e.feedback, by: e.feedback_by, on: belgianTime(new Date(e.feedback_at)).slice(0, 10) } : null,
    };
  };

  /** The meetings, weekends and camps of the schedule since [fromDay], each for those of the sections that take pionniers in. */
  const hostActivities = (fromDay) => {
    const sectionIds = new Set(hostSections().map((s) => s.id));
    const held = new Map();
    const rows = db
      .prepare(
        `SELECT a.id, a.from_day AS fromDay, a.to_day AS toDay, a.starts_at AS startsAt, a.ends_at AS endsAt, a.title, x.section_id
         FROM schedule_activities a JOIN schedule_activity_sections x ON x.activity_id = a.id
         WHERE a.from_day >= ? AND NOT a.draft AND a.kind IN (SELECT value FROM json_each(?)) ORDER BY a.from_day, a.starts_at, a.id`,
      )
      .all(fromDay, JSON.stringify(KINDS));
    for (const { section_id: sectionId, ...activity } of rows) {
      if (!sectionIds.has(sectionId)) continue;
      if (!held.has(activity.id)) held.set(activity.id, { ...activity, sectionIds: [] });
      held.get(activity.id).sectionIds.push(sectionId);
    }
    return [...held.values()];
  };

  const sectionName = (explo) => db.prepare('SELECT name FROM sections WHERE id = ?').get(explo.section_id).name;
  /**
   * Tells the animateurs of the section an explo is in, but the one who changed it, that the
   * meetings to come are no longer those it had [before].
   */
  const tellHosts = (ctx, explo, before) => {
    const day = today();
    const [was, is] = [toCome(before, day), toCome(meetingsOf(explo.id), day)];
    if (isDeepStrictEqual(was, is)) return;
    const name = nameOf(explo.person_id);
    notifications.tell('explo_planned', leadersOf(db, explo.section_id), {
      title: `${!is.length ? 'Explo annulée' : was.length ? 'Explo modifiée' : 'Explo'} : ${name} (${sectionName(explo)})`,
      body: is.length ? `${name} vient en explo dans ta section ${whenOf(is)}.` : `${name} ne vient plus en explo dans ta section.`,
      url: '/explos',
      subject: is.length ? `explo:${explo.id}` : `explo_off:${explo.id}:${was.map((m) => m.toDay).sort().at(-1)}`,
      by: ctx.user.id,
    });
  };

  r.add('GET', '/api/explos', (ctx) => {
    const rights = roomRights(db, ctx.user);
    const day = today();
    const linked = !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id);
    if (!rights.reads) return { reads: false, linked, today: day, hosts: [], postes: [], explos: [], activities: [] };
    const sections = hostSections();
    const shown = new Map();
    const postes = sectionsByBranch(db)
      .filter((s) => s.branch === 'pionniers')
      .map((s) => ({
        id: s.id,
        name: s.name,
        plans: rights.decides || rights.leads(s.id),
        pionniers: ledOf(db, s).map((p) => {
          const theirs = explos('e.person_id = ?', p.id).map((e) => exploJson(e, rights, day));
          for (const e of theirs) shown.set(e.id, e);
          const explored = new Set(theirs.filter((e) => e.state === 'done').map((e) => e.sectionId));
          return {
            ...p,
            // A branch is explored once one of its sections is.
            missing: {
              branches: HOSTS.filter((branch) => sections.some((h) => h.branch === branch) && !sections.some((h) => h.branch === branch && explored.has(h.id))),
              sectionIds: sections.filter((h) => !explored.has(h.id)).map((h) => h.id),
            },
          };
        }),
      }));
    return {
      reads: true,
      linked,
      today: day,
      hosts: sections.map((s) => ({ id: s.id, name: s.name, branch: s.branch, led: rights.leads(s.id) })),
      postes,
      explos: [...shown.values()].sort((a, b) => a.id - b.id),
      // A pionnier is one for two years: what they did the year before is noted too.
      activities: postes.some((p) => p.plans) ? hostActivities(`${scoutYearOf(day) - 1}-09-01`) : [],
    };
  });

  // Who explores which section at an activity, among the pionniers the member plans for: the others
  // stay where they are. A pionnier joins their explo of the scout year in the section, or one left
  // without activity, and leaves an explo that then holds nothing with it.
  r.add('PATCH', '/api/explos/activities/:id', (ctx) => {
    const rights = rightsOf(ctx);
    const activity = db
      .prepare('SELECT id, from_day FROM schedule_activities WHERE id = ? AND NOT draft AND kind IN (SELECT value FROM json_each(?))')
      .get(int(ctx.params.id, 1, MAX_ID, 'id'), JSON.stringify(KINDS));
    if (!activity) throw new HttpError(404, 'not_found');
    const { pionniers } = ctx.body;
    if (!Array.isArray(pionniers) || !pionniers.every((p) => Number.isSafeInteger(p?.personId)) || new Set(pionniers.map((p) => p.personId)).size !== pionniers.length) {
      throw new HttpError(400, 'invalid', { field: 'pionniers' });
    }
    for (const { personId } of pionniers) {
      if (!postsOf(db, personId).length) throw new HttpError(404, 'not_found');
      if (!plans(rights, personId)) throw new HttpError(403, 'forbidden');
    }
    const planned = sectionsByBranch(db)
      .filter((s) => s.branch === 'pionniers' && (rights.decides || rights.leads(s.id)))
      .flatMap((s) => ledOf(db, s).map((p) => p.id));
    if (!planned.length) throw new HttpError(403, 'forbidden');
    const there = new Map(explos('EXISTS (SELECT 1 FROM explo_meetings m WHERE m.explo_id = e.id AND m.activity_id = ?)', activity.id).map((e) => [e.person_id, e]));
    const offered = new Set(db.prepare('SELECT section_id FROM schedule_activity_sections WHERE activity_id = ?').all(activity.id).map((x) => x.section_id));
    const hostIds = new Set(hostSections().map((s) => s.id));
    const placed = new Map(pionniers.map((p) => [p.personId, p.sectionId]));
    for (const [personId, sectionId] of placed) {
      // Where they are already, whatever the schedule made of the activity since.
      if (there.get(personId)?.section_id !== sectionId && !(hostIds.has(sectionId) && offered.has(sectionId))) throw new HttpError(400, 'invalid', { field: 'pionniers' });
    }
    const year = scoutYearOf(activity.from_day);
    const changed = tx(db, () => {
      const touched = [];
      for (const personId of new Set(planned)) {
        const [from, sectionId] = [there.get(personId), placed.get(personId)];
        if (from?.section_id === sectionId) continue;
        if (from) {
          touched.push(from);
          db.prepare('DELETE FROM explo_meetings WHERE explo_id = ? AND activity_id = ?').run(from.id, activity.id);
          if (from.meetings.length === 1) {
            if (from.feedback !== null) throw new HttpError(409, 'explo_evaluated', { name: nameOf(personId) });
            db.prepare('DELETE FROM explos WHERE id = ?').run(from.id);
          }
        }
        if (sectionId === undefined) continue;
        const theirs = explos('e.person_id = ? AND e.section_id = ?', personId, sectionId);
        const explo =
          theirs.find((e) => e.meetings.some((m) => scoutYearOf(m.fromDay) === year)) ??
          theirs.find((e) => !e.meetings.length) ??
          { ...db.prepare('INSERT INTO explos (person_id, section_id, created_at) VALUES (?, ?, ?) RETURNING id, person_id, section_id').get(personId, sectionId, Date.now()), meetings: [] };
        touched.push(explo);
        db.prepare('INSERT INTO explo_meetings (explo_id, activity_id) VALUES (?, ?)').run(explo.id, activity.id);
      }
      return touched;
    });
    for (const explo of changed) tellHosts(ctx, explo, explo.meetings);
    return { ok: true };
  });

  r.add('DELETE', '/api/explos/:id', (ctx) => {
    const explo = exploOf(ctx);
    planner(ctx, explo);
    db.prepare('DELETE FROM explos WHERE id = ?').run(explo.id);
    tellHosts(ctx, explo, explo.meetings);
    return { ok: true };
  });

  // An empty text takes the feedback away.
  r.add('PATCH', '/api/explos/:id/feedback', (ctx) => {
    const explo = exploOf(ctx);
    if (!hosts(rightsOf(ctx), explo)) throw new HttpError(403, 'forbidden');
    const day = today();
    if (!explo.meetings.some((m) => m.fromDay <= day)) throw new HttpError(409, 'explo_to_come');
    const text = str(ctx.body.text, { max: MAX_FEEDBACK, field: 'text' });
    if (text === (explo.feedback ?? '')) return { ok: true };
    if (!text) db.prepare('UPDATE explos SET feedback = NULL, feedback_by = NULL, feedback_at = NULL WHERE id = ?').run(explo.id);
    else {
      db.prepare('UPDATE explos SET feedback = ?, feedback_by = ?, feedback_at = ? WHERE id = ?').run(text, ctx.user.id, Date.now(), explo.id);
      const name = nameOf(explo.person_id);
      notifications.tell('explo_feedback', postsOf(db, explo.person_id).flatMap((id) => leadersOf(db, id)), {
        title: `Retour d’explo : ${name}`,
        body: `${sectionName(explo)} a écrit son retour sur l’explo de ${name}.`,
        url: '/explos',
        subject: `feedback:${explo.id}`,
        by: ctx.user.id,
      });
    }
    return { ok: true };
  });
}
