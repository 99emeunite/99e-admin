import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { BRANCHES, scoutYearJson, sectionJson } from './admin.js';
import { LED } from './desk.js';

function comptaRights(db, userId) {
  const led = db
    .prepare(
      `SELECT m.section_id, s.branch, EXISTS (SELECT 1 FROM treasurers t WHERE t.person_id = p.id AND t.section_id = m.section_id) AS treasurer
       FROM people p JOIN memberships m ON m.person_id = p.id JOIN sections s ON s.id = m.section_id
       WHERE p.user_id = ? AND m.function <> ?`,
    )
    .all(userId, LED);
  const unitStaff = led.some((l) => l.branch === 'staff');
  return {
    reads: (sectionId) => unitStaff || led.some((l) => l.section_id === sectionId),
    writes: (sectionId) => led.some((l) => l.section_id === sectionId && l.treasurer),
    unitTreasurer: led.some((l) => l.branch === 'staff' && l.treasurer),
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

const bankAccountJson = (a) => ({ id: a.id, name: a.name, iban: a.iban });
const categoryJson = (c) => ({ id: c.id, kind: c.kind, name: c.name });

export function addComptaRoutes(r, db) {
  const admin = { auth: 'admin' };
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);

  r.add('GET', '/api/compta', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    const accounts = db.prepare('SELECT id, name, iban FROM bank_accounts WHERE section_id = ? ORDER BY name COLLATE NOCASE, id');
    return {
      years: db.prepare('SELECT id, start_year FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      activities: activities()
        .filter((a) => a.sectionIds.some(rights.reads))
        .map((a) => ({ ...a, canEdit: mayEdit(rights, a) })),
      sections: db
        .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
        .all()
        .filter((s) => rights.reads(s.id))
        .sort((a, b) => BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
        .map((s) => ({ ...sectionJson(s), canWrite: rights.writes(s.id), bankAccounts: accounts.all(s.id).map(bankAccountJson) })),
      unitTreasurer: rights.unitTreasurer,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  const unitTreasurer = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitTreasurer) throw new HttpError(403, 'forbidden');
  };
  const readBankAccount = (body, id = 0) => {
    const { name, iban: given } = body ?? {};
    const account = { name: str(name, { min: 1, max: 80, field: 'name' }), iban: iban(given) };
    if (db.prepare('SELECT 1 FROM bank_accounts WHERE iban = ? AND id <> ?').get(account.iban, id)) {
      throw new HttpError(409, 'iban_taken');
    }
    return account;
  };
  r.add('POST', '/api/compta/sections/:id/bank-accounts', (ctx) => {
    unitTreasurer(ctx);
    const sectionId = readId(ctx);
    if (!db.prepare('SELECT 1 FROM sections WHERE id = ?').get(sectionId)) throw new HttpError(404, 'not_found');
    const { name, iban } = readBankAccount(ctx.body);
    const row = db
      .prepare('INSERT INTO bank_accounts (section_id, name, iban, created_at) VALUES (?, ?, ?, ?) RETURNING id, name, iban')
      .get(sectionId, name, iban, Date.now());
    return { status: 201, body: bankAccountJson(row) };
  });
  r.add('PATCH', '/api/compta/bank-accounts/:id', (ctx) => {
    unitTreasurer(ctx);
    const id = readId(ctx);
    const { name, iban } = readBankAccount(ctx.body, id);
    const row = db.prepare('UPDATE bank_accounts SET name = ?, iban = ? WHERE id = ? RETURNING id, name, iban').get(name, iban, id);
    if (!row) throw new HttpError(404, 'not_found');
    return bankAccountJson(row);
  });
  r.add('DELETE', '/api/compta/bank-accounts/:id', (ctx) => {
    unitTreasurer(ctx);
    if (!db.prepare('DELETE FROM bank_accounts WHERE id = ?').run(readId(ctx)).changes) throw new HttpError(404, 'not_found');
    return { ok: true };
  });

  const activities = () =>
    db
      .prepare(
        `SELECT a.id, a.scout_year_id, a.name, a.common, json_group_array(s.section_id) AS sections
         FROM activities a JOIN activity_sections s ON s.activity_id = a.id
         GROUP BY a.id ORDER BY a.name COLLATE NOCASE, a.id`,
      )
      .all()
      .map((a) => ({ id: a.id, yearId: a.scout_year_id, name: a.name, common: !!a.common, sectionIds: JSON.parse(a.sections) }));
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
    const listed = db.prepare('INSERT INTO activity_sections (activity_id, section_id) VALUES (?, ?)');
    for (const s of sectionIds) listed.run(activityId, s);
  };
  const insertActivity = (yearId, name, sectionIds, common) => {
    const { id } = db
      .prepare('INSERT INTO activities (scout_year_id, name, common, created_at) VALUES (?, ?, ?, ?) RETURNING id')
      .get(yearId, name, common ? 1 : 0, Date.now());
    listIn(id, sectionIds);
    return { id, yearId, name, common, sectionIds };
  };
  const createActivity = (yearId, name, sectionIds, common) => ({
    status: 201,
    body: tx(db, () => insertActivity(yearId, name, sectionIds, common)),
  });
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
        if (nameTaken(to, a.name, a.sectionIds)) kept.push(a.name);
        else copied.push(insertActivity(to, a.name, a.sectionIds, true).name);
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
      db.prepare('DELETE FROM activity_sections WHERE activity_id = ?').run(activity.id);
      listIn(activity.id, sectionIds);
    });
    return { ...activity, name, sectionIds };
  });
  r.add('DELETE', '/api/compta/activities/:id', (ctx) => {
    const { id } = editableActivity(ctx);
    if (db.prepare('SELECT 1 FROM entries WHERE activity_id = ?').get(id)) throw new HttpError(409, 'activity_in_use');
    db.prepare('DELETE FROM activities WHERE id = ?').run(id);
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

  const isDate = (v) => {
    if (typeof v !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return false;
    const day = new Date(`${v}T00:00:00Z`);
    return !Number.isNaN(day.getTime()) && day.toISOString().startsWith(v);
  };
  const readEntry = (body, sectionId, kind) => {
    const { date, amount, activityId, categories, description, debtor, repaidOn } = body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    // Up to a billion euros: far beyond any section's books, well within a safe integer.
    if (!Number.isInteger(amount) || amount < 1 || amount > 100_000_000_000) throw new HttpError(400, 'invalid', { field: 'amount' });
    if (!Number.isInteger(activityId) || !db.prepare('SELECT 1 FROM activity_sections WHERE activity_id = ? AND section_id = ?').get(activityId, sectionId)) {
      throw new HttpError(400, 'invalid', { field: 'activityId' });
    }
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
    const named = debtor === null ? '' : str(debtor, { max: 80, field: 'debtor' });
    if (repaidOn !== null && !(named && isDate(repaidOn))) throw new HttpError(400, 'invalid', { field: 'repaidOn' });
    return {
      date,
      amount,
      activityId,
      categories: categories.map((c) => ({ categoryId: c.categoryId, amount: c.amount })),
      description: str(description, { min: 1, max: 200, field: 'description' }),
      debtor: named || null,
      repaidOn,
    };
  };
  const entries = (where, ...args) =>
    db
      .prepare(
        `SELECT e.id, e.section_id, e.kind, e.date, e.amount, e.activity_id, e.description, e.debtor, e.repaid_on,
                json_group_array(json_object('categoryId', c.category_id, 'amount', c.amount) ORDER BY c.rowid) AS categories
         FROM entries e JOIN entry_categories c ON c.entry_id = e.id JOIN activities a ON a.id = e.activity_id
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
        debtor: e.debtor,
        repaidOn: e.repaid_on,
      }));
  const splitInto = (entryId, categories) => {
    const line = db.prepare('INSERT INTO entry_categories (entry_id, category_id, amount) VALUES (?, ?, ?)');
    for (const c of categories) line.run(entryId, c.categoryId, c.amount);
  };
  const writableEntry = (ctx) => {
    const [entry] = entries('e.id = ?', readId(ctx));
    if (!entry) throw new HttpError(404, 'not_found');
    if (!comptaRights(db, ctx.user.id).writes(entry.sectionId)) throw new HttpError(403, 'forbidden');
    return entry;
  };

  r.add('GET', '/api/compta/sections/:id/years/:yearId/entries', (ctx) => {
    const sectionId = readId(ctx);
    const yearId = readId(ctx, 'yearId');
    const section = db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(sectionId);
    const year = db.prepare('SELECT id, start_year FROM scout_years WHERE id = ?').get(yearId);
    if (!section || !year) throw new HttpError(404, 'not_found');
    const rights = comptaRights(db, ctx.user.id);
    if (!rights.reads(sectionId)) throw new HttpError(403, 'forbidden');
    return {
      section: sectionJson(section),
      year: scoutYearJson(year),
      canWrite: rights.writes(sectionId),
      activities: activities()
        .filter((a) => a.yearId === yearId && a.sectionIds.includes(sectionId))
        .map((a) => ({ ...a, canEdit: mayEdit(rights, a) })),
      categories: db.prepare('SELECT id, kind, name FROM categories ORDER BY name, id').all().map(categoryJson),
      entries: entries('e.section_id = ? AND a.scout_year_id = ?', sectionId, yearId),
    };
  });
  r.add('POST', '/api/compta/sections/:id/entries', (ctx) => {
    const sectionId = readId(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const kind = ctx.body?.kind;
    if (!CATEGORY_KINDS.includes(kind)) throw new HttpError(400, 'invalid', { field: 'kind' });
    const e = readEntry(ctx.body, sectionId, kind);
    const id = tx(db, () => {
      const { id } = db
        .prepare(
          `INSERT INTO entries (section_id, activity_id, kind, date, amount, description, debtor, repaid_on, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
        )
        .get(sectionId, e.activityId, kind, e.date, e.amount, e.description, e.debtor, e.repaidOn, Date.now());
      splitInto(id, e.categories);
      return id;
    });
    return { status: 201, body: { id, sectionId, kind, ...e } };
  });
  r.add('PATCH', '/api/compta/entries/:id', (ctx) => {
    const entry = writableEntry(ctx);
    const e = readEntry(ctx.body, entry.sectionId, entry.kind);
    tx(db, () => {
      db.prepare('UPDATE entries SET activity_id = ?, date = ?, amount = ?, description = ?, debtor = ?, repaid_on = ? WHERE id = ?').run(
        e.activityId,
        e.date,
        e.amount,
        e.description,
        e.debtor,
        e.repaidOn,
        entry.id,
      );
      db.prepare('DELETE FROM entry_categories WHERE entry_id = ?').run(entry.id);
      splitInto(entry.id, e.categories);
    });
    return { id: entry.id, sectionId: entry.sectionId, kind: entry.kind, ...e };
  });
  r.add('DELETE', '/api/compta/entries/:id', (ctx) => {
    db.prepare('DELETE FROM entries WHERE id = ?').run(writableEntry(ctx).id);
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
        .prepare('SELECT 1 FROM memberships WHERE section_id = ? AND person_id = ? AND function <> ?')
        .get(sectionId, personId, LED);
      if (!leads) throw new HttpError(400, 'not_a_leader');
      db.prepare('INSERT OR IGNORE INTO treasurers (person_id, section_id) VALUES (?, ?)').run(personId, sectionId);
      return { ok: true };
    },
    admin,
  );
}
