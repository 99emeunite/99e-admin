import { HttpError, int, str, EMAIL_RE } from './http.js';
import { tx } from './db.js';
import { BRANCHES, scoutYearJson, sectionJson } from './admin.js';
import { IN_ROUTE, LED, cubTotems, currentYearId, listBySection, listFamilies, listPeople, sectionsLed, yearAsked } from './desk.js';
import { ADDRESS } from './smtp.js';
import { reminderEmail } from './reminder.js';
import { tellRepaid } from './debts.js';

export function comptaRights(db, userId) {
  const led = sectionsLed(db, userId);
  const unitStaff = led.some((l) => l.branch === 'staff');
  const leads = (sectionId) => led.some((l) => l.section_id === sectionId);
  return {
    leads,
    unitStaff,
    reads: (sectionId) => unitStaff || leads(sectionId),
    writes: (sectionId) => led.some((l) => l.section_id === sectionId && l.treasurer),
    unitTreasurer: led.some((l) => l.branch === 'staff' && l.treasurer),
    treasurer: led.some((l) => l.treasurer),
  };
}

/** Without spaces, in capitals, its check digits right (ISO 13616: the number moved round, mod 97). */
function iban(v) {
  const s = typeof v === 'string' ? v.replace(/\s+/g, '').toUpperCase() : '';
  const valid =
    /^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/.test(s) &&
    BigInt((s.slice(4) + s.slice(0, 4)).replace(/[A-Z]/g, (c) => c.charCodeAt(0) - 55)) % 97n === 1n;
  if (!valid) throw new HttpError(400, 'invalid', { field: 'iban' });
  return s;
}

// In cents, a billion euros: far beyond any section's books, well within a safe integer.
const MAX_AMOUNT = 100_000_000_000;

export const isDate = (v) => {
  if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
  const day = new Date(`${v}T00:00:00Z`);
  return !Number.isNaN(day.getTime()) && day.toISOString().startsWith(v);
};
export const isAmount = (v) => Number.isInteger(v) && v >= 1 && v <= MAX_AMOUNT;

export const bankAccountJson = (a) => ({
  id: a.id,
  name: a.name,
  holder: a.holder,
  iban: a.iban,
  isDefault: !!a.is_default,
  openingBalance: a.opening_balance,
});
const counterpartyJson = (c) => ({ id: c.id, kind: c.kind, personId: c.person_id, name: c.name, email: c.email, iban: c.iban });
const categoryJson = (c) => ({ id: c.id, kind: c.kind, name: c.name });

// Whether the counterparties p and cr are one person's: a member is once among the debtors and once
// among the creditors, someone from outside the unit is in each list under the same name.
const SAME_PARTY = '(p.person_id = cr.person_id OR (p.person_id IS NULL AND cr.person_id IS NULL AND p.name = cr.name COLLATE NOCASE))';

/**
 * Each operation as it moves the money of its section: in or, below zero, out of its cash
 * (account_id null) or one of its accounts, a transfer once on each side. An expense advanced by a
 * creditor, an invoice or an income due by a debtor moves money once repaid, on that day.
 */
export const MOVES = `
  SELECT section_id, id AS entry_id, NULL AS transfer_id, bank_account_id AS account_id,
         CASE kind WHEN 'income' THEN amount ELSE -amount END AS amount, COALESCE(repaid_on, date) AS day
  FROM entries WHERE counterparty_id IS NULL OR repaid_on IS NOT NULL
  UNION ALL SELECT section_id, NULL, id, from_account_id, -amount, date FROM transfers
  UNION ALL SELECT section_id, NULL, id, to_account_id, amount, date FROM transfers`;

const splitInto = (db, entryId, categories) => {
  const line = db.prepare('INSERT INTO entry_categories (entry_id, category_id, amount) VALUES (?, ?, ?)');
  for (const c of categories) line.run(entryId, c.categoryId, c.amount);
};

const UNIT_ORDER = 'a.position IS NULL, a.position, a.name COLLATE NOCASE, a.id';
/** What a query of a section's activities (activities a, activity_sections s) sorts by: where its treasurers put them, then those they have not placed, the common ones where the unit staff's put them, the others by name. */
export const ACTIVITY_ORDER = `s.position IS NULL, s.position, ${UNIT_ORDER}`;

/** The activity of the section an entry of a request's body is for, one the section has not closed. */
export function readActivityId(db, activityId, sectionId) {
  const activity =
    Number.isInteger(activityId) && db.prepare('SELECT closed FROM activity_sections WHERE activity_id = ? AND section_id = ?').get(activityId, sectionId);
  if (!activity) throw new HttpError(400, 'invalid', { field: 'activityId' });
  if (activity.closed) throw new HttpError(409, 'activity_closed');
  return activityId;
}

/** An income category of a request's body, or null for « Autre ». */
export function readIncomeCategoryId(db, categoryId) {
  if (categoryId !== null && !(Number.isInteger(categoryId) && db.prepare(`SELECT 1 FROM categories WHERE id = ? AND kind = 'income'`).get(categoryId))) {
    throw new HttpError(400, 'invalid', { field: 'categoryId' });
  }
  return categoryId;
}

