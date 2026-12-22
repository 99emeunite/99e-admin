import { HttpError, int } from './http.js';
import { tx } from './db.js';
import { scoutYearJson, sectionJson } from './admin.js';
import { comptaRights, insertMemberIncomes, isAmount, isDate, readActivityId, readIncomeCategoryId } from './compta.js';
import { LED, byPerson, cubTotem, sectionsLed } from './desk.js';

// The unit's amounts, in cents, for a year before any was entered.
const DEFAULT_RATES = { one: 12000, two: 11000, three: 10000, leader: 5000, route: 2500 };
const RATES = ['one', 'two', 'three', 'leader', 'route'];

/**
 * What a member owes for the year: an animateur and a member of the Route the same, any other animé
 * less the more such animés their family has.
 */
const amountOf = (rates, m, animes) => {
  if (m.leader) return rates.leader;
  if (m.route) return rates.route;
  return [rates.one, rates.two, rates.three][Math.min(animes, 3) - 1];
};

/** « Cotisation 2026-2027 : 2 animés de la famille », as the books and the debtor read it. */
const describe = (year, m, animes) => {
  const label = `Cotisation ${year.start_year}-${year.start_year + 1}`;
  if (m.leader) return `${label} : animateur`;
  if (m.route) return `${label} : Route`;
  return animes > 1 ? `${label} : ${animes} animés de la famille` : label;
};

