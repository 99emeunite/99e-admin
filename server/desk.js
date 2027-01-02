import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { SIGNS_IN } from './auth.js';
import { BRANCHES, scoutYearJson, sectionJson } from './admin.js';
import { ADDRESS } from './smtp.js';

// Desk's branch names, as its export writes them (with or without accents), to ours. Desk lists the
// unit staff with no branch.
const BRANCH_OF = {
  baladins: 'baladins',
  louveteaux: 'louveteaux',
  eclaireurs: 'eclaireurs',
  pionniers: 'pionniers',
  route: 'route',
  'iama locaux': 'iama',
  '': 'staff',
};
/** The branches whose animés are in sizaines or in patrouilles; the baladins and the pionniers have none that last. */
const PATROL_BRANCHES = ['louveteaux', 'eclaireurs'];
/**
 * The branches an animé spends a set number of [years] in, [from] the age reached on 31 December of
 * the scout year's start, as the federation counts it.
 */
const BRANCH_YEARS = {
  baladins: { from: 6, years: 2 },
  louveteaux: { from: 8, years: 4 },
  eclaireurs: { from: 12, years: 4 },
  pionniers: { from: 16, years: 2 },
};
const UNIT_STAFF_NAME = 'Staff d’unité';
const REQUIRED = [
  'ID Membre', 'Membre : Nom', 'Membre : Prénom', 'Type de contact', 'FONCTION', 'Branche', 'Section', 'SECTION',
  "Fonction au sein de l'unité",
];
/** Desk's contact that is the member themself, under their own name. */
const OWN = 'Contact principal';

/** Without accents nor capitals, for two spellings of a name to be the same. */
export const plain = (s) => s.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().trim();

/** Desk's « Délégué » and « Suppléant délégué », however it spells them: a role some animateurs hold,
 * which Desk lists on a line of the unit staff without making them part of it. */
const isDelegate = (fn) => plain(fn).includes('delegu');

/** « +32 470 12 34 56 » and « 0470/12.34.56 » are one number: its digits after Belgium's prefix or the zero. */
const phoneKey = (s) => s.replace(/\D/g, '').replace(/^(00)?32(?=\d{8,})/, '').replace(/^0+/, '');

/** What a line holds that another member's line may hold too: an e-mail address, phone numbers, an address. */
function shared(r) {
  const phones = ['Téléphone 1', 'Téléphone 2', 'GSM'].map((c) => r[c] && phoneKey(r[c])).filter(Boolean);
  return [
    ...(r.EMail ? [`email ${r.EMail.toLowerCase()}`] : []),
    ...phones.map((p) => `phone ${p}`),
    ...(r.Rue ? [`address ${plain([r.Rue, r['Numéro'], r.Bte, r['Code Postal']].join(' ')).replace(/\s+/g, ' ')}`] : []),
  ];
}

/**
 * Gives one [family] to the members who share an e-mail address, a phone number or an address,
 * their own or a contact's, and to those who share one with them in turn: the Desk number of the
 * first of them in the file. A member alone has none.
 */
function groupFamilies(people) {
  const sharing = new Map();
  for (const p of people.values()) {
    p.family = null;
    p.shared = new Set(p.rows.flatMap(shared));
    for (const k of p.shared) sharing.set(k, [...(sharing.get(k) ?? []), p]);
  }
  const seen = new Set();
  for (const first of people.values()) {
    if (seen.has(first)) continue;
    seen.add(first);
    const family = [first];
    for (const p of family) {
      for (const k of p.shared) {
        for (const other of sharing.get(k)) {
          if (seen.has(other)) continue;
          seen.add(other);
          family.push(other);
        }
      }
    }
    if (family.length > 1) for (const p of family) p.family = first.deskId;
  }
}

/** UTF-8, or else Windows-1252, as a spreadsheet saving the file again may leave it. */
function decode(bytes) {
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes).replace(/^﻿/, '');
  } catch {
    return new TextDecoder('windows-1252').decode(bytes);
  }
}

/** Rows of cells. Desk writes commas; a file saved again from a spreadsheet may have semicolons. */
export function parseCsv(text) {
  const firstLine = text.slice(0, text.search(/\r?\n|$/));
  const sep = (firstLine.match(/;/g) ?? []).length > (firstLine.match(/,/g) ?? []).length ? ';' : ',';
  const rows = [];
  let row = [];
  let cell = '';
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') {
        cell += '"';
        i++;
      } else if (c === '"') quoted = false;
      else cell += c;
    } else if (c === '"' && cell === '') quoted = true;
    else if (c === sep) {
      row.push(cell);
      cell = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(cell);
      rows.push(row);
      row = [];
      cell = '';
    } else cell += c;
  }
  if (cell !== '' || row.length) {
    row.push(cell);
    rows.push(row);
  }
  return rows.filter((r) => r.some((c) => c.trim() !== ''));
}

/** 2026-12-14, or 14/12/2026 as Desk wrote it in other years: an ISO date, null otherwise. */
function isoDate(s) {
  let m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s);
  if (m) return s;
  m = /^(\d{2})\/(\d{2})\/(\d{4})$/.exec(s);
  return m ? `${m[3]}-${m[2]}-${m[1]}` : null;
}

/**
 * The people and their sections in a Desk export (« Export des membres avec contacts »: a line for
 * each contact of each function of a member), or an HttpError naming what is wrong with it.
 */
