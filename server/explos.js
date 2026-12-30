import { isDeepStrictEqual } from 'node:util';
import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { leadersOf, membersOf, postsOf } from './desk.js';
import { belgianNow, belgianTime, frDay } from './calendar.js';
import { scoutYearOf } from './receipts.js';
import { roomRights, sectionsByBranch } from './rooms.js';

const MAX_ID = Number.MAX_SAFE_INTEGER;
/** The branches of the animés younger than the pionniers, whose sections take them in. */
const HOSTS = ['baladins', 'louveteaux', 'eclaireurs'];
/** What a pionnier explores a section at: neither its soupers, nor the « Veillée de Noël », nor anything else. */
const KINDS = ['meeting', 'weekend', 'camp'];
// A stay is a few activities; a scout year has some forty meetings.
const MAX_MEETINGS = 40;
const MAX_FEEDBACK = 4000;

const today = () => belgianNow().slice(0, 10);
const toCome = (meetings, day) => meetings.filter((m) => m.toDay > day);
/** Where an explo stands: done once the last of its meetings is over, undated once the schedule holds none of them any more. */
const stateOf = (meetings, day) => (!meetings.length ? 'undated' : toCome(meetings, day).length ? 'planned' : 'done');
/** « le 04/10/2026 », « à 3 activités, dès le 04/10/2026 ». */
const whenOf = (meetings) => (meetings.length === 1 ? `le ${frDay(meetings[0].fromDay)}` : `à ${meetings.length} activités, dès le ${frDay(meetings[0].fromDay)}`);

/**
 * The explos of the pionniers: their stays in the sections of the younger branches, where they learn
 * to lead. An explo is a pionnier in a section, at some of its activities of the schedule
 * (schedule.js). The aim is every branch, then every section. The animateurs of the pionniers plan
 * those of their own, the unit staff and the administrators anyone's; the animateurs, the Route and
 * the unit staff read them. The animateurs of the section that takes a pionnier in write how it
 * went, which they, the pionnier's animateurs and the unit staff read.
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
         WHERE a.from_day >= ? AND a.kind IN (SELECT value FROM json_each(?)) ORDER BY a.from_day, a.starts_at, a.id`,
      )
      .all(fromDay, JSON.stringify(KINDS));
    for (const { section_id: sectionId, ...activity } of rows) {
      if (!sectionIds.has(sectionId)) continue;
      if (!held.has(activity.id)) held.set(activity.id, { ...activity, sectionIds: [] });
      held.get(activity.id).sectionIds.push(sectionId);
    }
    return [...held.values()];
  };

  /**
   * The activities an explo is to hold from now on, among the meetings, weekends and camps of its
   * section; one it holds already stays its own whatever the schedule made of it since. A pionnier
   * is at an activity in one section.
   */
  const readActivityIds = (v, { personId, sectionId, exploId = 0 }) => {
    if (!Array.isArray(v) || v.length > MAX_MEETINGS || new Set(v).size !== v.length || !v.every(Number.isSafeInteger)) throw new HttpError(400, 'invalid', { field: 'activityIds' });
    const known = db.prepare(
      `SELECT 1 FROM schedule_activities a WHERE a.id = ?
         AND (a.kind IN (SELECT value FROM json_each(?)) AND EXISTS (SELECT 1 FROM schedule_activity_sections x WHERE x.activity_id = a.id AND x.section_id = ?)
         OR EXISTS (SELECT 1 FROM explo_meetings m WHERE m.activity_id = a.id AND m.explo_id = ?))`,
    );
    if (!v.every((id) => known.get(id, JSON.stringify(KINDS), sectionId, exploId))) throw new HttpError(400, 'invalid', { field: 'activityIds' });
    const elsewhere = db.prepare('SELECT 1 FROM explo_meetings m JOIN explos e ON e.id = m.explo_id WHERE m.activity_id = ? AND e.person_id = ? AND e.id <> ?');
    if (v.some((id) => elsewhere.get(id, personId, exploId))) throw new HttpError(409, 'explo_meeting_taken');
    return v;
  };
  const addMeetings = (exploId, activityIds) => {
    for (const id of activityIds) db.prepare('INSERT INTO explo_meetings (explo_id, activity_id) VALUES (?, ?) ON CONFLICT DO NOTHING').run(exploId, id);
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
        pionniers: membersOf(db, s.id, true).map((p) => {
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

  r.add('POST', '/api/explos', (ctx) => {
    const rights = rightsOf(ctx);
    const personId = int(ctx.body.personId, 1, MAX_ID, 'personId');
    if (!postsOf(db, personId).length) throw new HttpError(404, 'not_found');
    if (!plans(rights, personId)) throw new HttpError(403, 'forbidden');
    const sectionId = ctx.body.sectionId;
    if (!hostSections().some((s) => s.id === sectionId)) throw new HttpError(400, 'invalid', { field: 'sectionId' });
    const activityIds = readActivityIds(ctx.body.activityIds, { personId, sectionId });
    if (!activityIds.length) throw new HttpError(400, 'invalid', { field: 'activityIds' });
    const id = tx(db, () => {
      const made = db.prepare('INSERT INTO explos (person_id, section_id, created_at) VALUES (?, ?, ?) RETURNING id').get(personId, sectionId, Date.now());
      addMeetings(made.id, activityIds);
      return made.id;
    });
    tellHosts(ctx, { id, person_id: personId, section_id: sectionId }, []);
    return { status: 201, body: { id } };
  });

  // The meetings that left the schedule stay those of the explo: only those it still holds change.
  r.add('PATCH', '/api/explos/:id', (ctx) => {
    const explo = exploOf(ctx);
    planner(ctx, explo);
    const activityIds = readActivityIds(ctx.body.activityIds, { personId: explo.person_id, sectionId: explo.section_id, exploId: explo.id });
    if (!activityIds.length && explo.meetings.every((m) => m.activityId !== null)) throw new HttpError(400, 'invalid', { field: 'activityIds' });
    tx(db, () => {
      db.prepare('DELETE FROM explo_meetings WHERE explo_id = ? AND activity_id IS NOT NULL AND activity_id NOT IN (SELECT value FROM json_each(?))').run(explo.id, JSON.stringify(activityIds));
      addMeetings(explo.id, activityIds);
    });
    tellHosts(ctx, explo, explo.meetings);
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
        by: ctx.user.id,
      });
    }
    return { ok: true };
  });
}
