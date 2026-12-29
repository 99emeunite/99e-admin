import { HttpError, int, str } from './http.js';
import { isDate } from './compta.js';
import { LED, currentYearId } from './desk.js';
import { belgianNow } from './calendar.js';
import { roomRights, sectionsByBranch } from './rooms.js';

const MAX_ID = Number.MAX_SAFE_INTEGER;
/**
 * How an animateur's path starts: a T1, the pi-days a pionnier of the last year follows in its
 * place, or an equivalence to the brevet, which leads straight to the T2.
 */
const STARTS = ['t1', 'pi_days', 'equivalence'];
/** What each path is made of: the animateurs', and the unit staff's own. The bûchettes end both. */
const TRACKS = {
  leader: [...STARTS, 't2', 't3', 'tu', 'camp', 'brevet'],
  unit: ['bon_to_go', 'janu', 'relais'],
};
const KINDS = [...TRACKS.leader, ...TRACKS.unit, 'buchettes', 'other'];
/** Noted once for a member, a start whichever it is. */
const once = (kind) => (STARTS.includes(kind) ? STARTS : ['t2', 't3', 'brevet', 'bon_to_go', 'buchettes'].includes(kind) ? [kind] : null);
const TUS = 2;
// Les Scouts: a camp of 10 days is the whole practical training, one of 6 to 9 days half of it.
const [CAMP_DAYS, LONG_CAMP_DAYS, MAX_CAMP_DAYS] = [6, 10, 62];
/** The brevet asks for a whole path within three years of its T1 or pi-days. */
const BREVET_YEARS = 3;
// Les Scouts, for the unit staff: four relais, then « en plus » a second JANU or two more relais.
const [RELAIS, MORE_RELAIS] = [4, 2];

const today = () => belgianNow().slice(0, 10);
// A 29 February has no day three years later: the 28th then.
const yearsLater = (day, years) => {
  const later = `${Number(day.slice(0, 4)) + years}${day.slice(4)}`;
  return isDate(later) ? later : `${later.slice(0, 8)}28`;
};

/**
 * Where an animateur's path stands, from the steps done by date: what is still [missing] of it,
 * the day the brevet asks for it whole, and the day it was.
 */
function leaderPath(done) {
  const first = (kind) => done.find((s) => s.kind === kind);
  const start = done.find((s) => STARTS.includes(s.kind));
  const tus = done.filter((s) => s.kind === 'tu').slice(0, TUS);
  const camps = done.filter((s) => s.kind === 'camp');
  const long = camps.find((c) => c.days >= LONG_CAMP_DAYS);
  const practisedOn = [long?.day, camps[1]?.day].filter(Boolean).sort()[0];
  const missing = [
    ...(start ? [] : ['t1']),
    ...['t2', 't3'].filter((kind) => !first(kind)),
    ...Array(TUS - tus.length).fill('tu'),
    ...(practisedOn ? [] : [camps.length ? 'second_camp' : 'camp']),
  ];
  return {
    missing,
    brevetBy: start && start.kind !== 'equivalence' ? yearsLater(start.day, BREVET_YEARS) : null,
    completedOn: missing.length ? null : [start, first('t2'), first('t3'), ...tus].map((s) => s.day).concat(practisedOn).sort().at(-1),
  };
}

/** The same for the unit staff's path, which leads to no brevet: a « Bon to go » day, a JANU, four relais, and more of either. */
function unitPath(done) {
  const bonToGo = done.find((s) => s.kind === 'bon_to_go');
  const janus = done.filter((s) => s.kind === 'janu');
  const relais = done.filter((s) => s.kind === 'relais');
  const moreOn = [janus[1]?.day, relais[RELAIS + MORE_RELAIS - 1]?.day].filter(Boolean).sort()[0];
  const missing = [
    ...(bonToGo ? [] : ['bon_to_go']),
    ...(janus.length ? [] : ['janu']),
    ...Array(Math.max(0, RELAIS - relais.length)).fill('relais'),
    ...(moreOn ? [] : [relais.length > RELAIS ? 'more_relais' : 'more']),
  ];
  return {
    missing,
    brevetBy: null,
    completedOn: missing.length ? null : [bonToGo.day, janus[0].day, relais[RELAIS - 1].day, moreOn].sort().at(-1),
  };
}
const PATHS = { leader: leaderPath, unit: unitPath };

/**
 * The training paths Les Scouts lay out, and the other trainings followed: the animateurs' (T1 or
 * pi-days, T2, T3, two TU and the camps, then the brevet and the bûchettes) and the unit staff's
 * (a « Bon to go » day, the JANU and the relais, then the bûchettes). A member has the path of what
 * they are in the scout year under way, and the other one once a step of it is noted. The
 * animateurs, the Route and the unit staff read everyone's; each notes their own, the unit staff
 * and the administrators anyone's, and the animateurs of the pionniers the pi-days of their
 * pionniers.
 */