function read(bytes) {
  const [header, ...lines] = parseCsv(decode(bytes));
  if (!header || !lines.length) throw new HttpError(400, 'desk_empty');
  // Desk heads the member's first name and a contact's alike, « Prénom »: each is told by the
  // « … : Nom » before it.
  const names = header
    .map((h) => h.trim())
    .map((h, i, all) => (h === 'Prénom' && i ? all[i - 1].replace(/Nom$/, 'Prénom') : h));
  const missing = REQUIRED.filter((c) => !names.includes(c));
  if (missing.length) throw new HttpError(400, 'desk_columns_missing', { columns: missing });
  const rows = lines.map((cells) => Object.fromEntries(names.map((n, i) => [n, (cells[i] ?? '').trim()])));

  // « Sizaine/Patrouillle », as Desk spells it in December 2026.
  const patrolColumn = names.find((n) => plain(n).startsWith('sizaine/patrouil'));

  const invalid = [];
  const unknownBranches = new Set();
  const people = new Map();
  const sections = new Map();
  rows.forEach((r, i) => {
    if (!r['ID Membre'] || !(r['Membre : Nom'] || r['Membre : Prénom'])) {
      // As a spreadsheet numbers it: the header is line 1.
      invalid.push(i + 2);
      return;
    }
    const branch = BRANCH_OF[plain(r.Branche)];
    if (!branch) unknownBranches.add(r.Branche);
    let person = people.get(r['ID Membre']);
    if (!person) {
      person = { deskId: r['ID Membre'], rows: [], functions: new Set(), delegations: new Set(), patrols: new Map() };
      people.set(r['ID Membre'], person);
    }
    person.rows.push(r);
    if (isDelegate(r.FONCTION)) {
      person.delegations.add(r.FONCTION);
      return;
    }

    const unit = r["Fonction au sein de l'unité"].split('-')[0].trim();
    const code = r.Section || unit;
    if (!sections.has(code)) {
      sections.set(code, {
        code,
        deskName: r.SECTION || null,
        name: r.SECTION || (r.Section ? code : UNIT_STAFF_NAME),
        branch,
        people: new Set(),
      });
    }
    sections.get(code).people.add(r['ID Membre']);
    person.functions.add(`${code}\u0000${r.FONCTION}`);
    if (r.FONCTION === LED && r[patrolColumn]) person.patrols.set(code, r[patrolColumn]);
  });
  if (invalid.length) throw new HttpError(400, 'desk_invalid_rows', { lines: invalid });
  if (unknownBranches.size) throw new HttpError(400, 'desk_unknown_branch', { values: [...unknownBranches] });

  for (const p of people.values()) {
    const first = p.rows[0];
    const own = p.rows.find((r) => r['Type de contact'] === OWN);
    const field = (r, name) => r?.[name] || null;
    Object.assign(p, {
      lastName: first['Membre : Nom'],
      firstName: first['Membre : Prénom'],
      gender: field(first, 'Genre'),
      birthDate: isoDate(first['Date de naissance'] ?? ''),
      email: field(own, 'EMail'),
      phone: field(own, 'Téléphone 1'),
      mobile: field(own, 'GSM'),
      street: field(own, 'Rue'),
      number: field(own, 'Numéro'),
      box: field(own, 'Bte'),
      postalCode: field(own, 'Code Postal'),
      city: field(own, 'Localité'),
      totem: field(first, 'Totem'),
    });
    // Desk repeats each contact on the lines of each function.
    const contacts = new Map();
    for (const r of p.rows) {
      if (r['Type de contact'] === OWN) continue;
      const c = {
        kind: r['Type de contact'],
        lastName: field(r, 'Contact : Nom'),
        firstName: field(r, 'Contact : Prénom'),
        email: field(r, 'EMail'),
        phone: field(r, 'Téléphone 1'),
        mobile: field(r, 'GSM'),
      };
      contacts.set(JSON.stringify(c), c);
    }
    p.contacts = [...contacts.values()];
  }
  groupFamilies(people);
  return { people, sections };
}

const PREVIEW = Symbol('preview');
// SQLite's NOCASE knows only ASCII: it would put « Éléphant » after « Zèbre ».
const byName = new Intl.Collator('fr', { sensitivity: 'base' });
const CUB_LEADER = 'Akela';
/** Desk's functions for who leads a section, and for who leads the unit, in its staff. */
const SECTION_LEADER = 'Animateur responsable';
const UNIT_LEADER = "Animateur d'unité";
/** Desk's function for the members a section leads; every other one leads. */
export const LED = 'Scout';
/**
 * Of a section s, in SQL. The unit's Route is Desk's « Clan Iama »; its members' functions there,
 * « Iama local » or « Animateur », are not « Scout », though they lead nobody.
 */
export const IN_ROUTE = "s.branch IN ('route', 'iama')";

/** Of a membership m, in SQL: the row of its sizaine or patrouille, as o. */
const WITH_PATROL =
  'LEFT JOIN patrol_members o ON o.scout_year_id = m.scout_year_id AND o.person_id = m.person_id AND o.section_id = m.section_id';

/** Of a membership m, in SQL: the birth year its year in the section is counted from instead of the member's own, if any. */
const COUNTED_BIRTH_YEAR = `(SELECT c.birth_year FROM counted_birth_years c JOIN scout_years y ON y.id = c.scout_year_id
  WHERE c.person_id = m.person_id AND y.start_year <= (SELECT start_year FROM scout_years WHERE id = m.scout_year_id)
  ORDER BY y.start_year DESC LIMIT 1)`;

/**
 * Which year an animé is in, in a section of [branch], of how many: the one chosen in the app, else
 * the one their birth date gives ([byBirth]). Null outside the ages of the branch or without a birth
 * date; no year at all for an animateur, or in a branch without a set number of them.
 */
function sectionYear(branch, functions, startYear, birthDate, countedBirthYear) {
  const span = BRANCH_YEARS[branch];
  if (!span || !functions.includes(LED)) return null;
  const bornIn = (birthYear) => {
    const n = startYear - birthYear - span.from + 1;
    return n >= 1 && n <= span.years ? n : null;
  };
  const byBirth = birthDate && bornIn(Number(birthDate.slice(0, 4)));
  return { year: countedBirthYear === null ? byBirth : bornIn(countedBirthYear), byBirth, of: span.years };
}

/** Null before an administrator makes the first scout year. */
export const currentYearId = (db) => db.prepare('SELECT id FROM scout_years WHERE is_current').get()?.id ?? null;

/** The scout year a request asks for (?yearId=), else the current one; null before the first is made. */
export function yearAsked(db, ctx) {
  const asked = ctx.query.get('yearId');
  const id = asked === null ? currentYearId(db) : int(asked, 1, Number.MAX_SAFE_INTEGER, 'yearId');
  const year = db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(id);
  if (asked !== null && !year) throw new HttpError(404, 'not_found');
  return year ?? null;
}

/**
 * The sections led, in the current scout year, by the member an account is linked to, once for each
 * function held there, and whether they keep its books. It opens these sections' other years too.
 */
