import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { isDate } from './compta.js';
import { LED, currentYearId, listBySection } from './desk.js';
import { addDays, belgianNow, dayNumber } from './calendar.js';
import { explorersAt } from './explos.js';
import { scoutYearOf } from './receipts.js';
import { readRichText, richTextJson } from './rich-text.js';
import { roomRights, sectionsByBranch } from './rooms.js';
import { isHour } from './tasks.js';

// The two months of the summer holidays.
const MAX_DAYS = 62;
const MAX_ID = Number.MAX_SAFE_INTEGER;
const WAYS = ['outward', 'homeward'];
const JOURNEY_MODES = ['parents', 'train', 'coach'];
// What a PASS ties an activity to, as the labels of Les Scouts' « Créez votre PASS » name them: an
// element of the scout method, an aim of the educational ambition and scout values.
const PASS = {
  method: ['relationship', 'action', 'small_group', 'discovery', 'adherence', 'symbolism', 'nature', 'community'],
  ambition: ['confident', 'sociable', 'autonomous', 'inner', 'partner', 'critical', 'balanced'],
};
const VALUES = ['trust', 'welcome', 'equity', 'fraternity', 'curiosity', 'commitment', 'justice', 'optimism', 'fulfilment', 'solidarity', 'responsibility', 'loyalty', 'perseverance', 'respect_for_others', 'sharing', 'self_respect', 'service', 'respect_for_nature'];

/** What of the schedule is a camp of the Camps, for each of its sections. */
export const CAMP_KINDS = ['weekend', 'camp'];
/** Of an activity of the schedule a, in SQL. */
const IS_CAMP = `a.kind IN (SELECT value FROM json_each('${JSON.stringify(CAMP_KINDS)}'))`;
/**
 * Of a camp, in SQL: one of the Camps, rather than what its sections plan of a meeting of the
 * schedule, read with the meeting.
 */
const LISTED = `NOT EXISTS (SELECT 1 FROM schedule_activities a WHERE a.id = camps.schedule_activity_id AND NOT ${IS_CAMP})`;

const today = () => belgianNow().slice(0, 10);

/**
 * What is read of the camps: who organizes one, who takes part in it, and what each of them reads
 * of it; for the routes of the camps, and for the schedule, an activity of which a camp may be what
 * its sections plan of it (schedule.js).
 */