export function addTrainingRoutes(r, db) {
  const rightsOf = (ctx) => {
    const rights = roomRights(db, ctx.user);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    return rights;
  };
  const meOf = (ctx) => db.prepare('SELECT id FROM people WHERE user_id = ?').get(ctx.user.id)?.id ?? null;
  /** The members of a section in the scout year under way, its animateurs or those they lead, by name. */
  const membersOf = (sectionId, led) =>
    db
      .prepare(
        `SELECT DISTINCT p.id, p.first_name || ' ' || p.last_name AS name
         FROM people p JOIN memberships m ON m.person_id = p.id
         WHERE m.section_id = ? AND m.scout_year_id = ? AND (m.function = ?) = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
      )
      .all(sectionId, currentYearId(db), LED, led ? 1 : 0);
  const stepsOf = (personId) => db.prepare('SELECT id, kind, day, days, title FROM training_steps WHERE person_id = ? ORDER BY day, id').all(personId);
  /** The pionniers sections a member is led in, in the scout year under way. */
  const postsOf = (personId) =>
    db
      .prepare(
        `SELECT m.section_id FROM memberships m JOIN sections s ON s.id = m.section_id
         WHERE m.person_id = ? AND m.scout_year_id = ? AND m.function = ? AND s.branch = 'pionniers'`,
      )
      .all(personId, currentYearId(db), LED)
      .map((m) => m.section_id);
  const leadsSomewhere = (personId) =>
    !!db.prepare('SELECT 1 FROM memberships WHERE person_id = ? AND scout_year_id = ? AND function <> ?').get(personId, currentYearId(db), LED);

  /** Refuses whoever may not note [kinds] for the member [personId], who has a path or pi-days to follow. */
  const mayNote = (ctx, personId, kinds) => {
    const rights = rightsOf(ctx);
    const posts = postsOf(personId);
    const leader = leadsSomewhere(personId);
    if (!leader && !posts.length) throw new HttpError(404, 'not_found');
    const piDays = kinds.every((kind) => kind === 'pi_days');
    if (!leader && !piDays) throw new HttpError(400, 'invalid', { field: 'kind' });
    const may = rights.decides || (leader && personId === meOf(ctx)) || (piDays && posts.some(rights.leads));
    if (!may) throw new HttpError(403, 'forbidden');
  };
  const readStep = (b) => {
    if (!KINDS.includes(b.kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    if (!isDate(b.day)) throw new HttpError(400, 'invalid', { field: 'day' });
    return [
      b.kind,
      b.day,
      b.kind === 'camp' ? int(b.days, CAMP_DAYS, MAX_CAMP_DAYS, 'days') : null,
      b.kind === 'other' ? str(b.title, { min: 1, max: 100, field: 'title' }) : null,
    ];
  };
  const refuseTwice = (personId, kind, but = 0) => {
    const kinds = once(kind);
    if (kinds && db.prepare(`SELECT 1 FROM training_steps WHERE person_id = ? AND id <> ? AND kind IN (${kinds.map(() => '?')})`).get(personId, but, ...kinds)) {
      throw new HttpError(409, 'training_step_noted');
    }
  };
  const stepOf = (ctx) => {
    const step = db.prepare('SELECT id, person_id, kind FROM training_steps WHERE id = ?').get(int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!step) throw new HttpError(404, 'not_found');
    return step;
  };

  r.add('GET', '/api/trainings', (ctx) => {
    const rights = roomRights(db, ctx.user);
    const me = meOf(ctx);
    const day = today();
    if (!rights.reads) return { reads: false, linked: me !== null, today: day, me: null, sections: [], people: [] };
    const people = new Map();
    const sections = sectionsByBranch(db).map((s) => {
      const leaders = membersOf(s.id, false);
      const track = s.branch === 'staff' ? 'unit' : 'leader';
      for (const p of leaders) people.set(p.id, { ...p, tracks: [...(people.get(p.id)?.tracks ?? []), track] });
      const notes = rights.decides || rights.leads(s.id);
      const piDays = s.branch === 'pionniers' ? membersOf(s.id, true).map((p) => ({ ...p, step: stepsOf(p.id).find((step) => step.kind === 'pi_days') })) : [];
      return {
        id: s.id,
        name: s.name,
        track,
        leaderIds: leaders.map((p) => p.id),
        piDays:
          s.branch === 'pionniers'
            ? {
                notes,
                noted: piDays.filter((p) => p.step).map((p) => ({ id: p.step.id, personId: p.id, name: p.name, day: p.step.day })),
                pionniers: notes ? piDays.filter((p) => !p.step).map((p) => ({ id: p.id, name: p.name })) : [],
              }
            : null,
      };
    });
    return {
      reads: true,
      linked: me !== null,
      today: day,
      me: people.has(me) ? me : null,
      sections,
      people: [...people.values()].map((p) => {
        const steps = stepsOf(p.id);
        // A step to come counts for nothing yet.
        const done = steps.filter((step) => step.day <= day);
        return {
          id: p.id,
          name: p.name,
          canWrite: rights.decides || p.id === me,
          steps,
          paths: Object.keys(TRACKS)
            .filter((track) => p.tracks.includes(track) || steps.some((step) => TRACKS[track].includes(step.kind)))
            .map((track) => ({ track, ...PATHS[track](done) })),
        };
      }),
    };
  });

  r.add('POST', '/api/trainings/people/:id/steps', (ctx) => {
    const personId = int(ctx.params.id, 1, MAX_ID, 'id');
    const step = readStep(ctx.body);
    mayNote(ctx, personId, [step[0]]);
    refuseTwice(personId, step[0]);
    const made = db.prepare('INSERT INTO training_steps (person_id, kind, day, days, title, created_at) VALUES (?, ?, ?, ?, ?, ?) RETURNING id').get(personId, ...step, Date.now());
    return { status: 201, body: { id: made.id } };
  });

  r.add('PATCH', '/api/trainings/steps/:id', (ctx) => {
    const before = stepOf(ctx);
    const step = readStep(ctx.body);
    mayNote(ctx, before.person_id, [before.kind, step[0]]);
    refuseTwice(before.person_id, step[0], before.id);
    db.prepare('UPDATE training_steps SET kind = ?, day = ?, days = ?, title = ? WHERE id = ?').run(...step, before.id);
    return { ok: true };
  });

  r.add('DELETE', '/api/trainings/steps/:id', (ctx) => {
    const step = stepOf(ctx);
    mayNote(ctx, step.person_id, [step.kind]);
    db.prepare('DELETE FROM training_steps WHERE id = ?').run(step.id);
    return { ok: true };
  });
}