export const sectionsLed = (db, userId) =>
  db
    .prepare(
      `SELECT m.section_id, s.branch, EXISTS (SELECT 1 FROM treasurers t WHERE t.person_id = p.id AND t.section_id = m.section_id) AS treasurer
       FROM people p JOIN memberships m ON m.person_id = p.id JOIN sections s ON s.id = m.section_id
       WHERE p.user_id = ? AND m.function <> ? AND m.scout_year_id = ?`,
    )
    .all(userId, LED, currentYearId(db));

/**
 * The branch of the oldest age among the sections the member an account is linked to is in, in the
 * current scout year, whatever they are there; null for an account linked to none.
 */
export const accountBranch = (db, userId) =>
  db
    .prepare(
      `SELECT s.branch FROM people p JOIN memberships m ON m.person_id = p.id JOIN sections s ON s.id = m.section_id
       WHERE p.user_id = ? AND m.scout_year_id = ?`,
    )
    .all(userId, currentYearId(db))
    .map((s) => s.branch)
    .sort((a, b) => BRANCHES.indexOf(b) - BRANCHES.indexOf(a))[0] ?? null;

const accountsLeading = (db, sectionId, where = '1') =>
  db
    .prepare(
      `SELECT DISTINCT p.user_id FROM people p JOIN memberships m ON m.person_id = p.id
       WHERE m.section_id = ? AND m.function <> ? AND m.scout_year_id = ? AND p.user_id IS NOT NULL AND ${where}`,
    )
    .all(sectionId, LED, currentYearId(db))
    .map((p) => p.user_id);
/** The accounts of the animateurs of the section, in the current scout year. */
export const leadersOf = (db, sectionId) => accountsLeading(db, sectionId);
/** Those of them who keep its books. */
export const treasurersOf = (db, sectionId) =>
  accountsLeading(db, sectionId, 'EXISTS (SELECT 1 FROM treasurers t WHERE t.person_id = p.id AND t.section_id = m.section_id)');

/**
 * The members of a section in the scout year under way, its animateurs or those they lead, by name,
 * whoever is in charge of it first.
 */