/** An expense or an income of the section, its fields read as readEntry reads them; its id. */
export function insertEntry(db, sectionId, kind, e) {
  const { id } = db
    .prepare(
      `INSERT INTO entries (section_id, activity_id, kind, date, amount, description, counterparty_id, due_on, repaid_on, bank_account_id, created_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
    )
    .get(sectionId, e.activityId, kind, e.date, e.amount, e.description, e.counterpartyId, e.dueOn ?? null, e.repaidOn, e.bankAccountId, Date.now());
  splitInto(db, id, e.categories);
  return id;
}

/** The id of a member among the unit's debtors: one not yet among them becomes one, with their name and e-mail address from Desk. */
export const debtorOf = (db, personId) =>
  (
    db.prepare(`SELECT id FROM counterparties WHERE kind = 'income' AND person_id = ?`).get(personId) ??
    db
      .prepare(
        `INSERT INTO counterparties (kind, person_id, name, email, iban, created_at)
         SELECT 'income', id, first_name || ' ' || last_name, email, NULL, ? FROM people WHERE id = ? RETURNING id`,
      )
      .get(Date.now(), personId)
  ).id;

/**
 * An income of the section due by each member of [incomes], its fields read as readEntry reads them.
 * The incomes share the id of the first, for the books to show them together; their ids.
 */
export function insertMemberIncomes(db, sectionId, incomes) {
  const made = incomes.map(({ personId, ...e }) => insertEntry(db, sectionId, 'income', { ...e, counterpartyId: debtorOf(db, personId) }));
  db.prepare('UPDATE entries SET batch_id = ? WHERE id IN (SELECT value FROM json_each(?))').run(made[0], JSON.stringify(made));
  return made;
}

/** The section's account its payers are asked to pay into; undefined when it has none their bank can check the holder of. */
export const accountToPay = (db, sectionId) =>
  db.prepare('SELECT holder, iban FROM bank_accounts WHERE section_id = ? AND is_default AND holder IS NOT NULL').get(sectionId);

export function addComptaRoutes(r, db, mailer, notifications) {
  const admin = { auth: 'admin' };
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);

  r.add('GET', '/api/compta', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    return {
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      activities: activities()
        .filter((a) => a.sectionIds.some(rights.reads))
        .map((a) => ({ ...a, usedSectionIds: sectionsUsing(a.id), canEdit: mayEdit(rights, a) })),
      sections: db
        .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
        .all()
        .filter((s) => rights.reads(s.id))
        .sort((a, b) => ownFirst(rights, a.id) - ownFirst(rights, b.id) || BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
        .map((s) => ({
          ...sectionJson(s),
          canWrite: rights.writes(s.id),
          member: rights.leads(s.id),
          hasBankAccount: !!db.prepare('SELECT 1 FROM bank_accounts WHERE section_id = ?').get(s.id),
          totals: totalsOf(s.id),
        })),
      unitTreasurer: rights.unitTreasurer,
      unitStaff: rights.unitStaff,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
      driveLinked: driveLinked(),
    };
  });

  // A treasurer adds receipts from the Compta and from a section's page: only once their Drive is.
  const driveLinked = () => !!db.prepare('SELECT 1 FROM drive').get();
  const ownFirst = (rights, sectionId) => (rights.writes(sectionId) ? 0 : rights.leads(sectionId) ? 1 : 2);
  const totalsOf = (sectionId) =>
    db
      .prepare(
        `SELECT y.id AS yearId,
                COALESCE(SUM(CASE WHEN e.kind = 'income' THEN e.amount END), 0) AS income,
                COALESCE(SUM(CASE WHEN e.kind = 'expense' THEN e.amount END), 0) AS expenses
         FROM scout_years y LEFT JOIN activities a ON a.scout_year_id = y.id LEFT JOIN entries e ON e.activity_id = a.id AND e.section_id = ?
         GROUP BY y.id ORDER BY y.start_year DESC`,
      )
      .all(sectionId);

  const bankAccountsOf = (sectionId) =>
    db
      .prepare('SELECT id, name, holder, iban, is_default, opening_balance FROM bank_accounts WHERE section_id = ? ORDER BY name COLLATE NOCASE, id')
      .all(sectionId)
      .map(bankAccountJson);
  const unitTreasurer = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitTreasurer) throw new HttpError(403, 'forbidden');
  };
  const readOpeningBalance = (body) => {
    const { openingBalance } = body ?? {};
    if (!Number.isInteger(openingBalance) || Math.abs(openingBalance) > MAX_AMOUNT) throw new HttpError(400, 'invalid', { field: 'openingBalance' });
    return openingBalance;
  };
  const readBankAccount = (body, id = 0) => {
    const { name, holder, iban: given } = body ?? {};
    const account = {
      name: str(name, { min: 1, max: 80, field: 'name' }),
      // A payment QR code names the beneficiary in 70 characters at most (EPC069-12).
      holder: str(holder, { min: 1, max: 70, field: 'holder' }),
      iban: iban(given),
      openingBalance: readOpeningBalance(body),
    };
    if (db.prepare('SELECT 1 FROM bank_accounts WHERE iban = ? AND id <> ?').get(account.iban, id)) {
      throw new HttpError(409, 'iban_taken');
    }
    return account;
  };
  r.add('POST', '/api/compta/sections/:id/bank-accounts', (ctx) => {
    unitTreasurer(ctx);
    const sectionId = readId(ctx);
    if (!db.prepare('SELECT 1 FROM sections WHERE id = ?').get(sectionId)) throw new HttpError(404, 'not_found');
    const { name, holder, iban, openingBalance } = readBankAccount(ctx.body);
    const first = !db.prepare('SELECT 1 FROM bank_accounts WHERE section_id = ?').get(sectionId);
    const row = db
      .prepare(
        `INSERT INTO bank_accounts (section_id, name, holder, iban, is_default, opening_balance, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)
         RETURNING id, name, holder, iban, is_default, opening_balance`,
      )
      .get(sectionId, name, holder, iban, first ? 1 : 0, openingBalance, Date.now());
    return { status: 201, body: bankAccountJson(row) };
  });
  r.add('PATCH', '/api/compta/bank-accounts/:id', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    const { name, holder, iban, openingBalance } = readBankAccount(ctx.body, id);
    const row = db
      .prepare(
        'UPDATE bank_accounts SET name = ?, holder = ?, iban = ?, opening_balance = ? WHERE id = ? RETURNING id, name, holder, iban, is_default, opening_balance',
      )
      .get(name, holder, iban, openingBalance, id);
    if (!row) throw new HttpError(404, 'not_found');
    return bankAccountJson(row);
  });
  r.add('PATCH', '/api/compta/sections/:id/cash', (ctx) => {
    unitTreasurer(ctx);
    const openingBalance = readOpeningBalance(ctx.body);
    if (!db.prepare('UPDATE sections SET opening_cash = ? WHERE id = ?').run(openingBalance, readId(ctx)).changes) throw new HttpError(404, 'not_found');
    return { openingBalance };
  });
  r.add('POST', '/api/compta/bank-accounts/:id/default', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    const account = db.prepare('SELECT section_id FROM bank_accounts WHERE id = ?').get(id);
    if (!account) throw new HttpError(404, 'not_found');
    tx(db, () => {
      db.prepare('UPDATE bank_accounts SET is_default = 0 WHERE section_id = ?').run(account.section_id);
      db.prepare('UPDATE bank_accounts SET is_default = 1 WHERE id = ?').run(id);
    });
    return { ok: true };
  });
  // The section's default account gone, its first remaining one takes its place.
  r.add('DELETE', '/api/compta/bank-accounts/:id', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    const used = db.prepare(
      `SELECT 1 FROM entries WHERE bank_account_id = ? UNION ALL SELECT 1 FROM transfers WHERE ? IN (from_account_id, to_account_id)
       UNION ALL SELECT 1 FROM sales WHERE bank_account_id = ?`,
    );
    if (used.get(id, id, id)) throw new HttpError(409, 'bank_account_in_use');
    tx(db, () => {
      const gone = db.prepare('DELETE FROM bank_accounts WHERE id = ? RETURNING section_id, is_default').get(id);
      if (!gone) throw new HttpError(404, 'not_found');
      if (gone.is_default) {
        db.prepare('UPDATE bank_accounts SET is_default = 1 WHERE id = (SELECT MIN(id) FROM bank_accounts WHERE section_id = ?)').run(gone.section_id);
      }
    });
    return { ok: true };
  });

  const activities = () =>
    db
      .prepare(
        `SELECT a.id, a.scout_year_id, a.name, a.common, json_group_array(s.section_id) AS sections,
                json_group_array(s.section_id) FILTER (WHERE s.closed = 1) AS closed
         FROM activities a JOIN activity_sections s ON s.activity_id = a.id
         GROUP BY a.id ORDER BY ${UNIT_ORDER}`,
      )
      .all()
      .map((a) => ({
        id: a.id,
        yearId: a.scout_year_id,
        name: a.name,
        common: !!a.common,
        sectionIds: JSON.parse(a.sections),
        closedSectionIds: JSON.parse(a.closed),
      }));
  const activitiesOf = (sectionId, yearId) => {
    const byId = new Map(activities().map((a) => [a.id, a]));
    return db
      .prepare(
        `SELECT a.id FROM activities a JOIN activity_sections s ON s.activity_id = a.id
         WHERE s.section_id = ? AND a.scout_year_id = ? ORDER BY ${ACTIVITY_ORDER}`,
      )
      .all(sectionId, yearId)
      .map((a) => byId.get(a.id));
  };
  const mayEdit = (rights, a) => (a.common ? rights.unitTreasurer : rights.writes(a.sectionIds[0]));
  const readYear = (body, field = 'yearId') => {
    const yearId = body?.[field];
    if (!Number.isInteger(yearId) || !db.prepare('SELECT 1 FROM scout_years WHERE id = ?').get(yearId)) {
      throw new HttpError(400, 'invalid', { field });
    }
    return yearId;
  };
  const readSectionIds = (body) => {
    const ids = body?.sectionIds;
    const known = db.prepare('SELECT 1 FROM sections WHERE id = ?');
    if (!Array.isArray(ids) || !ids.length || new Set(ids).size !== ids.length || !ids.every((id) => Number.isInteger(id) && known.get(id))) {
      throw new HttpError(400, 'invalid', { field: 'sectionIds' });
    }
    return ids;
  };
  // Within a scout year, two activities a section lists do not share a name.
  const nameTaken = (yearId, name, sectionIds, id = 0) =>
    !!db
      .prepare(
        `SELECT 1 FROM activities a JOIN activity_sections s ON s.activity_id = a.id
         WHERE a.scout_year_id = ? AND a.name = ? COLLATE NOCASE AND a.id <> ? AND s.section_id IN (SELECT value FROM json_each(?))`,
      )
      .get(yearId, name, id, JSON.stringify(sectionIds));
  const readActivityName = (body, yearId, sectionIds, id = 0) => {
    const name = str(body?.name, { min: 1, max: 80, field: 'name' });
    if (nameTaken(yearId, name, sectionIds, id)) throw new HttpError(409, 'activity_name_taken');
    return name;
  };
  const listIn = (activityId, sectionIds) => {
    const listed = db.prepare('INSERT OR IGNORE INTO activity_sections (activity_id, section_id) VALUES (?, ?)');
    for (const s of sectionIds) listed.run(activityId, s);
  };
  const insertActivity = (yearId, name, sectionIds, common) => {
    const { id } = db
      .prepare('INSERT INTO activities (scout_year_id, name, common, created_at) VALUES (?, ?, ?, ?) RETURNING id')
      .get(yearId, name, common ? 1 : 0, Date.now());
    listIn(id, sectionIds);
    return { id, yearId, name, common, sectionIds, closedSectionIds: [] };
  };
  const placeAs = (fromId, toId) => db.prepare('UPDATE activities SET position = (SELECT position FROM activities WHERE id = ?) WHERE id = ?').run(fromId, toId);
  const createActivity = (yearId, name, sectionIds, common) => ({
    status: 201,
    body: tx(db, () => insertActivity(yearId, name, sectionIds, common)),
  });
  const sectionsUsing = (activityId) => db.prepare('SELECT DISTINCT section_id FROM entries WHERE activity_id = ? ORDER BY section_id').all(activityId).map((e) => e.section_id);
  const editableActivity = (ctx) => {
    const activity = activities().find((a) => a.id === readId(ctx));
    if (!activity) throw new HttpError(404, 'not_found');
    if (!mayEdit(comptaRights(db, ctx.user.id), activity)) throw new HttpError(403, 'forbidden');
    return activity;
  };

  r.add('POST', '/api/compta/sections/:id/activities', (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const yearId = readYear(ctx.body);
    return createActivity(yearId, readActivityName(ctx.body, yearId, [sectionId]), [sectionId], false);
  });
  r.add('POST', '/api/compta/activities', (ctx) => {
    unitTreasurer(ctx);
    const yearId = readYear(ctx.body);
    const sectionIds = readSectionIds(ctx.body);
    return createActivity(yearId, readActivityName(ctx.body, yearId, sectionIds), sectionIds, true);
  });
  // A common activity whose name one of its sections already has that year stays where it is.
  r.add('POST', '/api/compta/activities/copy', (ctx) => {
    unitTreasurer(ctx);
    const from = readYear(ctx.body, 'fromYearId');
    const to = readYear(ctx.body, 'toYearId');
    if (from === to) throw new HttpError(400, 'invalid', { field: 'toYearId' });
    return tx(db, () => {
      const copied = [];
      const kept = [];
      for (const a of activities().filter((x) => x.common && x.yearId === from)) {
        if (nameTaken(to, a.name, a.sectionIds)) {
          kept.push(a.name);
          continue;
        }
        placeAs(a.id, insertActivity(to, a.name, a.sectionIds, true).id);
        copied.push(a.name);
      }
      return { copied, kept };
    });
  });
  r.add('PATCH', '/api/compta/activities/:id', (ctx) => {
    const activity = editableActivity(ctx);
    const sectionIds = activity.common ? readSectionIds(ctx.body) : activity.sectionIds;
    const name = readActivityName(ctx.body, activity.yearId, sectionIds, activity.id);
    const left = db.prepare('SELECT 1 FROM entries WHERE activity_id = ? AND section_id NOT IN (SELECT value FROM json_each(?))');
    if (left.get(activity.id, JSON.stringify(sectionIds))) throw new HttpError(409, 'activity_section_in_use');
    tx(db, () => {
      db.prepare('UPDATE activities SET name = ? WHERE id = ?').run(name, activity.id);
      db.prepare('DELETE FROM activity_sections WHERE activity_id = ? AND section_id NOT IN (SELECT value FROM json_each(?))').run(
        activity.id,
        JSON.stringify(sectionIds),
      );
      listIn(activity.id, sectionIds);
    });
    return activities().find((a) => a.id === activity.id);
  });
  r.add('PATCH', '/api/compta/sections/:id/activities/:activityId/closed', (ctx) => {
    const sectionId = readId(ctx);
    const activityId = readId(ctx, 'activityId');
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const { closed } = ctx.body ?? {};
    if (typeof closed !== 'boolean') throw new HttpError(400, 'invalid', { field: 'closed' });
    const set = db.prepare('UPDATE activity_sections SET closed = ? WHERE activity_id = ? AND section_id = ?');
    if (!set.run(closed ? 1 : 0, activityId, sectionId).changes) throw new HttpError(404, 'not_found');
    return activities().find((a) => a.id === activityId);
  });
  // One added by someone else in the meantime is not in the list: it comes last.
  const readActivityOrder = (body, activities) => {
    const ids = body?.activityIds;
    const listed = new Set(activities.map((a) => a.id));
    if (!Array.isArray(ids) || !ids.length || new Set(ids).size !== ids.length || !ids.every((id) => listed.has(id))) {
      throw new HttpError(400, 'invalid', { field: 'activityIds' });
    }
    return JSON.stringify(ids);
  };
  r.add('PATCH', '/api/compta/sections/:id/years/:yearId/activities/order', (ctx) => {
    const sectionId = readId(ctx);
    const yearId = readId(ctx, 'yearId');
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const order = readActivityOrder(ctx.body, activitiesOf(sectionId, yearId));
    db.prepare(
      `UPDATE activity_sections SET position = (SELECT key FROM json_each(?) WHERE value = activity_id)
       WHERE section_id = ? AND activity_id IN (SELECT id FROM activities WHERE scout_year_id = ?)`,
    ).run(order, sectionId, yearId);
    return { ok: true };
  });
  r.add('PATCH', '/api/compta/years/:yearId/activities/order', (ctx) => {
    unitTreasurer(ctx);
    const yearId = readId(ctx, 'yearId');
    const order = readActivityOrder(ctx.body, activities().filter((a) => a.common && a.yearId === yearId));
    db.prepare(
      'UPDATE activities SET position = (SELECT key FROM json_each(?) WHERE value = activities.id) WHERE common = 1 AND scout_year_id = ?',
    ).run(order, yearId);
    return { ok: true };
  });
  r.add('DELETE', '/api/compta/activities/:id', (ctx) => {
    const { id } = editableActivity(ctx);
    const sectionIds = sectionsUsing(id);
    if (sectionIds.length) throw new HttpError(409, 'activity_in_use', { sectionIds });
    db.prepare('DELETE FROM activities WHERE id = ?').run(id);
    return { ok: true };
  });
  // Each section with entries in a common activity gets one of its own instead, closed and placed as
  // it was, with what the section has in it: its entries, its articles and the lines of its sales.
  r.add('POST', '/api/compta/activities/:id/split', (ctx) => {
    const activity = editableActivity(ctx);
    if (!activity.common) throw new HttpError(400, 'invalid', { field: 'id' });
    tx(db, () => {
      for (const sectionId of sectionsUsing(activity.id)) {
        const own = insertActivity(activity.yearId, activity.name, [sectionId], false);
        db.prepare(
          `UPDATE activity_sections SET (closed, position) = (SELECT closed, position FROM activity_sections WHERE activity_id = ? AND section_id = ?)
           WHERE activity_id = ?`,
        ).run(activity.id, sectionId, own.id);
        placeAs(activity.id, own.id);
        db.prepare('UPDATE entries SET activity_id = ? WHERE activity_id = ? AND section_id = ?').run(own.id, activity.id, sectionId);
        db.prepare('UPDATE articles SET activity_id = ? WHERE activity_id = ? AND section_id = ?').run(own.id, activity.id, sectionId);
        db.prepare('UPDATE sale_lines SET activity_id = ? WHERE activity_id = ? AND sale_id IN (SELECT id FROM sales WHERE section_id = ?)').run(own.id, activity.id, sectionId);
      }
      db.prepare('DELETE FROM activities WHERE id = ?').run(activity.id);
    });
    return { ok: true };
  });

  const CATEGORY_KINDS = ['expense', 'income'];
  const readCategoryName = (body, kind, id = 0) => {
    const name = str(body?.name, { min: 1, max: 80, field: 'name' });
    if (db.prepare('SELECT 1 FROM categories WHERE kind = ? AND name = ? AND id <> ?').get(kind, name, id)) {
      throw new HttpError(409, 'category_name_taken');
    }
    return name;
  };
  r.add('GET', '/api/compta/categories', (ctx) => ({
    categories: db.prepare('SELECT id, kind, name FROM categories ORDER BY name, id').all().map(categoryJson),
    unitTreasurer: comptaRights(db, ctx.user.id).unitTreasurer,
  }));
  r.add('POST', '/api/compta/categories', (ctx) => {
    unitTreasurer(ctx);
    const kind = ctx.body?.kind;
    if (!CATEGORY_KINDS.includes(kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    const name = readCategoryName(ctx.body, kind);
    const row = db
      .prepare('INSERT INTO categories (kind, name, created_at) VALUES (?, ?, ?) RETURNING id, kind, name')
      .get(kind, name, Date.now());
    return { status: 201, body: categoryJson(row) };
  });
  r.add('PATCH', '/api/compta/categories/:id', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    const category = db.prepare('SELECT kind FROM categories WHERE id = ?').get(id);
    if (!category) throw new HttpError(404, 'not_found');
    const name = readCategoryName(ctx.body, category.kind, id);
    return categoryJson(db.prepare('UPDATE categories SET name = ? WHERE id = ? RETURNING id, kind, name').get(name, id));
  });
  r.add('DELETE', '/api/compta/categories/:id', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    if (db.prepare('SELECT 1 FROM entry_categories WHERE category_id = ?').get(id)) throw new HttpError(409, 'category_in_use');
    if (!db.prepare('DELETE FROM categories WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
    return { ok: true };
  });

  const treasurer = (ctx) => {
    if (!comptaRights(db, ctx.user.id).treasurer) throw new HttpError(403, 'forbidden');
  };
  const counterparties = () =>
    db.prepare('SELECT id, kind, person_id, name, email, iban FROM counterparties ORDER BY name COLLATE NOCASE, id').all().map(counterpartyJson);
  const readCounterparty = (body) => {
    const { name, email, iban: given } = body ?? {};
    const address = email === null ? '' : str(email, { max: 200, field: 'email' });
    if (address && !EMAIL_RE.test(address)) throw new HttpError(400, 'invalid', { field: 'email' });
    const account = given === null ? '' : str(given, { max: 50, field: 'iban' });
    return {
      name: str(name, { min: 1, max: 80, field: 'name' }),
      email: address || null,
      iban: account ? iban(account) : null,
    };
  };
  r.add('GET', '/api/compta/people', (ctx) => {
    treasurer(ctx);
    return { people: listPeople(db, yearAsked(db, ctx)?.id ?? null) };
  });
  // A member is once at most among the creditors, and once among the debtors: the one already there
  // is chosen rather than another made.
  r.add('POST', '/api/compta/counterparties', (ctx) => {
    treasurer(ctx);
    const { kind, personId } = ctx.body ?? {};
    if (!CATEGORY_KINDS.includes(kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    if (personId !== null && !(Number.isInteger(personId) && db.prepare('SELECT 1 FROM people WHERE id = ?').get(personId))) {
      throw new HttpError(400, 'invalid', { field: 'personId' });
    }
    const c = readCounterparty(ctx.body);
    if (personId !== null && db.prepare('SELECT 1 FROM counterparties WHERE kind = ? AND person_id = ?').get(kind, personId)) throw new HttpError(409, 'counterparty_taken');
    const row = db
      .prepare('INSERT INTO counterparties (kind, person_id, name, email, iban, created_at) VALUES (?, ?, ?, ?, ?, ?) RETURNING id, kind, person_id, name, email, iban')
      .get(kind, personId, c.name, c.email, c.iban, Date.now());
    return { status: 201, body: counterpartyJson(row) };
  });
  r.add('PATCH', '/api/compta/counterparties/:id', (ctx) => {
    treasurer(ctx);
    const c = readCounterparty(ctx.body);
    const row = db
      .prepare('UPDATE counterparties SET name = ?, email = ?, iban = ? WHERE id = ? RETURNING id, kind, person_id, name, email, iban')
      .get(c.name, c.email, c.iban, readId(ctx));
    if (!row) throw new HttpError(404, 'not_found');
    return counterpartyJson(row);
  });

  const readEntry = (body, sectionId, kind) => {
    // An invoice alone has a due date.
    const { date, amount, activityId, categories, description, counterpartyId, dueOn = null, repaidOn, bankAccountId } = body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (!isAmount(amount)) throw new HttpError(400, 'invalid', { field: 'amount' });
    readActivityId(db, activityId, sectionId);
    const ofKind = db.prepare('SELECT 1 FROM categories WHERE id = ? AND kind = ?');
    const split =
      Array.isArray(categories) &&
      categories.length > 0 &&
      categories.every(
        (c) =>
          (c?.categoryId === null || (Number.isInteger(c?.categoryId) && ofKind.get(c.categoryId, kind))) &&
          Number.isInteger(c.amount) &&
          c.amount > 0,
      ) &&
      new Set(categories.map((c) => c.categoryId)).size === categories.length &&
      categories.reduce((sum, c) => sum + c.amount, 0) === amount;
    if (!split) throw new HttpError(400, 'invalid', { field: 'categories' });
    const counterparty = counterpartyId === null || (Number.isInteger(counterpartyId) && db.prepare('SELECT 1 FROM counterparties WHERE id = ? AND kind = ?').get(counterpartyId, kind));
    if (!counterparty) throw new HttpError(400, 'invalid', { field: 'counterpartyId' });
    if (dueOn !== null && !(kind === 'expense' && counterpartyId !== null && isDate(dueOn))) throw new HttpError(400, 'invalid', { field: 'dueOn' });
    if (repaidOn !== null && !(counterpartyId !== null && isDate(repaidOn))) throw new HttpError(400, 'invalid', { field: 'repaidOn' });
    const account =
      bankAccountId === null ||
      (Number.isInteger(bankAccountId) && db.prepare('SELECT 1 FROM bank_accounts WHERE id = ? AND section_id = ?').get(bankAccountId, sectionId));
    if (!account) throw new HttpError(400, 'invalid', { field: 'bankAccountId' });
    return {
      date,
      amount,
      activityId,
      categories: categories.map((c) => ({ categoryId: c.categoryId, amount: c.amount })),
      description: str(description, { min: 1, max: 200, field: 'description' }),
      counterpartyId,
      dueOn,
      repaidOn,
      bankAccountId,
    };
  };
  // The party of an entry is the first of its person's counterparties, for the books to show them once.
  const entries = (where, ...args) =>
    db
      .prepare(
        `SELECT e.id, e.section_id, e.kind, e.date, e.amount, e.activity_id, e.description, e.counterparty_id, cr.name AS counterparty_name, cr.person_id,
                (SELECT MIN(p.id) FROM counterparties p WHERE ${SAME_PARTY}) AS party_id,
                e.due_on, e.repaid_on, e.bank_account_id, e.batch_id,
                (SELECT COUNT(*) FROM entry_receipts r WHERE r.entry_id = e.id) AS receipts,
                (SELECT json_group_array(r.receipt_id ORDER BY r.receipt_id) FROM entry_receipts r WHERE r.entry_id = e.id) AS receipt_ids,
                json_group_array(json_object('categoryId', c.category_id, 'amount', c.amount) ORDER BY c.rowid) AS categories
         FROM entries e JOIN entry_categories c ON c.entry_id = e.id JOIN activities a ON a.id = e.activity_id
         LEFT JOIN counterparties cr ON cr.id = e.counterparty_id
         WHERE ${where} GROUP BY e.id ORDER BY e.date DESC, e.id DESC`,
      )
      .all(...args)
      .map((e) => ({
        id: e.id,
        sectionId: e.section_id,
        kind: e.kind,
        date: e.date,
        amount: e.amount,
        activityId: e.activity_id,
        categories: JSON.parse(e.categories),
        description: e.description,
        counterpartyId: e.counterparty_id,
        counterpartyName: e.counterparty_name,
        personId: e.person_id,
        partyId: e.party_id,
        dueOn: e.due_on,
        repaidOn: e.repaid_on,
        bankAccountId: e.bank_account_id,
        batchId: e.batch_id,
        // The apps installed before receiptIds count them.
        receipts: e.receipts,
        receiptIds: JSON.parse(e.receipt_ids),
      }));
  // Whom the section may charge an income for a scout year, once for each section they are in then: its
  // members and the animateurs of the others, as all of the Route and of the unit staff are, or every
  // member of the unit for the unit staff's.
  const chargeableBy = (sectionId, yearId) => {
    const { branch } = db.prepare('SELECT branch FROM sections WHERE id = ?').get(sectionId);
    return listBySection(db, yearId).filter((p) => p.leader || p.sectionId === sectionId || branch === 'staff');
  };
  // The unit's lists, and the section's debtors and creditors by default not yet in them, without an
  // id until a treasurer chooses one (POST /api/compta/counterparties): its members, or every member of
  // the unit for the unit staff's, are its debtors, and its animateurs its creditors.
  const counterpartiesOf = (sectionId, yearId) => {
    const listed = counterparties();
    const has = new Set(listed.map((c) => `${c.kind} ${c.personId}`));
    const { branch } = db.prepare('SELECT branch FROM sections WHERE id = ?').get(sectionId);
    const debtors = chargeableBy(sectionId, yearId).filter((p) => branch === 'staff' || p.sectionId === sectionId);
    const byDefault = (kind, people) =>
      [...new Map(people.map((p) => [p.id, p])).values()]
        .filter((p) => !has.has(`${kind} ${p.id}`))
        .map((p) => counterpartyJson({ id: null, kind, person_id: p.id, name: p.name, email: p.email, iban: null }));
    return [
      ...listed,
      ...byDefault('income', debtors),
      ...byDefault('expense', debtors.filter((p) => p.sectionId === sectionId && p.leader)),
    ];
  };
  // The totem and the louveteau totem of each member who has one, to search them by.
  const totems = (yearId) => {
    const inMeute = cubTotems(db, yearId);
    return db
      .prepare('SELECT id, totem FROM people')
      .all()
      .map((p) => [p.id, [p.totem, inMeute.get(p.id)].filter(Boolean)])
      .filter(([, names]) => names.length > 0);
  };
  const writableEntry = (ctx) => {
    const [entry] = entries('e.id = ?', readId(ctx));
    if (!entry) throw new HttpError(404, 'not_found');
    if (!comptaRights(db, ctx.user.id).writes(entry.sectionId)) throw new HttpError(403, 'forbidden');
    return entry;
  };
  const openEntry = (ctx) => {
    const entry = writableEntry(ctx);
    const { closed } = db.prepare('SELECT closed FROM activity_sections WHERE activity_id = ? AND section_id = ?').get(entry.activityId, entry.sectionId);
    if (closed) throw new HttpError(409, 'activity_closed');
    return entry;
  };

  // The entries of the section a treasurer chose together: all of them are changed, or none.
  const openEntryIds = (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const { entryIds } = ctx.body ?? {};
    const chosen = Array.isArray(entryIds) && entryIds.length > 0 && entryIds.every(Number.isInteger) && new Set(entryIds).size === entryIds.length;
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'entryIds' });
    const ids = JSON.stringify(entryIds);
    const found = db
      .prepare(
        `SELECT s.closed FROM entries e JOIN activity_sections s ON s.activity_id = e.activity_id AND s.section_id = e.section_id
         WHERE e.section_id = ? AND e.id IN (SELECT value FROM json_each(?))`,
      )
      .all(sectionId, ids);
    if (found.length !== entryIds.length) throw new HttpError(404, 'not_found');
    if (found.some((e) => e.closed)) throw new HttpError(409, 'activity_closed');
    return { sectionId, ids };
  };

  // What the section's cash and each of its accounts hold on the day, today or the last of the
  // year if it is over: what they held at first, and every operation of every year until then.
  const balancesOf = (sectionId, year) => {
    const today = new Date().toISOString().slice(0, 10);
    const last = `${year.start_year + 1}-08-31`;
    const on = today < last ? today : last;
    const held = new Map(
      db
        .prepare(`SELECT account_id, SUM(amount) AS amount FROM (${MOVES}) WHERE section_id = ? AND day <= ? GROUP BY account_id`)
        .all(sectionId, on)
        .map((b) => [b.account_id, b.amount]),
    );
    const { opening_cash: openingCash } = db.prepare('SELECT opening_cash FROM sections WHERE id = ?').get(sectionId);
    const opening = [{ id: null, openingBalance: openingCash }, ...bankAccountsOf(sectionId)];
    return {
      balancesOn: on,
      cashOpeningBalance: openingCash,
      balances: opening.map((a) => ({ bankAccountId: a.id, amount: a.openingBalance + (held.get(a.id) ?? 0) })),
    };
  };
  r.add('GET', '/api/compta/sections/:id/years/:yearId/entries', (ctx) => {
    const sectionId = readId(ctx);
    const yearId = readId(ctx, 'yearId');
    const section = db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(sectionId);
    const year = db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(yearId);
    if (!section || !year) throw new HttpError(404, 'not_found');
    const rights = comptaRights(db, ctx.user.id);
    if (!rights.reads(sectionId)) throw new HttpError(403, 'forbidden');
    const canWrite = rights.writes(sectionId);
    const ofYear = entries('e.section_id = ? AND a.scout_year_id = ?', sectionId, yearId);
    const inEntries = new Set(ofYear.map((e) => e.personId));
    return {
      section: sectionJson(section),
      year: scoutYearJson(year),
      canWrite,
      unitTreasurer: rights.unitTreasurer,
      // Who reads every section, and someone's entries in each.
      unitStaff: rights.unitStaff,
      driveLinked: driveLinked(),
      activities: activitiesOf(sectionId, yearId).map((a) => ({ ...a, canEdit: mayEdit(rights, a) })),
      categories: db.prepare('SELECT id, kind, name FROM categories ORDER BY name, id').all().map(categoryJson),
      bankAccounts: bankAccountsOf(sectionId),
      // Their e-mail addresses and accounts are the treasurers' to repay them by.
      counterparties: canWrite ? counterpartiesOf(sectionId, yearId) : [],
      // Those its treasurers may charge an income each.
      members: canWrite ? chargeableBy(sectionId, yearId).map((m) => ({ id: m.id, name: m.name, sectionName: m.sectionName, leader: m.leader, patrol: m.patrol })) : [],
      entries: ofYear,
      // Its treasurers may choose anyone of the unit as a counterparty.
      totems: Object.fromEntries(totems(yearId).filter(([id]) => canWrite || inEntries.has(id))),
      transfers: transfers(
        'section_id = ? AND date >= ? AND date < ?',
        sectionId,
        `${year.start_year}-09-01`,
        `${year.start_year + 1}-09-01`,
      ),
      ...balancesOf(sectionId, year),
    };
  });
  // Entries of any section, each with its section's and its activity's names.
  const named = (list) => {
    const sectionName = new Map(db.prepare('SELECT id, name FROM sections').all().map((s) => [s.id, s.name]));
    const activityName = new Map(activities().map((a) => [a.id, a.name]));
    return list.map((e) => ({ ...e, sectionName: sectionName.get(e.sectionId), activityName: activityName.get(e.activityId) }));
  };
  // Who owes what across the sections: the unit staff's, who read them all.
  r.add('GET', '/api/compta/years/:yearId/families', (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitStaff) throw new HttpError(403, 'forbidden');
    const yearId = readId(ctx, 'yearId');
    const year = db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(yearId);
    if (!year) throw new HttpError(404, 'not_found');
    return {
      year: scoutYearJson(year),
      families: listFamilies(db, yearId).map((f) => ({
        ...f,
        members: f.members.map((m) => ({ ...m, entries: named(entries('cr.person_id = ? AND a.scout_year_id = ?', m.id, yearId)) })),
      })),
    };
  });
  // Every counterparty of the person a counterparty is, the first first.
  const partyOf = (counterpartyId) =>
    db
      .prepare(`SELECT p.id, p.kind, p.person_id, p.name, p.email, p.iban FROM counterparties cr JOIN counterparties p ON ${SAME_PARTY} WHERE cr.id = ? ORDER BY p.id`)
      .all(counterpartyId);
  const OF_PARTY = 'e.counterparty_id IN (SELECT value FROM json_each(?))';
  // A person's income and expenses of the year in every section the user reads: the unit staff's
  // treasurers see what they owe, or are owed, across the unit.
  r.add('GET', '/api/compta/years/:yearId/counterparties/:counterpartyId/entries', (ctx) => {
    const yearId = readId(ctx, 'yearId');
    const party = partyOf(readId(ctx, 'counterpartyId'));
    if (!db.prepare('SELECT 1 FROM scout_years WHERE id = ?').get(yearId) || party.length === 0) throw new HttpError(404, 'not_found');
    const rights = comptaRights(db, ctx.user.id);
    const all = entries(`a.scout_year_id = ? AND ${OF_PARTY}`, yearId, JSON.stringify(party.map((c) => c.id)));
    return { entries: named(all.filter((e) => rights.reads(e.sectionId))) };
  });
  // The line of a bank statement an operation is entered from: it is matched with it at once.
  const readBankLineId = (body, sectionId) => {
    const { bankLineId = null } = body;
    const ofSection = db.prepare('SELECT 1 FROM bank_lines l JOIN bank_accounts a ON a.id = l.bank_account_id WHERE l.id = ? AND a.section_id = ?');
    if (bankLineId !== null && !(Number.isInteger(bankLineId) && ofSection.get(bankLineId, sectionId))) {
      throw new HttpError(400, 'invalid', { field: 'bankLineId' });
    }
    return bankLineId;
  };
  const matchLine = (lineId, { entryId = null, transferId = null }) =>
    db.prepare('INSERT INTO bank_line_operations (line_id, entry_id, transfer_id) VALUES (?, ?, ?)').run(lineId, entryId, transferId);

  r.add('POST', '/api/compta/sections/:id/entries', (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const kind = ctx.body?.kind;
    if (!CATEGORY_KINDS.includes(kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    const e = readEntry(ctx.body, sectionId, kind);
    const { receiptId } = ctx.body;
    const proved =
      receiptId === undefined ||
      (kind === 'expense' && Number.isInteger(receiptId) && db.prepare('SELECT 1 FROM receipts WHERE id = ? AND section_id = ?').get(receiptId, sectionId));
    if (!proved) throw new HttpError(400, 'invalid', { field: 'receiptId' });
    const bankLineId = readBankLineId(ctx.body, sectionId);
    const id = tx(db, () => {
      const id = insertEntry(db, sectionId, kind, e);
      if (bankLineId !== null) matchLine(bankLineId, { entryId: id });
      if (receiptId !== undefined) db.prepare('INSERT INTO entry_receipts (entry_id, receipt_id) VALUES (?, ?)').run(id, receiptId);
      return id;
    });
    return { status: 201, body: entries('e.id = ?', id)[0] };
  });
  // An income for each member chosen, due by them until they pay it.
  r.add('POST', '/api/compta/sections/:id/member-incomes', (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const e = readEntry(ctx.body, sectionId, 'income');
    if (e.counterpartyId !== null) throw new HttpError(400, 'invalid', { field: 'counterpartyId' });
    const { personIds } = ctx.body;
    const { scout_year_id: yearId } = db.prepare('SELECT scout_year_id FROM activities WHERE id = ?').get(e.activityId);
    const members = new Set(chargeableBy(sectionId, yearId).map((m) => m.id));
    const chosen =
      Array.isArray(personIds) && personIds.length > 0 && personIds.every((id) => members.has(id)) && new Set(personIds).size === personIds.length;
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'personIds' });
    const ids = tx(db, () => insertMemberIncomes(db, sectionId, personIds.map((personId) => ({ ...e, personId }))));
    return { status: 201, body: { entries: ids.map((id) => entries('e.id = ?', id)[0]) } };
  });
  r.add('PATCH', '/api/compta/entries/:id', (ctx) => {
    const entry = openEntry(ctx);
    const e = readEntry(ctx.body, entry.sectionId, entry.kind);
    // An app installed before the invoices sends no due date: the invoice keeps its own.
    const dueOn = e.dueOn ?? entry.dueOn;
    if (dueOn !== null && e.counterpartyId === null) throw new HttpError(400, 'invalid', { field: 'counterpartyId' });
    tx(db, () => {
      db.prepare(
        'UPDATE entries SET activity_id = ?, date = ?, amount = ?, description = ?, counterparty_id = ?, due_on = ?, repaid_on = ?, bank_account_id = ? WHERE id = ?',
      ).run(e.activityId, e.date, e.amount, e.description, e.counterpartyId, dueOn, e.repaidOn, e.bankAccountId, entry.id);
      db.prepare('DELETE FROM entry_categories WHERE entry_id = ?').run(entry.id);
      splitInto(db, entry.id, e.categories);
    });
    if (entry.repaidOn === null) tellRepaid(db, notifications, [entry.id], ctx.user.id);
    return entries('e.id = ?', entry.id)[0];
  });
  // The day a debtor or a creditor is repaid, all an entry of a closed activity may still change.
  r.add('PATCH', '/api/compta/entries/:id/repaid', (ctx) => {
    const entry = writableEntry(ctx);
    const { repaidOn } = ctx.body ?? {};
    if (repaidOn !== null && !(entry.counterpartyId !== null && isDate(repaidOn))) throw new HttpError(400, 'invalid', { field: 'repaidOn' });
    db.prepare('UPDATE entries SET repaid_on = ? WHERE id = ?').run(repaidOn, entry.id);
    if (entry.repaidOn === null) tellRepaid(db, notifications, [entry.id], ctx.user.id);
    return entries('e.id = ?', entry.id)[0];
  });
  r.add('DELETE', '/api/compta/entries/:id', (ctx) => {
    db.prepare('DELETE FROM entries WHERE id = ?').run(openEntry(ctx).id);
    return { ok: true };
  });

  r.add('POST', '/api/compta/sections/:id/entries/move', (ctx) => {
    const { sectionId, ids } = openEntryIds(ctx);
    const activityId = readActivityId(db, ctx.body.activityId, sectionId);
    db.prepare('UPDATE entries SET activity_id = ? WHERE id IN (SELECT value FROM json_each(?))').run(activityId, ids);
    return { ok: true };
  });
  r.add('POST', '/api/compta/sections/:id/entries/delete', (ctx) => {
    db.prepare('DELETE FROM entries WHERE id IN (SELECT value FROM json_each(?))').run(openEntryIds(ctx).ids);
    return { ok: true };
  });

  /** Whether [personId], null for someone from outside the unit, is an animateur, in the Route or of the unit staff that year. */
  const isFamiliar = (personId, yearId) =>
    !!db
      .prepare(
        `SELECT 1 FROM memberships m JOIN sections s ON s.id = m.section_id
         WHERE m.person_id = ? AND m.scout_year_id = ? AND (m.function <> ? OR ${IN_ROUTE})`,
      )
      .get(personId, yearId, LED);

  // Where someone stands with the section for the year, as its treasurer writes it to them: the
  // income they still owe and the expenses still to repay them, as a debtor and as a creditor. Whom
  // it may be sent to: their own addresses and, for a member, those of the contacts Desk gives them.
  // No e-mail once all is settled. Its payment QR code is for the section's default account, when a
  // payer's bank can check its holder.
  const reminderOf = (ctx) => {
    const sectionId = readId(ctx);
    const yearId = readId(ctx, 'yearId');
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const year = db.prepare('SELECT start_year FROM scout_years WHERE id = ?').get(yearId);
    const counterpartyId = readId(ctx, 'counterpartyId');
    const party = partyOf(counterpartyId);
    if (!year || party.length === 0) throw new HttpError(404, 'not_found');
    const ids = JSON.stringify(party.map((c) => c.id));
    const activityName = new Map(activities().map((a) => [a.id, a.name]));
    const outstanding = entries(`e.section_id = ? AND a.scout_year_id = ? AND ${OF_PARTY} AND e.repaid_on IS NULL`, sectionId, yearId, ids)
      .reverse()
      .map((e) => ({ kind: e.kind, date: e.date, amount: e.amount, description: e.description, activity: activityName.get(e.activityId), dueOn: e.dueOn }));
    const due = outstanding.filter((e) => e.kind === 'income');
    const owed = outstanding.filter((e) => e.kind === 'expense');
    const personId = party[0].person_id;
    const known = db
      .prepare(
        `SELECT NULL AS kind, first_name, last_name, email, 0 AS place FROM people WHERE id = ?
         UNION ALL SELECT kind, first_name, last_name, email, id FROM contacts WHERE person_id = ? ORDER BY place`,
      )
      .all(personId, personId)
      .map((c) => ({ kind: c.kind, name: [c.first_name, c.last_name].filter(Boolean).join(' '), email: c.email }));
    const recipients = new Map();
    for (const c of [...party.map((c) => ({ kind: null, name: c.name, email: c.email })), ...known]) {
      if (c.email && ADDRESS.test(c.email) && !recipients.has(c.email.toLowerCase())) recipients.set(c.email.toLowerCase(), c);
    }
    return {
      of: [sectionId, yearId, counterpartyId],
      recipients: [...recipients.values()],
      email:
        outstanding.length > 0
          ? reminderEmail({
              name: party.find((c) => c.id === counterpartyId).name,
              section: db.prepare('SELECT name FROM sections WHERE id = ?').get(sectionId).name,
              year: `${year.start_year}-${year.start_year + 1}`,
              due,
              owed,
              account: accountToPay(db, sectionId),
              iban: party.find((c) => c.kind === 'expense' && c.iban)?.iban,
              treasurer: ctx.user.name,
              familiar: isFamiliar(personId, yearId),
            })
          : null,
      sent: db
        .prepare(
          `SELECT e.sent_at, e.recipients, u.name FROM reminders r JOIN emails e ON e.id = r.email_id LEFT JOIN users u ON u.id = e.sent_by
           WHERE r.section_id = ? AND r.scout_year_id = ? AND r.counterparty_id IN (SELECT value FROM json_each(?)) ORDER BY e.id DESC`,
        )
        .all(sectionId, yearId, ids)
        .map((e) => ({ sentAt: e.sent_at, to: JSON.parse(e.recipients), sentBy: e.name })),
    };
  };
  const REMINDER = '/api/compta/sections/:id/years/:yearId/counterparties/:counterpartyId/reminder';
  r.add('GET', REMINDER, (ctx) => {
    const { recipients, email, sent } = reminderOf(ctx);
    // The QR code as its text: the application draws it, as the Ventes'.
    return { mail: mailer.setup !== null, recipients, preview: email && { subject: email.subject, text: email.text, qr: email.qr }, sent };
  });
  r.add('POST', REMINDER, async (ctx) => {
    const { of, recipients, email } = reminderOf(ctx);
    if (!email) throw new HttpError(409, 'nothing_due');
    const { to } = ctx.body ?? {};
    const offered = new Set(recipients.map((c) => c.email));
    if (!(Array.isArray(to) && to.length > 0 && to.every((a) => offered.has(a)) && new Set(to).size === to.length)) {
      throw new HttpError(400, 'invalid', { field: 'to' });
    }
    const { subject, text, html, images } = email;
    const sent = await mailer.send({ kind: 'reminder', to, subject, text, html, images, sentBy: ctx.user.id });
    db.prepare('INSERT INTO reminders (email_id, section_id, scout_year_id, counterparty_id) VALUES (?, ?, ?, ?)').run(sent.id, ...of);
    return { status: 201, body: { sentAt: sent.sentAt, to: sent.to, sentBy: sent.sentBy } };
  });

  const readTransfer = (body, sectionId) => {
    const { date, amount, fromAccountId, toAccountId, description } = body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (!isAmount(amount)) throw new HttpError(400, 'invalid', { field: 'amount' });
    const ofSection = db.prepare('SELECT 1 FROM bank_accounts WHERE id = ? AND section_id = ?');
    const account = (id) => id === null || (Number.isInteger(id) && ofSection.get(id, sectionId));
    if (!account(fromAccountId)) throw new HttpError(400, 'invalid', { field: 'fromAccountId' });
    if (!account(toAccountId) || toAccountId === fromAccountId) throw new HttpError(400, 'invalid', { field: 'toAccountId' });
    const text = description === null ? '' : str(description, { max: 200, field: 'description' });
    return { date, amount, fromAccountId, toAccountId, description: text || null };
  };
  const transfers = (where, ...args) =>
    db
      .prepare(
        `SELECT id, section_id, date, amount, from_account_id, to_account_id, description FROM transfers
         WHERE ${where} ORDER BY date DESC, id DESC`,
      )
      .all(...args)
      .map((t) => ({
        id: t.id,
        sectionId: t.section_id,
        date: t.date,
        amount: t.amount,
        fromAccountId: t.from_account_id,
        toAccountId: t.to_account_id,
        description: t.description,
      }));
  const writableTransfer = (ctx) => {
    const [transfer] = transfers('id = ?', readId(ctx));
    if (!transfer) throw new HttpError(404, 'not_found');
    if (!comptaRights(db, ctx.user.id).writes(transfer.sectionId)) throw new HttpError(403, 'forbidden');
    return transfer;
  };
  r.add('POST', '/api/compta/sections/:id/transfers', (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const t = readTransfer(ctx.body, sectionId);
    const bankLineId = readBankLineId(ctx.body, sectionId);
    const id = tx(db, () => {
      const { id } = db
        .prepare(
          `INSERT INTO transfers (section_id, date, amount, from_account_id, to_account_id, description, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id`,
        )
        .get(sectionId, t.date, t.amount, t.fromAccountId, t.toAccountId, t.description, Date.now());
      if (bankLineId !== null) matchLine(bankLineId, { transferId: id });
      return id;
    });
    return { status: 201, body: transfers('id = ?', id)[0] };
  });
  r.add('PATCH', '/api/compta/transfers/:id', (ctx) => {
    const transfer = writableTransfer(ctx);
    const t = readTransfer(ctx.body, transfer.sectionId);
    db.prepare('UPDATE transfers SET date = ?, amount = ?, from_account_id = ?, to_account_id = ?, description = ? WHERE id = ?').run(
      t.date,
      t.amount,
      t.fromAccountId,
      t.toAccountId,
      t.description,
      transfer.id,
    );
    return transfers('id = ?', transfer.id)[0];
  });
  r.add('DELETE', '/api/compta/transfers/:id', (ctx) => {
    db.prepare('DELETE FROM transfers WHERE id = ?').run(writableTransfer(ctx).id);
    return { ok: true };
  });

  r.add(
    'PATCH',
    '/api/admin/sections/:id/people/:personId',
    (ctx) => {
      const sectionId = readId(ctx);
      const personId = readId(ctx, 'personId');
      const { treasurer } = ctx.body ?? {};
      if (typeof treasurer !== 'boolean') throw new HttpError(400, 'invalid', { field: 'treasurer' });
      if (!treasurer) {
        db.prepare('DELETE FROM treasurers WHERE section_id = ? AND person_id = ?').run(sectionId, personId);
        return { ok: true };
      }
      const leads = db
        .prepare('SELECT 1 FROM memberships WHERE section_id = ? AND person_id = ? AND function <> ? AND scout_year_id = ?')
        .get(sectionId, personId, LED, currentYearId(db));
      if (!leads) throw new HttpError(400, 'not_a_leader');
      db.prepare('INSERT OR IGNORE INTO treasurers (person_id, section_id) VALUES (?, ?)').run(personId, sectionId);
      return { ok: true };
    },
    admin,
  );
}