export function campReader(db) {
  const sectionIdsOf = (campId) => db.prepare('SELECT section_id FROM camp_sections WHERE camp_id = ?').all(campId).map((s) => s.section_id);
  const organizes = ({ decides, leads }, camp) => decides || camp.sectionIds.some(leads);
  const participates = (user, camp) =>
    !!db.prepare('SELECT 1 FROM camp_participants c JOIN people p ON p.id = c.person_id WHERE c.camp_id = ? AND p.user_id = ?').get(camp.id, user.id);
  const camps = (where, ...args) =>
    db
      .prepare(`SELECT id, name, place, address, from_day, to_day, intentions, schedule_activity_id FROM camps WHERE ${where} ORDER BY from_day, id`)
      .all(...args)
      .map((c) => ({ ...c, sectionIds: sectionIdsOf(c.id) }));
  const campJson = (c, rights) => ({
    id: c.id,
    name: c.name,
    place: c.place,
    address: c.address,
    fromDay: c.from_day,
    toDay: c.to_day,
    sectionIds: c.sectionIds,
    scheduleActivityId: c.schedule_activity_id,
    organizes: organizes(rights, c),
  });
  /** Every section, for a camp to be of some, and whether the member leads it. */
  const sectionsFor = ({ leads }) => sectionsByBranch(db).map((s) => ({ id: s.id, name: s.name, branch: s.branch, led: leads(s.id) }));

  /** The animateurs of the camp's sections in the scout year under way, by name. */
  const leadersOf = (camp) =>
    db
      .prepare(
        `SELECT DISTINCT p.id, p.first_name || ' ' || p.last_name AS name
         FROM people p JOIN memberships m ON m.person_id = p.id JOIN camp_sections c ON c.section_id = m.section_id
         WHERE c.camp_id = ? AND m.function <> ? AND m.scout_year_id = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
      )
      .all(camp.id, LED, currentYearId(db));
  /** The animateurs in charge of the camp, by name. */
  const inChargeOf = (camp) =>
    db
      .prepare(
        `SELECT p.id, p.first_name || ' ' || p.last_name AS name FROM camp_leaders l JOIN people p ON p.id = l.person_id
         WHERE l.camp_id = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
      )
      .all(camp.id);
  const participantIds = (camp) => db.prepare('SELECT person_id FROM camp_participants WHERE camp_id = ?').all(camp.id).map((p) => p.person_id);
  /**
   * Those who may take part in [camp]: every member of the unit in the scout year under way, and its
   * participants who no longer are, in the sections of the last year they were in one.
   */
  const mayParticipate = (camp) => {
    const members = listBySection(db, currentYearId(db));
    const known = new Set(members.map((m) => m.id));
    const lastYear = db.prepare('SELECT m.scout_year_id AS id FROM memberships m JOIN scout_years y ON y.id = m.scout_year_id WHERE m.person_id = ? ORDER BY y.start_year DESC LIMIT 1');
    const gone = Map.groupBy(participantIds(camp).filter((id) => !known.has(id)), (id) => lastYear.get(id)?.id ?? null);
    return [...members, ...[...gone].flatMap(([yearId, ids]) => listBySection(db, yearId).filter((m) => ids.includes(m.id)))];
  };
  const memberJson = (m) => ({ id: m.id, name: m.name, sectionName: m.sectionName, leader: m.leader, patrol: m.patrol });
  const participantsOf = (camp) => {
    const ids = new Set(participantIds(camp));
    return mayParticipate(camp).filter((m) => ids.has(m.id));
  };
  const journeysOf = (camp) =>
    db.prepare('SELECT way, mode, meeting_place AS meetingPlace, meets_at AS meetsAt, note FROM camp_journeys WHERE camp_id = ?').all(camp.id);
  const inCharge = (activityId) =>
    db
      .prepare(
        `SELECT p.id, p.first_name || ' ' || p.last_name AS name FROM camp_activity_leaders l JOIN people p ON p.id = l.person_id
         WHERE l.activity_id = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
      )
      .all(activityId);
  const valuesOf = (activityId) => db.prepare('SELECT value FROM camp_activity_values WHERE activity_id = ? ORDER BY rowid').all(activityId).map((v) => v.value);
  const activities = (where, ...args) =>
    db
      .prepare(`SELECT id, day, day_type_id, title, starts_at, ends_at, place, description, material, pass_method, pass_ambition, published FROM camp_activities WHERE ${where} ORDER BY day, starts_at, id`)
      .all(...args);
  const activityJson = (a) => ({
    id: a.id,
    day: a.day,
    dayTypeId: a.day_type_id,
    title: a.title,
    startsAt: a.starts_at,
    endsAt: a.ends_at,
    place: a.place,
    description: richTextJson(a.description),
    material: a.material,
    method: a.pass_method,
    ambition: a.pass_ambition,
    values: valuesOf(a.id),
    published: a.published === 1,
    leaders: inCharge(a.id),
  });
  /** What a participant reads of an activity published: named one by one, for no detail to slip in. */
  const publishedJson = (a) => ({
    id: a.id,
    day: a.day,
    dayTypeId: null,
    title: a.title,
    startsAt: a.starts_at,
    endsAt: a.ends_at,
    place: null,
    description: null,
    material: null,
    method: null,
    ambition: null,
    values: [],
    published: true,
    leaders: [],
  });
  /** What an organizer and a participant both read of [camp]. */
  const outline = (camp, rights) => ({ ...campJson(camp, rights), decides: rights.decides, today: today(), sections: sectionsFor(rights), journeys: journeysOf(camp) });
  /** All of [camp], as its organizers read it. */
  const planning = (camp, rights) => ({
    ...outline(camp, rights),
    intentions: richTextJson(camp.intentions),
    participants: participantsOf(camp).map(memberJson),
    leaders: leadersOf(camp),
    inCharge: inChargeOf(camp),
    explorers: explorersAt(db, camp.schedule_activity_id).filter((e) => camp.sectionIds.includes(e.sectionId)),
    dayTypes: db.prepare('SELECT id, name FROM camp_day_types WHERE camp_id = ? ORDER BY name').all(camp.id),
    activities: activities('camp_id = ?', camp.id).map(activityJson),
  });
  /** What is published of [camp], as whoever only takes part in it reads it. */
  const programme = (camp, rights) => ({
    ...outline(camp, rights),
    intentions: null,
    leaders: [],
    inCharge: [],
    explorers: [],
    participants: [],
    dayTypes: [],
    activities: activities('camp_id = ? AND day IS NOT NULL AND published', camp.id).map(publishedJson),
  });
  return { organizes, participates, camps, campJson, sectionsFor, leadersOf, inChargeOf, mayParticipate, memberJson, inCharge, valuesOf, activities, planning, programme };
}

/**
 * The camps, each of one or several sections: its days, from the first to the last, with what is
 * planned at each hour, and its day types, timetables copied onto the days chosen. The animateurs
 * of a camp's sections organize it, reading and writing it all; the unit staff and the
 * administrators, every camp. Its participants, of any section, read the camp, how they get there and
 * back, and what is published. Its PASS is the organizers' own: what they intend for their scouts,
 * and what of scouting each activity is tied to. A weekend or a camp of the schedule (schedule.js)
 * is a camp for each of its sections, made once the section opens it, on the days the schedule has.
 * The camps are listed a scout year at a time.
 */
export function addCampRoutes(r, db) {
  const rightsOf = (ctx) => roomRights(db, ctx.user);
  const { organizes, participates, camps, campJson, sectionsFor, leadersOf, inChargeOf, mayParticipate, memberJson, inCharge, valuesOf, activities, planning, programme } = campReader(db);

  const campAsked = (ctx) => {
    const [camp] = camps('id = ?', int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!camp) throw new HttpError(404, 'not_found');
    return camp;
  };
  /** The camp asked for, for one of its organizers. */
  const campOf = (ctx) => {
    const camp = campAsked(ctx);
    if (!organizes(rightsOf(ctx), camp)) throw new HttpError(403, 'forbidden');
    return camp;
  };
  const dayTypeOf = (ctx, camp) => {
    const dayType = db.prepare('SELECT id, name FROM camp_day_types WHERE id = ? AND camp_id = ?').get(int(ctx.params.typeId, 1, MAX_ID, 'typeId'), camp.id);
    if (!dayType) throw new HttpError(404, 'not_found');
    return dayType;
  };

  const readPeriod = ({ fromDay, toDay }) => {
    if (!isDate(fromDay) || !isDate(toDay) || toDay < fromDay || dayNumber(toDay) - dayNumber(fromDay) >= MAX_DAYS) throw new HttpError(400, 'camp_period');
    return [fromDay, toDay];
  };
  // An animateur's camp is of one of their sections at least: without one, they could not open it.
  const readSectionIds = (v, { decides, leads }) => {
    const known = new Set(sectionsByBranch(db).map((s) => s.id));
    const valid = Array.isArray(v) && v.length > 0 && new Set(v).size === v.length && v.every((id) => known.has(id)) && (decides || v.some(leads));
    if (!valid) throw new HttpError(400, 'invalid', { field: 'sectionIds' });
    return v;
  };
  const readTyped = (b) => [
    str(b.name, { min: 1, max: 100, field: 'name' }),
    str(b.place, { max: 200, field: 'place' }) || null,
    str(b.address, { max: 300, field: 'address' }) || null,
  ];
  const setSections = (campId, sectionIds) => {
    db.prepare('DELETE FROM camp_sections WHERE camp_id = ?').run(campId);
    for (const id of sectionIds) db.prepare('INSERT INTO camp_sections (camp_id, section_id) VALUES (?, ?)').run(campId, id);
  };

  /** An activity as typed, for a day of [camp] or one of its day types; [before]: the one it changes. */
  const readActivity = (b, camp, before) => {
    const ofDayType = b.day === null;
    const placed = ofDayType
      ? Number.isInteger(b.dayTypeId) && !!db.prepare('SELECT 1 FROM camp_day_types WHERE id = ? AND camp_id = ?').get(b.dayTypeId, camp.id)
      : b.dayTypeId === null && isDate(b.day) && b.day >= camp.from_day && b.day <= camp.to_day;
    if (!placed) throw new HttpError(400, 'invalid', { field: ofDayType ? 'dayTypeId' : 'day' });
    const title = str(b.title, { min: 1, max: 100, field: 'title' });
    if (!isHour(b.startsAt)) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (b.endsAt !== null && (!isHour(b.endsAt) || b.endsAt === b.startsAt)) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    const place = str(b.place, { max: 200, field: 'place' }) || null;
    const description = readRichText(b.description, 'description');
    const material = str(b.material, { max: 2000, field: 'material' }) || null;
    for (const [field, known] of Object.entries(PASS)) {
      if (b[field] !== null && !known.includes(b[field])) throw new HttpError(400, 'invalid', { field });
    }
    if (!Array.isArray(b.values) || new Set(b.values).size !== b.values.length || !b.values.every((v) => VALUES.includes(v))) {
      throw new HttpError(400, 'invalid', { field: 'values' });
    }
    // One who left the sections stays in charge of what they already were.
    const mayLead = new Set([...leadersOf(camp), ...(before ? inCharge(before.id) : [])].map((p) => p.id));
    if (!Array.isArray(b.leaderIds) || new Set(b.leaderIds).size !== b.leaderIds.length || !b.leaderIds.every((id) => mayLead.has(id))) {
      throw new HttpError(400, 'invalid', { field: 'leaderIds' });
    }
    return { fields: [b.day, b.dayTypeId, title, b.startsAt, b.endsAt, place, description, material, b.method, b.ambition], values: b.values, leaderIds: b.leaderIds };
  };
  const setLeaders = (activityId, leaderIds) => {
    db.prepare('DELETE FROM camp_activity_leaders WHERE activity_id = ?').run(activityId);
    for (const id of leaderIds) db.prepare('INSERT INTO camp_activity_leaders (activity_id, person_id) VALUES (?, ?)').run(activityId, id);
  };
  const setValues = (activityId, values) => {
    db.prepare('DELETE FROM camp_activity_values WHERE activity_id = ?').run(activityId);
    for (const value of values) db.prepare('INSERT INTO camp_activity_values (activity_id, value) VALUES (?, ?)').run(activityId, value);
  };
  /**
   * The weekends and the camps of the schedule not over yet, each with those of its sections the
   * member plans for that have no camp of it.
   */
  const toPlan = ({ decides, leads }) => {
    const rows = db
      .prepare(
        `SELECT a.id, a.title, a.from_day AS fromDay, a.to_day AS toDay, x.section_id AS sectionId
         FROM schedule_activities a JOIN schedule_activity_sections x ON x.activity_id = a.id
         WHERE ${IS_CAMP} AND NOT a.draft AND a.to_day >= ?
           AND NOT EXISTS (SELECT 1 FROM camps c JOIN camp_sections s ON s.camp_id = c.id WHERE c.schedule_activity_id = a.id AND s.section_id = x.section_id)
         ORDER BY a.from_day, a.id`,
      )
      .all(today())
      .filter((row) => decides || leads(row.sectionId));
    return [...Map.groupBy(rows, (row) => row.id).values()].map((sections) => {
      const [{ id, title, fromDay, toDay }] = sections;
      return { activityId: id, title, fromDay, toDay, sectionIds: sections.map((s) => s.sectionId) };
    });
  };
  const activityOf = (ctx, camp) => {
    const [activity] = activities('id = ? AND camp_id = ?', int(ctx.params.activityId, 1, MAX_ID, 'activityId'), camp.id);
    if (!activity) throw new HttpError(404, 'not_found');
    return activity;
  };

  // A camp is of the scout year of its first day, as an activity of the schedule (schedule.js). The
  // years to choose from: the one under way and those that hold something of the member's.
  r.add('GET', '/api/camps', (ctx) => {
    const rights = rightsOf(ctx);
    const day = today();
    const asked = ctx.query.get('year');
    const year = asked === null ? scoutYearOf(day) : int(asked, 1900, 2100, 'year');
    const theirs = camps(LISTED).filter((c) => organizes(rights, c) || participates(ctx.user, c));
    const planned = toPlan(rights);
    return {
      reads: rights.reads,
      decides: rights.decides,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
      today: day,
      year,
      years: [...new Set([day, ...theirs.map((c) => c.from_day), ...planned.map((p) => p.fromDay)].map(scoutYearOf))].sort((a, b) => b - a),
      sections: sectionsFor(rights),
      camps: theirs.filter((c) => scoutYearOf(c.from_day) === year).map((c) => campJson(c, rights)),
      planned: planned.filter((p) => scoutYearOf(p.fromDay) === year),
    };
  });

  // The camp of a section for an activity of the schedule, under its title and on its days: the one
  // the section has, made if it has none.
  r.add('POST', '/api/schedule/activities/:id/camps', (ctx) => {
    const rights = rightsOf(ctx);
    const activity = db.prepare('SELECT id, title, from_day, to_day, draft FROM schedule_activities WHERE id = ?').get(int(ctx.params.id, 1, MAX_ID, 'id'));
    if (!activity || (activity.draft && !rights.decides)) throw new HttpError(404, 'not_found');
    const { sectionId } = ctx.body;
    if (!Number.isInteger(sectionId) || !db.prepare('SELECT 1 FROM schedule_activity_sections WHERE activity_id = ? AND section_id = ?').get(activity.id, sectionId)) {
      throw new HttpError(400, 'invalid', { field: 'sectionId' });
    }
    if (!rights.decides && !rights.leads(sectionId)) throw new HttpError(403, 'forbidden');
    const id = tx(db, () => {
      const theirs = camps('schedule_activity_id = ?', activity.id).find((c) => c.sectionIds.includes(sectionId));
      if (theirs) return theirs.id;
      const made = db
        .prepare('INSERT INTO camps (name, from_day, to_day, schedule_activity_id, created_at) VALUES (?, ?, ?, ?, ?) RETURNING id')
        .get(activity.title.slice(0, 100), activity.from_day, activity.to_day, activity.id, Date.now());
      setSections(made.id, [sectionId]);
      return made.id;
    });
    return { id };
  });

  r.add('POST', '/api/camps', (ctx) => {
    const rights = rightsOf(ctx);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    const typed = readTyped(ctx.body);
    const period = readPeriod(ctx.body);
    const sectionIds = readSectionIds(ctx.body.sectionIds, rights);
    const id = tx(db, () => {
      const made = db.prepare('INSERT INTO camps (name, place, address, from_day, to_day, created_at) VALUES (?, ?, ?, ?, ?, ?) RETURNING id').get(...typed, ...period, Date.now());
      setSections(made.id, sectionIds);
      return made.id;
    });
    return { status: 201, body: { id } };
  });

  r.add('GET', '/api/camps/:id', (ctx) => {
    const camp = campAsked(ctx);
    const rights = rightsOf(ctx);
    if (organizes(rights, camp)) return planning(camp, rights);
    if (!participates(ctx.user, camp)) throw new HttpError(403, 'forbidden');
    return programme(camp, rights);
  });

  // With [moveActivities], what is planned follows the first day; otherwise it stays on its dates,
  // and none of them may be left out of the camp.
  r.add('PATCH', '/api/camps/:id', (ctx) => {
    const camp = campOf(ctx);
    const typed = readTyped(ctx.body);
    const [fromDay, toDay] = readPeriod(ctx.body);
    const sectionIds = readSectionIds(ctx.body.sectionIds, rightsOf(ctx));
    const { moveActivities } = ctx.body;
    if (typeof moveActivities !== 'boolean') throw new HttpError(400, 'invalid', { field: 'moveActivities' });
    if (camp.schedule_activity_id !== null && (fromDay !== camp.from_day || toDay !== camp.to_day)) throw new HttpError(409, 'camp_days_scheduled');
    const moved = moveActivities ? dayNumber(fromDay) - dayNumber(camp.from_day) : 0;
    const planned = activities('camp_id = ? AND day IS NOT NULL', camp.id).map((a) => ({ id: a.id, day: addDays(a.day, moved) }));
    if (planned.some((a) => a.day < fromDay || a.day > toDay)) throw new HttpError(409, 'camp_days_planned');
    tx(db, () => {
      db.prepare('UPDATE camps SET name = ?, place = ?, address = ?, from_day = ?, to_day = ? WHERE id = ?').run(...typed, fromDay, toDay, camp.id);
      setSections(camp.id, sectionIds);
      if (moved !== 0) for (const a of planned) db.prepare('UPDATE camp_activities SET day = ? WHERE id = ?').run(a.day, a.id);
    });
    return { ok: true };
  });

  r.add('DELETE', '/api/camps/:id', (ctx) => {
    db.prepare('DELETE FROM camps WHERE id = ?').run(campOf(ctx).id);
    return { ok: true };
  });

  r.add('PATCH', '/api/camps/:id/journeys/:way', (ctx) => {
    const camp = campOf(ctx);
    const { way } = ctx.params;
    if (!WAYS.includes(way)) throw new HttpError(404, 'not_found');
    const { mode, meetsAt } = ctx.body;
    if (mode !== null && !JOURNEY_MODES.includes(mode)) throw new HttpError(400, 'invalid', { field: 'mode' });
    if (meetsAt !== null && !isHour(meetsAt)) throw new HttpError(400, 'invalid', { field: 'meetsAt' });
    const meetingPlace = str(ctx.body.meetingPlace, { max: 300, field: 'meetingPlace' }) || null;
    const note = str(ctx.body.note, { max: 2000, field: 'note' }) || null;
    const settled = [mode, meetingPlace, meetsAt, note];
    if (settled.every((v) => v === null)) db.prepare('DELETE FROM camp_journeys WHERE camp_id = ? AND way = ?').run(camp.id, way);
    else db.prepare('INSERT OR REPLACE INTO camp_journeys (camp_id, way, mode, meeting_place, meets_at, note) VALUES (?, ?, ?, ?, ?, ?)').run(camp.id, way, ...settled);
    return { ok: true };
  });

  r.add('PATCH', '/api/camps/:id/leaders', (ctx) => {
    const camp = campOf(ctx);
    const { leaderIds } = ctx.body;
    // One who left the sections stays in charge of what they already were.
    const mayLead = new Set([...leadersOf(camp), ...inChargeOf(camp)].map((p) => p.id));
    if (!Array.isArray(leaderIds) || new Set(leaderIds).size !== leaderIds.length || !leaderIds.every((id) => mayLead.has(id))) {
      throw new HttpError(400, 'invalid', { field: 'leaderIds' });
    }
    tx(db, () => {
      db.prepare('DELETE FROM camp_leaders WHERE camp_id = ?').run(camp.id);
      for (const id of leaderIds) db.prepare('INSERT INTO camp_leaders (camp_id, person_id) VALUES (?, ?)').run(camp.id, id);
    });
    return { ok: true };
  });

  r.add('PATCH', '/api/camps/:id/intentions', (ctx) => {
    const camp = campOf(ctx);
    db.prepare('UPDATE camps SET intentions = ? WHERE id = ?').run(readRichText(ctx.body.intentions, 'intentions'), camp.id);
    return { ok: true };
  });

  // Of the whole unit, an organizer reads here no more than what tells one member from another.
  r.add('GET', '/api/camps/:id/members', (ctx) => ({ members: mayParticipate(campOf(ctx)).map(memberJson) }));

  r.add('PATCH', '/api/camps/:id/participants', (ctx) => {
    const camp = campOf(ctx);
    const { personIds } = ctx.body;
    const known = new Set(mayParticipate(camp).map((m) => m.id));
    if (!Array.isArray(personIds) || new Set(personIds).size !== personIds.length || !personIds.every((id) => known.has(id))) {
      throw new HttpError(400, 'invalid', { field: 'personIds' });
    }
    tx(db, () => {
      db.prepare('DELETE FROM camp_participants WHERE camp_id = ?').run(camp.id);
      for (const id of personIds) db.prepare('INSERT INTO camp_participants (camp_id, person_id) VALUES (?, ?)').run(camp.id, id);
    });
    return { ok: true };
  });

  // Publishes activities to the participants, or withdraws them. One deleted meanwhile is left out:
  // the others are as asked.
  r.add('PATCH', '/api/camps/:id/published', (ctx) => {
    const camp = campOf(ctx);
    const { activityIds, published } = ctx.body;
    if (!Array.isArray(activityIds) || !activityIds.every(Number.isInteger)) throw new HttpError(400, 'invalid', { field: 'activityIds' });
    if (typeof published !== 'boolean') throw new HttpError(400, 'invalid', { field: 'published' });
    db.prepare('UPDATE camp_activities SET published = ? WHERE camp_id = ? AND day IS NOT NULL AND id IN (SELECT value FROM json_each(?))').run(published ? 1 : 0, camp.id, JSON.stringify(activityIds));
    return { ok: true };
  });

  const readDayTypeName = (ctx, camp, but = 0) => {
    const name = str(ctx.body.name, { min: 1, max: 60, field: 'name' });
    if (db.prepare('SELECT 1 FROM camp_day_types WHERE camp_id = ? AND name = ? AND id <> ?').get(camp.id, name, but)) throw new HttpError(409, 'day_type_name_taken');
    return name;
  };

  r.add('POST', '/api/camps/:id/day-types', (ctx) => {
    const camp = campOf(ctx);
    const made = db.prepare('INSERT INTO camp_day_types (camp_id, name) VALUES (?, ?) RETURNING id').get(camp.id, readDayTypeName(ctx, camp));
    return { status: 201, body: { id: made.id } };
  });

  r.add('PATCH', '/api/camps/:id/day-types/:typeId', (ctx) => {
    const camp = campOf(ctx);
    const dayType = dayTypeOf(ctx, camp);
    db.prepare('UPDATE camp_day_types SET name = ? WHERE id = ?').run(readDayTypeName(ctx, camp, dayType.id), dayType.id);
    return { ok: true };
  });

  r.add('DELETE', '/api/camps/:id/day-types/:typeId', (ctx) => {
    db.prepare('DELETE FROM camp_day_types WHERE id = ?').run(dayTypeOf(ctx, campOf(ctx)).id);
    return { ok: true };
  });

  // Copies the day type's activities onto each of [days], beside what the day has or, with
  // [replace], in its place. A day keeps no link to the day type: each is changed by itself after.
  r.add('POST', '/api/camps/:id/day-types/:typeId/apply', (ctx) => {
    const camp = campOf(ctx);
    const dayType = dayTypeOf(ctx, camp);
    const { days, replace } = ctx.body;
    if (!Array.isArray(days) || days.length === 0 || new Set(days).size !== days.length || !days.every((d) => isDate(d) && d >= camp.from_day && d <= camp.to_day)) {
      throw new HttpError(400, 'invalid', { field: 'days' });
    }
    if (typeof replace !== 'boolean') throw new HttpError(400, 'invalid', { field: 'replace' });
    const copied = activities('day_type_id = ?', dayType.id);
    tx(db, () => {
      for (const day of days) {
        if (replace) db.prepare('DELETE FROM camp_activities WHERE camp_id = ? AND day = ?').run(camp.id, day);
        for (const a of copied) {
          const made = db
            .prepare('INSERT INTO camp_activities (camp_id, day, title, starts_at, ends_at, place, description, material, pass_method, pass_ambition) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id')
            .get(camp.id, day, a.title, a.starts_at, a.ends_at, a.place, a.description, a.material, a.pass_method, a.pass_ambition);
          db.prepare('INSERT INTO camp_activity_leaders (activity_id, person_id) SELECT ?, person_id FROM camp_activity_leaders WHERE activity_id = ?').run(made.id, a.id);
          setValues(made.id, valuesOf(a.id));
        }
      }
    });
    return { ok: true };
  });

  r.add('POST', '/api/camps/:id/activities', (ctx) => {
    const camp = campOf(ctx);
    const { fields, values, leaderIds } = readActivity(ctx.body, camp);
    const id = tx(db, () => {
      const made = db
        .prepare('INSERT INTO camp_activities (camp_id, day, day_type_id, title, starts_at, ends_at, place, description, material, pass_method, pass_ambition) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id')
        .get(camp.id, ...fields);
      setLeaders(made.id, leaderIds);
      setValues(made.id, values);
      return made.id;
    });
    return { status: 201, body: { id } };
  });

  r.add('PATCH', '/api/camps/:id/activities/:activityId', (ctx) => {
    const camp = campOf(ctx);
    const activity = activityOf(ctx, camp);
    const { fields, values, leaderIds } = readActivity(ctx.body, camp, activity);
    tx(db, () => {
      db.prepare('UPDATE camp_activities SET day = ?, day_type_id = ?, title = ?, starts_at = ?, ends_at = ?, place = ?, description = ?, material = ?, pass_method = ?, pass_ambition = ? WHERE id = ?').run(...fields, activity.id);
      setLeaders(activity.id, leaderIds);
      setValues(activity.id, values);
    });
    return { ok: true };
  });

  r.add('DELETE', '/api/camps/:id/activities/:activityId', (ctx) => {
    db.prepare('DELETE FROM camp_activities WHERE id = ?').run(activityOf(ctx, campOf(ctx)).id);
    return { ok: true };
  });
}