export const membersOf = (db, sectionId, led) =>
  db
    .prepare(
      `SELECT p.id, p.first_name || ' ' || p.last_name AS name, p.totem, MAX(m.function IN (?, ?)) AS in_charge
       FROM people p JOIN memberships m ON m.person_id = p.id
       WHERE m.section_id = ? AND m.scout_year_id = ? AND (m.function = ?) = ?
       GROUP BY p.id ORDER BY in_charge DESC, p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
    )
    .all(SECTION_LEADER, UNIT_LEADER, sectionId, currentYearId(db), LED, led ? 1 : 0);

/**
 * The animés of [section] in the scout year under way, by name, each with their totem and the year
 * they are in there, null when their birth date does not tell it.
 */
export function ledOf(db, section) {
  const year = db.prepare('SELECT id, start_year FROM scout_years WHERE is_current').get();
  if (!year) return [];
  return db
    .prepare(
      `SELECT p.id, p.first_name || ' ' || p.last_name AS name, p.totem, p.birth_date, ${COUNTED_BIRTH_YEAR} AS counted_birth_year
       FROM memberships m JOIN people p ON p.id = m.person_id
       WHERE m.section_id = ? AND m.scout_year_id = ? AND m.function = ? ORDER BY p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE`,
    )
    .all(section.id, year.id, LED)
    .map((p) => ({ id: p.id, name: p.name, totem: p.totem, year: sectionYear(section.branch, [LED], year.start_year, p.birth_date, p.counted_birth_year).year }));
}

/** The pionniers sections a member is led in, in the scout year under way. */
export const postsOf = (db, personId) =>
  db
    .prepare(
      `SELECT m.section_id FROM memberships m JOIN sections s ON s.id = m.section_id
       WHERE m.person_id = ? AND m.scout_year_id = ? AND m.function = ? AND s.branch = 'pionniers'`,
    )
    .all(personId, currentYearId(db), LED)
    .map((m) => m.section_id);

/**
 * The name a meute's animateur goes by there, from the functions held in louveteaux sections:
 * null for a cub or anyone outside the meutes.
 */
export function cubTotem(memberships, stored) {
  const led = memberships.filter((m) => m.branch === 'louveteaux' && m.function !== LED);
  if (!led.length) return null;
  return led.some((m) => m.function === SECTION_LEADER)
    ? { name: CUB_LEADER, fixed: true }
    : { name: stored, fixed: false };
}

/** What each member of a section goes by in the meutes in a scout year, by person: null for whom cubTotem gives no name. */
export const cubTotems = (db, yearId) =>
  new Map(
    [
      ...Map.groupBy(
        db
          .prepare(
            `SELECT m.person_id, m.function, s.branch, p.cub_totem
             FROM memberships m JOIN sections s ON s.id = m.section_id JOIN people p ON p.id = m.person_id
             WHERE m.scout_year_id = ?`,
          )
          .all(yearId),
        (m) => m.person_id,
      ),
    ].map(([id, held]) => [id, cubTotem(held, held[0].cub_totem)?.name ?? null]),
  );

const bySection = (a, b) => BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch) || byName.compare(a.name, b.name);

/** The fathers and mothers Desk lists beside each member, by person. */
export const parentsByPerson = (db) =>
  Map.groupBy(db.prepare("SELECT person_id, email FROM contacts WHERE kind IN ('Père', 'Mère') ORDER BY id").all(), (c) => c.person_id);

/**
 * Whom an e-mail about a member goes to: their [parents], or the member themself at [own] when the
 * e-mail is for [themself], or when Desk gives no parent's address.
 */
export const recipientsOf = (themself, own, parents) => {
  const reachable = parents.filter((c) => c.email && ADDRESS.test(c.email));
  const to = !themself && reachable.length ? reachable.map((c) => c.email) : own && ADDRESS.test(own) ? [own] : [];
  return [...new Map(to.map((email) => [email.toLowerCase(), email])).values()];
};

export const byPerson = (a, b) => byName.compare(a.lastName, b.lastName) || byName.compare(a.firstName, b.firstName);

/**
 * The sizaine or patrouille of an animé after an import that gives [desk], null for none, from the
 * row [kept] before it: Desk's once it changed there, else the one the app has. Desk no longer
 * giving one takes away its own, not one chosen in the app.
 */
function patrolAfter(kept, desk) {
  if (!kept) return desk;
  const changedHere = kept.patrol !== kept.desk_patrol;
  return desk === kept.desk_patrol || (desk === null && changedHere) ? kept.patrol : desk;
}

/**
 * The registry of the scout [year] becomes the file's: its people are those registered in it, with
 * the file's sections and functions; the other years keep theirs. Someone registered in no year any
 * more is removed. What a year has once, a person's details and contacts and a section's name in
 * Desk, is the file's unless a later year has them. A section is found by its Desk code, or else by
 * its name (one an administrator made before the first import), or else created.
 */
function importDesk(db, file, year, userId, apply) {
  let summary;
  try {
    tx(db, () => {
      // Imported for the first time, a year is compared with the last one before it.
      const compared = db
        .prepare(
          `SELECT id, start_year FROM scout_years y WHERE start_year <= ?
           AND EXISTS (SELECT 1 FROM registrations r WHERE r.scout_year_id = y.id) ORDER BY start_year DESC LIMIT 1`,
        )
        .get(year.start_year);
      const before = new Map(
        [
          ...Map.groupBy(
            db
              .prepare(
                `SELECT p.desk_id, p.first_name, p.last_name, p.totem, p.cub_totem, s.id AS section_id, s.name AS section, s.branch, m.function
                 FROM registrations r JOIN people p ON p.id = r.person_id
                 LEFT JOIN memberships m ON m.person_id = r.person_id AND m.scout_year_id = r.scout_year_id
                 LEFT JOIN sections s ON s.id = m.section_id WHERE r.scout_year_id = ?`,
              )
              .all(compared?.id ?? null),
            (r) => r.desk_id,
          ),
        ].map(([deskId, rows]) => {
          const [p] = rows;
          const held = rows.filter((r) => r.section_id !== null);
          return [
            deskId,
            {
              firstName: p.first_name,
              lastName: p.last_name,
              totem: p.totem,
              cubTotem: cubTotem(held, p.cub_totem)?.name ?? null,
              sections: new Map(held.map((r) => [r.section_id, r.section])),
            },
          ];
        }),
      );
      const stored = db.prepare('SELECT cub_totem FROM people WHERE desk_id = ?');
      const storedCubTotem = (d) => stored.get(d)?.cub_totem ?? null;
      const patrolsKept = new Map(
        db
          .prepare('SELECT p.desk_id, m.section_id, m.patrol, m.desk_patrol, m.leads FROM patrol_members m JOIN people p ON p.id = m.person_id WHERE m.scout_year_id = ?')
          .all(year.id)
          .map((m) => [`${m.desk_id} ${m.section_id}`, m]),
      );
      const patrolIn = (p, code, section) => {
        const led = p.functions.has(`${code}\u0000${LED}`) && PATROL_BRANCHES.includes(section.branch);
        const desk = led ? (p.patrols.get(code) ?? null) : null;
        const kept = patrolsKept.get(`${p.deskId} ${section.id}`);
        const patrol = led ? patrolAfter(kept, desk) : null;
        // Desk does not say who leads one: whoever it moves to another does not lead that one.
        return { desk, patrol, leads: kept?.patrol === patrol ? kept.leads : 0 };
      };
      const sections = [];
      const sectionId = new Map();
      for (const s of file.sections.values()) {
        let row = db.prepare('SELECT id, name, branch FROM sections WHERE desk_code = ?').get(s.code);
        let state = 'kept';
        if (!row) {
          row = db.prepare('SELECT id, name, branch FROM sections WHERE name = ? AND desk_code IS NULL').get(s.name);
          if (row) {
            db.prepare('UPDATE sections SET desk_code = ? WHERE id = ?').run(s.code, row.id);
            state = 'linked';
          } else {
            const taken = db.prepare('SELECT 1 FROM sections WHERE name = ?').get(s.name);
            const name = taken ? `${s.name} (${s.code})` : s.name;
            row = db
              .prepare('INSERT INTO sections (name, branch, desk_code, created_at) VALUES (?, ?, ?, ?) RETURNING id, name, branch')
              .get(name, s.branch, s.code, Date.now());
            state = 'created';
          }
        }
        db.prepare(
          `UPDATE sections SET desk_name = ? WHERE id = ? AND NOT EXISTS (
             SELECT 1 FROM memberships m JOIN scout_years y ON y.id = m.scout_year_id WHERE m.section_id = sections.id AND y.start_year > ?)`,
        ).run(s.deskName, row.id, year.start_year);
        sectionId.set(s.code, row.id);
        const people = [...s.people].map((d) => {
          const p = file.people.get(d);
          const functions = [...p.functions].filter((f) => f.startsWith(`${s.code}\u0000`)).map((f) => f.split('\u0000')[1]);
          return {
            firstName: p.firstName,
            lastName: p.lastName,
            totem: p.totem,
            cubTotem: cubTotem(functions.map((f) => ({ branch: row.branch, function: f })), storedCubTotem(d))?.name ?? null,
            functions,
            patrol: patrolIn(p, s.code, row).patrol,
          };
        });
        sections.push({ id: row.id, code: s.code, name: row.name, branch: row.branch, members: s.people.size, state, people: people.sort(byPerson) });
      }

      const upsert = db.prepare(
        `INSERT INTO people (desk_id, last_name, first_name, gender, birth_date, email, phone, mobile,
                             street, number, box, postal_code, city, totem)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT (desk_id) DO UPDATE SET
           last_name = excluded.last_name, first_name = excluded.first_name, gender = excluded.gender,
           birth_date = excluded.birth_date, email = excluded.email, phone = excluded.phone,
           mobile = excluded.mobile, street = excluded.street, number = excluded.number, box = excluded.box,
           postal_code = excluded.postal_code, city = excluded.city, totem = excluded.totem
         RETURNING id`,
      );
      const registeredLater = db.prepare(
        `SELECT p.id FROM people p JOIN registrations r ON r.person_id = p.id JOIN scout_years y ON y.id = r.scout_year_id
         WHERE p.desk_id = ? AND y.start_year > ?`,
      );
      const register = db.prepare('INSERT INTO registrations (scout_year_id, person_id, family) VALUES (?, ?, ?)');
      const member = db.prepare('INSERT INTO memberships (scout_year_id, person_id, section_id, function) VALUES (?, ?, ?, ?)');
      const inPatrol = db.prepare('INSERT INTO patrol_members (scout_year_id, person_id, section_id, patrol, desk_patrol, leads) VALUES (?, ?, ?, ?, ?, ?)');
      const delegate = db.prepare('INSERT INTO delegates (scout_year_id, person_id, function) VALUES (?, ?, ?)');
      const contact = db.prepare(
        'INSERT INTO contacts (person_id, kind, last_name, first_name, email, phone, mobile) VALUES (?, ?, ?, ?, ?, ?, ?)',
      );
      const saveDetails = (p) => {
        const { id } = upsert.get(
          p.deskId, p.lastName, p.firstName, p.gender, p.birthDate, p.email, p.phone, p.mobile,
          p.street, p.number, p.box, p.postalCode, p.city, p.totem,
        );
        db.prepare('DELETE FROM contacts WHERE person_id = ?').run(id);
        for (const c of p.contacts) contact.run(id, c.kind, c.lastName, c.firstName, c.email, c.phone, c.mobile);
        return id;
      };
      db.prepare('DELETE FROM registrations WHERE scout_year_id = ?').run(year.id);
      for (const p of file.people.values()) {
        const id = registeredLater.get(p.deskId, year.start_year)?.id ?? saveDetails(p);
        register.run(year.id, id, p.family);
        for (const f of p.functions) {
          const [code, fn] = f.split('\u0000');
          member.run(year.id, id, sectionId.get(code), fn);
        }
        for (const s of sections.filter((s) => file.sections.get(s.code).people.has(p.deskId))) {
          const { desk, patrol, leads } = patrolIn(p, s.code, s);
          if (desk !== null || patrol !== null) inPatrol.run(year.id, id, s.id, patrol, desk, leads);
        }
        for (const fn of p.delegations) delegate.run(year.id, id, fn);
      }
      if (year.is_current) {
        // Coming back to lead the section later does not make them its treasurer again unasked.
        db.prepare(
          `DELETE FROM treasurers WHERE NOT EXISTS (SELECT 1 FROM memberships m WHERE m.person_id = treasurers.person_id
           AND m.section_id = treasurers.section_id AND m.function <> ? AND m.scout_year_id = ?)`,
        ).run(LED, year.id);
        db.prepare(
          `DELETE FROM invites WHERE used_at IS NULL AND person_id IS NOT NULL
           AND person_id NOT IN (SELECT person_id FROM registrations WHERE scout_year_id = ?)`,
        ).run(year.id);
      }
      db.exec('DELETE FROM people WHERE id NOT IN (SELECT person_id FROM registrations)');

      const now = Date.now();
      db.prepare('INSERT INTO desk_imports (scout_year_id, imported_by, imported_at, people) VALUES (?, ?, ?, ?)').run(year.id, userId, now, file.people.size);
      const sectionOf = new Map(sections.map((x) => [x.code, x]));
      const inFile = [...file.people.values()].map((p) => {
        const held = [...p.functions].map((f) => {
          const [code, fn] = f.split('\u0000');
          return { ...sectionOf.get(code), function: fn };
        });
        return {
          deskId: p.deskId,
          firstName: p.firstName,
          lastName: p.lastName,
          totem: p.totem,
          cubTotem: cubTotem(held, storedCubTotem(p.deskId))?.name ?? null,
          sections: new Map(held.map((h) => [h.id, h.name])),
        };
      });
      const listed = ({ deskId: _, sections, ...p }) => ({ ...p, sections: [...sections.values()] });
      summary = {
        people: file.people.size,
        comparedTo: compared?.start_year ?? null,
        arriving: inFile.filter((p) => !before.has(p.deskId)).map(listed).sort(byPerson),
        moving: inFile
          .filter((p) => before.has(p.deskId) && new Set(p.sections.keys()).symmetricDifference(before.get(p.deskId).sections).size > 0)
          .map((p) => ({ ...listed(p), from: [...before.get(p.deskId).sections.values()] }))
          .sort(byPerson),
        leaving: [...before]
          .filter(([deskId]) => !file.people.has(deskId))
          .map(([, p]) => listed(p))
          .sort(byPerson),
        delegates: [...file.people.values()]
          .filter((p) => p.delegations.size)
          .map((p) => ({ firstName: p.firstName, lastName: p.lastName, totem: p.totem, functions: [...p.delegations] }))
          .sort(byPerson),
        sections: sections
          .sort(bySection)
          .map(({ id: _, code, ...x }) => x),
      };
      if (!apply) throw PREVIEW;
    });
  } catch (err) {
    if (err !== PREVIEW) throw err;
  }
  return summary;
}

/** SQL, of the account u of a person: what accountJson tells of it. */
const ACCOUNT = `u.name AS user_name, ${SIGNS_IN} AS signs_in`;
const accountJson = (p) => (p.user_id ? { id: p.user_id, name: p.user_name, signsIn: !!p.signs_in } : null);

const personJson = (p) => ({
  id: p.id,
  lastName: p.last_name,
  firstName: p.first_name,
  gender: p.gender,
  birthDate: p.birth_date,
  email: p.email,
  phone: p.phone,
  mobile: p.mobile,
  address: p.street || p.city
    ? { street: p.street, number: p.number, box: p.box, postalCode: p.postal_code, city: p.city }
    : null,
  totem: p.totem,
  user: accountJson(p),
});

const contactJson = (c) => ({
  kind: c.kind,
  lastName: c.last_name,
  firstName: c.first_name,
  email: c.email,
  phone: c.phone,
  mobile: c.mobile,
});

/** The unit's families in a scout year, their members by name, each with their sections; by their first member. */
export function listFamilies(db, yearId) {
  const families = new Map();
  const members = db
    .prepare(
      `SELECT p.id, p.first_name, p.last_name, r.family,
              json_group_array(DISTINCT s.name) FILTER (WHERE s.name IS NOT NULL) AS sections
       FROM registrations r JOIN people p ON p.id = r.person_id
       LEFT JOIN memberships m ON m.person_id = r.person_id AND m.scout_year_id = r.scout_year_id LEFT JOIN sections s ON s.id = m.section_id
       WHERE r.scout_year_id = ? AND r.family IS NOT NULL GROUP BY p.id`,
    )
    .all(yearId)
    .map((p) => ({ family: p.family, id: p.id, firstName: p.first_name, lastName: p.last_name, sections: JSON.parse(p.sections) }))
    .sort(byPerson);
  for (const { family, ...m } of members) families.set(family, [...(families.get(family) ?? []), m]);
  return [...families].map(([key, members]) => ({ key, members }));
}

/** The people registered in [year], SQL that may name p, a person: by name, with what they are in it. */
const peopleIn = (db, year, ...args) =>
  db
    .prepare(
      `SELECT p.id, p.first_name, p.last_name, p.email, p.totem, p.cub_totem, p.user_id, ${ACCOUNT},
              json_group_array(DISTINCT s.name) FILTER (WHERE s.name IS NOT NULL) AS sections,
              json_group_array(json_object('branch', s.branch, 'function', m.function)) FILTER (WHERE s.name IS NOT NULL) AS held,
              MAX(m.function <> ?) AS leader,
              EXISTS (SELECT 1 FROM invites i WHERE i.person_id = p.id AND i.used_at IS NULL AND i.expires_at >= ?) AS invited
       FROM people p JOIN registrations r ON r.person_id = p.id AND r.scout_year_id = ${year}
       LEFT JOIN users u ON u.id = p.user_id
       LEFT JOIN memberships m ON m.person_id = p.id AND m.scout_year_id = r.scout_year_id LEFT JOIN sections s ON s.id = m.section_id
       GROUP BY p.id`,
    )
    .all(LED, Date.now(), ...args)
    .map((p) => ({
      id: p.id,
      firstName: p.first_name,
      lastName: p.last_name,
      email: p.email,
      totem: p.totem,
      cubTotem: cubTotem(JSON.parse(p.held), p.cub_totem)?.name ?? null,
      sections: JSON.parse(p.sections),
      leader: p.leader === 1,
      invited: p.invited === 1,
      user: accountJson(p),
    }))
    .sort(byPerson);

/** Every member of the unit in a scout year. */
export const listPeople = (db, yearId) => peopleIn(db, '?', yearId);

/**
 * Every member of a section in a scout year, once for each section they are in: there an animé or an
 * animateur ([leader]), as all of the Route and of the unit staff are, with their sizaine or their
 * patrouille if any. The youngest branch first.
 */
export const listBySection = (db, yearId) =>
  db
    .prepare(
      `SELECT p.id, p.first_name, p.last_name, p.email, s.id AS section_id, s.name AS section_name, s.branch, o.patrol, MAX(m.function <> ? OR s.branch = 'staff' OR ${IN_ROUTE}) AS leader
       FROM memberships m JOIN people p ON p.id = m.person_id JOIN sections s ON s.id = m.section_id ${WITH_PATROL}
       WHERE m.scout_year_id = ?
       GROUP BY p.id, s.id
       ORDER BY s.name COLLATE NOCASE, s.id, p.first_name COLLATE NOCASE, p.last_name COLLATE NOCASE, p.id`,
    )
    .all(LED, yearId)
    .sort((a, b) => BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
    .map((p) => ({ id: p.id, name: `${p.first_name} ${p.last_name}`, email: p.email, sectionId: p.section_id, sectionName: p.section_name, leader: p.leader === 1, patrol: p.patrol }));

/** Everyone who is or was a member, as in the last scout year they were. */
export const listEveryone = (db) =>
  peopleIn(
    db,
    `(SELECT l.scout_year_id FROM registrations l JOIN scout_years y ON y.id = l.scout_year_id
      WHERE l.person_id = p.id ORDER BY y.start_year DESC LIMIT 1)`,
  );

export function addDeskRoutes(r, db) {
  const admin = { auth: 'admin' };
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');
  const contacts = db.prepare('SELECT kind, last_name, first_name, email, phone, mobile FROM contacts WHERE person_id = ? ORDER BY id');
  const family = db.prepare(
    `SELECT p.id, p.first_name, p.last_name, p.totem, json_group_array(DISTINCT s.name) FILTER (WHERE s.name IS NOT NULL) AS sections
     FROM registrations own JOIN registrations r ON r.scout_year_id = own.scout_year_id AND r.family = own.family AND r.person_id <> own.person_id
     JOIN people p ON p.id = r.person_id
     LEFT JOIN memberships m ON m.person_id = r.person_id AND m.scout_year_id = r.scout_year_id LEFT JOIN sections s ON s.id = m.section_id
     WHERE own.scout_year_id = ? AND own.person_id = ? GROUP BY p.id`,
  );
  const cardsIn = (yearId) => {
    const inMeute = cubTotems(db, yearId);
    return (p) => ({
      ...personJson(p),
      contacts: contacts.all(p.id).map(contactJson),
      family: family
        .all(yearId, p.id)
        .map((f) => ({
          id: f.id,
          firstName: f.first_name,
          lastName: f.last_name,
          totem: f.totem,
          cubTotem: inMeute.get(f.id) ?? null,
          sections: JSON.parse(f.sections),
        }))
        .sort(byPerson),
    });
  };

  /** What an account reads of the registry: every section for an administrator and for the unit staff, else those its member leads. */
  const rightsOf = (user) => {
    const led = sectionsLed(db, user.id);
    const all = !!user.is_admin || led.some((l) => l.branch === 'staff');
    return { all, reads: (sectionId) => all || led.some((l) => l.section_id === sectionId) };
  };
  /**
   * The members, in the scout [year], of the sections [rights] reads, each with their whole card, for a search to read
   * every field of it, the functions they hold in any section, these sections, and what they are in each.
   * Who keeps a section's books is only known for the current year.
   */
  const peopleRead = (rights, year) => {
    const held = Map.groupBy(
      db
        .prepare(
          `SELECT m.person_id, m.section_id, m.function, s.name, s.branch, o.patrol, o.leads, ${COUNTED_BIRTH_YEAR} AS counted_birth_year,
                  EXISTS (SELECT 1 FROM treasurers t WHERE t.person_id = m.person_id AND t.section_id = m.section_id) AS treasurer
           FROM memberships m JOIN sections s ON s.id = m.section_id ${WITH_PATROL} WHERE m.scout_year_id = ?`,
        )
        .all(year.id)
        .sort(bySection),
      (m) => m.person_id,
    );
    const card = cardsIn(year.id);
    return db
      .prepare(
        `SELECT p.*, ${ACCOUNT} FROM registrations r JOIN people p ON p.id = r.person_id LEFT JOIN users u ON u.id = p.user_id
         WHERE r.scout_year_id = ?`,
      )
      .all(year.id)
      // A délégué Desk lists in no section holds nothing.
      .map((p) => ({ p, held: held.get(p.id) ?? [] }))
      .filter(({ held }) => rights.all || held.some((m) => rights.reads(m.section_id)))
      .map(({ p, held }) => ({
        ...card(p),
        cubTotem: cubTotem(held, p.cub_totem),
        functions: [...new Set(held.map((m) => m.function))],
        sections: [...new Set(held.map((m) => m.name))],
        memberships: [...Map.groupBy(held, (m) => m.section_id).values()].map((ms) => {
          const functions = ms.map((m) => m.function);
          return {
            sectionId: ms[0].section_id,
            name: ms[0].name,
            branch: ms[0].branch,
            functions,
            patrol: ms[0].patrol,
            leadsPatrol: !!ms[0].leads,
            sectionYear: sectionYear(ms[0].branch, functions, year.start_year, p.birth_date, ms[0].counted_birth_year),
            treasurer: !!(year.is_current && ms[0].treasurer),
          };
        }),
      }))
      .sort(byPerson);
  };

  r.add('GET', '/api/members', (ctx) => {
    const rights = rightsOf(ctx.user);
    const year = yearAsked(db, ctx);
    const yearId = year?.id ?? null;
    const last = db
      .prepare(
        `SELECT d.imported_at, d.people, u.name AS by_name FROM desk_imports d
         LEFT JOIN users u ON u.id = d.imported_by WHERE d.scout_year_id = ? ORDER BY d.id DESC LIMIT 1`,
      )
      .get(yearId);
    return {
      year: year && scoutYearJson(year),
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      sections: db
        .prepare(
          `SELECT s.id, s.name, s.branch, s.desk_code, s.desk_name, COUNT(DISTINCT m.person_id) AS members
           FROM sections s LEFT JOIN memberships m ON m.section_id = s.id AND m.scout_year_id = ? GROUP BY s.id`,
        )
        .all(yearId)
        .filter((s) => rights.reads(s.id))
        .sort(bySection)
        .map((s) => ({ ...sectionJson(s), members: s.members })),
      people: year ? peopleRead(rights, year) : [],
      delegates: rights.all ? db.prepare('SELECT COUNT(DISTINCT person_id) AS n FROM delegates WHERE scout_year_id = ?').get(yearId).n : null,
      canImport: rights.all,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
      lastDeskImport: last ? { at: last.imported_at, people: last.people, by: last.by_name } : null,
    };
  });
  r.add('POST', '/api/members/desk-import', (ctx) => {
    if (!rightsOf(ctx.user).all) throw new HttpError(403, 'forbidden');
    const { file, yearId, apply } = ctx.body ?? {};
    if (typeof file !== 'string') throw new HttpError(400, 'invalid', { field: 'file' });
    if (typeof apply !== 'boolean') throw new HttpError(400, 'invalid', { field: 'apply' });
    const year = Number.isInteger(yearId) && db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(yearId);
    if (!year) throw new HttpError(400, 'invalid', { field: 'yearId' });
    return importDesk(db, read(Buffer.from(file, 'base64')), year, ctx.user.id, apply);
  });
  r.add('GET', '/api/members/sections/:id', (ctx) => {
    const id = readId(ctx);
    const section = db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(id);
    if (!section) throw new HttpError(404, 'not_found');
    if (!rightsOf(ctx.user).reads(id)) throw new HttpError(403, 'forbidden');
    const year = yearAsked(db, ctx);
    const yearId = year?.id ?? null;
    const card = cardsIn(yearId);
    const people = db
      .prepare(
        `SELECT p.*, ${ACCOUNT}, json_group_array(m.function) AS functions, o.patrol, o.leads, ${COUNTED_BIRTH_YEAR} AS counted_birth_year,
                EXISTS (SELECT 1 FROM treasurers t WHERE t.person_id = p.id AND t.section_id = m.section_id) AS treasurer
         FROM memberships m JOIN people p ON p.id = m.person_id LEFT JOIN users u ON u.id = p.user_id ${WITH_PATROL}
         WHERE m.section_id = ? AND m.scout_year_id = ? GROUP BY p.id`,
      )
      .all(id, yearId)
      .map((p) => {
        const functions = JSON.parse(p.functions);
        return {
          ...card(p),
          cubTotem: cubTotem(functions.map((f) => ({ branch: section.branch, function: f })), p.cub_totem),
          functions,
          patrol: p.patrol,
          leadsPatrol: !!p.leads,
          sectionYear: sectionYear(section.branch, functions, year.start_year, p.birth_date, p.counted_birth_year),
          treasurer: !!(year.is_current && p.treasurer),
        };
      })
      .sort(byPerson);
    return { year: year && scoutYearJson(year), section: sectionJson(section), people };
  });
  /**
   * The animés of the section asked for, of one of [branches], in the scout year asked for, each with
   * their sizaine or patrouille, for whoever says what they are in it: those who read its members.
   */
  const ledIn = (ctx, branches) => {
    const sectionId = readId(ctx);
    const section = db.prepare('SELECT branch FROM sections WHERE id = ?').get(sectionId);
    if (!section || !branches.includes(section.branch)) throw new HttpError(404, 'not_found');
    if (!rightsOf(ctx.user).reads(sectionId)) throw new HttpError(403, 'forbidden');
    const yearId = int(ctx.body.yearId, 1, Number.MAX_SAFE_INTEGER, 'yearId');
    const led = db
      .prepare(`SELECT m.person_id AS id, o.patrol FROM memberships m ${WITH_PATROL} WHERE m.section_id = ? AND m.scout_year_id = ? AND m.function = ?`)
      .all(sectionId, yearId, LED);
    return { sectionId, branch: section.branch, yearId, led };
  };
  /** The one of [led] the request is about. */
  const oneOf = (led, ctx) => {
    const person = led.find((m) => m.id === int(ctx.params.personId, 1, Number.MAX_SAFE_INTEGER, 'personId'));
    if (!person) throw new HttpError(404, 'not_found');
    return person;
  };
  const readPatrol = (v, field) => str(v, { min: 1, max: 60, field });
  const putInPatrol = (yearId, personId, sectionId, patrol, leads) =>
    db
      .prepare(
        `INSERT INTO patrol_members (scout_year_id, person_id, section_id, patrol, leads) VALUES (?, ?, ?, ?, ?)
         ON CONFLICT (scout_year_id, person_id, section_id) DO UPDATE SET patrol = excluded.patrol, leads = excluded.leads`,
      )
      .run(yearId, personId, sectionId, patrol, leads ? 1 : 0);

  // The sizaine or patrouille [name] of the section is made of [personIds], whatever one they were in,
  // and led by [leaderIds] among them, one, several or none: a new one, or the one named [from] until
  // now, which none of them left in it dissolves.
  r.add('PATCH', '/api/members/sections/:id/patrols', (ctx) => {
    const { sectionId, yearId, led } = ledIn(ctx, PATROL_BRANCHES);
    const { from, personIds, leaderIds } = ctx.body;
    const name = readPatrol(ctx.body.name, 'name');
    if (from !== null && typeof from !== 'string') throw new HttpError(400, 'invalid', { field: 'from' });
    if (!Array.isArray(personIds) || !personIds.every((p) => led.some((m) => m.id === p))) throw new HttpError(400, 'invalid', { field: 'personIds' });
    if (!Array.isArray(leaderIds) || !leaderIds.every((p) => personIds.includes(p))) throw new HttpError(400, 'invalid', { field: 'leaderIds' });
    if (led.some((m) => m.patrol !== null && m.patrol !== from && plain(m.patrol) === plain(name))) throw new HttpError(409, 'patrol_name_taken');
    tx(db, () => {
      for (const m of led) {
        if (personIds.includes(m.id)) putInPatrol(yearId, m.id, sectionId, name, leaderIds.includes(m.id));
        else if (m.patrol !== null && m.patrol === from) putInPatrol(yearId, m.id, sectionId, null, false);
      }
    });
    return { ok: true };
  });
  // One animé alone, put in a sizaine or patrouille of the section, in a new one, or in none (null),
  // leading it or not.
  r.add('PATCH', '/api/members/sections/:id/people/:personId/patrol', (ctx) => {
    const { sectionId, yearId, led } = ledIn(ctx, PATROL_BRANCHES);
    const person = oneOf(led, ctx);
    const typed = ctx.body.patrol === null ? null : readPatrol(ctx.body.patrol, 'patrol');
    // « bruns » typed beside « Bruns » is the same one.
    const patrol = typed && (led.find((m) => m.patrol !== null && plain(m.patrol) === plain(typed))?.patrol ?? typed);
    const { leads } = ctx.body;
    if (typeof leads !== 'boolean' || (leads && patrol === null)) throw new HttpError(400, 'invalid', { field: 'leads' });
    putInPatrol(yearId, person.id, sectionId, patrol, leads);
    return { ok: true };
  });
  // Which year an animé is in, in the section; the one their birth date gives is not kept, so that
  // they follow the rule again.
  r.add('PATCH', '/api/members/sections/:id/people/:personId/section-year', (ctx) => {
    const { branch, yearId, led } = ledIn(ctx, Object.keys(BRANCH_YEARS));
    const { id } = oneOf(led, ctx);
    const { from, years } = BRANCH_YEARS[branch];
    const n = int(ctx.body.sectionYear, 1, years, 'sectionYear');
    const { start_year } = db.prepare('SELECT start_year FROM scout_years WHERE id = ?').get(yearId);
    const { birth_date } = db.prepare('SELECT birth_date FROM people WHERE id = ?').get(id);
    const { byBirth } = sectionYear(branch, [LED], start_year, birth_date, null);
    db.prepare(
      `INSERT INTO counted_birth_years (scout_year_id, person_id, birth_year) VALUES (?, ?, ?)
       ON CONFLICT (person_id, scout_year_id) DO UPDATE SET birth_year = excluded.birth_year`,
    ).run(yearId, id, n === byBirth ? null : start_year - from - n + 1);
    return { ok: true };
  });
  r.add('GET', '/api/members/delegates', (ctx) => {
    if (!rightsOf(ctx.user).all) throw new HttpError(403, 'forbidden');
    const year = yearAsked(db, ctx);
    const yearId = year?.id ?? null;
    const card = cardsIn(yearId);
    const led = db.prepare(
      `SELECT DISTINCT s.name, s.branch FROM memberships m JOIN sections s ON s.id = m.section_id
       WHERE m.person_id = ? AND m.function <> ? AND m.scout_year_id = ?`,
    );
    const delegates = db
      .prepare(
        `SELECT p.*, ${ACCOUNT}, json_group_array(d.function) AS functions
         FROM delegates d JOIN people p ON p.id = d.person_id LEFT JOIN users u ON u.id = p.user_id
         WHERE d.scout_year_id = ? GROUP BY p.id`,
      )
      .all(yearId)
      .map((p) => ({
        ...card(p),
        functions: JSON.parse(p.functions),
        sections: led
          .all(p.id, LED, yearId)
          .sort(bySection)
          .map((s) => s.name),
      }))
      .sort(byPerson);
    return { year: year && scoutYearJson(year), delegates };
  });
  r.add('GET', '/api/admin/people', () => ({ people: listPeople(db, currentYearId(db)) }), admin);
  r.add(
    'PATCH',
    '/api/admin/people/:id',
    (ctx) => {
      const id = readId(ctx);
      const body = ctx.body ?? {};
      if (!db.prepare('SELECT 1 FROM people WHERE id = ?').get(id)) throw new HttpError(404, 'not_found');
      if ('cubTotem' in body) {
        const name = body.cubTotem === null ? '' : str(body.cubTotem, { max: 80, field: 'cubTotem' });
        db.prepare('UPDATE people SET cub_totem = ? WHERE id = ?').run(name || null, id);
        return { ok: true };
      }
      const { userId } = body;
      if (userId !== null && !Number.isInteger(userId)) throw new HttpError(400, 'invalid', { field: 'userId' });
      if (userId !== null) {
        if (!db.prepare('SELECT 1 FROM users WHERE id = ?').get(userId)) throw new HttpError(404, 'not_found');
        if (db.prepare('SELECT 1 FROM people WHERE user_id = ? AND id <> ?').get(userId, id)) {
          throw new HttpError(409, 'user_already_linked');
        }
      }
      db.prepare('UPDATE people SET user_id = ? WHERE id = ?').run(userId, id);
      return { ok: true };
    },
    admin,
  );
}