export function addDuesRoutes(r, db) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const yearOf = (ctx) => {
    const year = db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(readId(ctx, 'yearId'));
    if (!year) throw new HttpError(404, 'not_found');
    return year;
  };
  const unitStaff = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitStaff) throw new HttpError(403, 'forbidden');
  };
  // The dues go into the books the unit treasurer keeps.
  const booksOf = (userId) => {
    const kept = sectionsLed(db, userId).find((l) => l.branch === 'staff' && l.treasurer);
    return kept && db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(kept.section_id);
  };

  const ratesOf = (year) => {
    const row = db
      .prepare(
        `SELECT y.start_year, r.one, r.two, r.three, r.leader, r.route FROM dues_rates r JOIN scout_years y ON y.id = r.scout_year_id
         WHERE y.start_year <= ? ORDER BY y.start_year DESC LIMIT 1`,
      )
      .get(year.start_year);
    if (!row) return { rates: DEFAULT_RATES, ratesFrom: null };
    const { start_year: from, ...rates } = row;
    return { rates, ratesFrom: from };
  };

  /** Every member of the unit by family, a member alone as a family of their own, with what they owe for [year] and the dues they have. */
  const familiesOf = (year, rates) => {
    const dues = Map.groupBy(
      db
        .prepare(
          `SELECT d.person_id, e.id, e.amount, e.repaid_on FROM dues d JOIN entries e ON e.id = d.entry_id
           JOIN activities a ON a.id = e.activity_id WHERE a.scout_year_id = ? ORDER BY e.id`,
        )
        .all(year.id),
      (d) => d.person_id,
    );
    const held = Map.groupBy(
      db.prepare('SELECT m.person_id, m.function, s.branch FROM memberships m JOIN sections s ON s.id = m.section_id').all(),
      (m) => m.person_id,
    );
    const members = db
      .prepare(
        `SELECT p.id, p.first_name, p.last_name, p.totem, p.cub_totem, p.family, json_group_array(DISTINCT s.name) AS sections,
                -- The unit's Route is Desk's « Clan Iama »; its members' functions there, « Iama local » or
                -- « Animateur », are not « Scout », though they lead nobody.
                MAX(m.function <> ? AND s.branch NOT IN ('route', 'iama')) AS leader,
                MAX(s.branch IN ('route', 'iama')) AS route
         FROM people p JOIN memberships m ON m.person_id = p.id JOIN sections s ON s.id = m.section_id GROUP BY p.id`,
      )
      .all(LED)
      .map((p) => ({
        family: p.family,
        id: p.id,
        firstName: p.first_name,
        lastName: p.last_name,
        totem: p.totem,
        cubTotem: cubTotem(held.get(p.id), p.cub_totem)?.name ?? null,
        sections: JSON.parse(p.sections),
        leader: p.leader === 1,
        route: p.leader === 0 && p.route === 1,
        dues: (dues.get(p.id) ?? []).map((d) => ({ entryId: d.id, amount: d.amount, repaidOn: d.repaid_on })),
      }))
      .sort(byPerson);
    return [...Map.groupBy(members, (m) => m.family ?? m.id).values()].map((family) => {
      const animes = family.filter((m) => !m.leader && !m.route).length;
      return {
        key: family[0].family,
        animes,
        members: family.map(({ family: _, ...m }) => ({ ...m, amount: amountOf(rates, m, animes) })),
      };
    });
  };

  const dues = (ctx, year) => {
    const { rates, ratesFrom } = ratesOf(year);
    const { unitTreasurer } = comptaRights(db, ctx.user.id);
    const books = unitTreasurer && booksOf(ctx.user.id);
    return {
      year: scoutYearJson(year),
      rates,
      ratesFrom,
      canEdit: unitTreasurer,
      books: books ? sectionJson(books) : null,
      activities: books
        ? db
            .prepare(
              `SELECT a.id, a.name FROM activities a JOIN activity_sections s ON s.activity_id = a.id
               WHERE s.section_id = ? AND a.scout_year_id = ? AND s.closed = 0 ORDER BY a.name COLLATE NOCASE, a.id`,
            )
            .all(books.id, year.id)
        : [],
      categories: db.prepare(`SELECT id, kind, name FROM categories WHERE kind = 'income' ORDER BY name, id`).all(),
      families: familiesOf(year, rates),
    };
  };

  r.add('GET', '/api/dues', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    return {
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      unitStaff: rights.unitStaff,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  r.add('GET', '/api/dues/years/:yearId', (ctx) => {
    unitStaff(ctx);
    return dues(ctx, yearOf(ctx));
  });

  r.add('PATCH', '/api/dues/years/:yearId/rates', (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitTreasurer) throw new HttpError(403, 'forbidden');
    const year = yearOf(ctx);
    const rates = Object.fromEntries(RATES.map((k) => [k, ctx.body?.[k]]));
    for (const k of RATES) if (!isAmount(rates[k])) throw new HttpError(400, 'invalid', { field: k });
    db.prepare(
      `INSERT INTO dues_rates (scout_year_id, one, two, three, leader, route, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (scout_year_id) DO UPDATE SET one = excluded.one, two = excluded.two, three = excluded.three, leader = excluded.leader,
         route = excluded.route, updated_at = excluded.updated_at`,
    ).run(year.id, rates.one, rates.two, rates.three, rates.leader, rates.route, Date.now());
    return dues(ctx, year);
  });

  // An income for each member chosen who has no due for the year yet, of the amount the rule gives;
  // the year keeps the amounts it was generated with.
  r.add('POST', '/api/dues/years/:yearId/generate', (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitTreasurer) throw new HttpError(403, 'forbidden');
    const year = yearOf(ctx);
    const books = booksOf(ctx.user.id);
    const { date, activityId, categoryId, personIds } = ctx.body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    readActivityId(db, activityId, books.id);
    if (!db.prepare('SELECT 1 FROM activities WHERE id = ? AND scout_year_id = ?').get(activityId, year.id)) {
      throw new HttpError(400, 'invalid', { field: 'activityId' });
    }
    readIncomeCategoryId(db, categoryId);
    const { rates, ratesFrom } = ratesOf(year);
    const due = new Map(
      familiesOf(year, rates).flatMap((f) =>
        f.members.filter((m) => !m.dues.length).map((m) => [m.id, { amount: m.amount, description: describe(year, m, f.animes) }]),
      ),
    );
    const chosen =
      Array.isArray(personIds) && personIds.length > 0 && new Set(personIds).size === personIds.length && personIds.every((id) => due.has(id));
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'personIds' });
    const account = db.prepare('SELECT id FROM bank_accounts WHERE section_id = ? AND is_default').get(books.id);
    tx(db, () => {
      if (ratesFrom !== year.start_year) {
        db.prepare('INSERT INTO dues_rates (scout_year_id, one, two, three, leader, route, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)').run(
          year.id,
          rates.one,
          rates.two,
          rates.three,
          rates.leader,
          rates.route,
          Date.now(),
        );
      }
      const incomes = personIds.map((personId) => {
        const { amount, description } = due.get(personId);
        return {
          personId,
          date,
          amount,
          activityId,
          categories: [{ categoryId, amount }],
          description,
          repaidOn: null,
          bankAccountId: account?.id ?? null,
        };
      });
      const record = db.prepare('INSERT INTO dues (entry_id, person_id) VALUES (?, ?)');
      insertMemberIncomes(db, books.id, incomes).forEach((entryId, i) => record.run(entryId, personIds[i]));
    });
    return { status: 201, body: dues(ctx, year) };
  });
}
