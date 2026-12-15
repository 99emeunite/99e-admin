import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { BRANCHES, scoutYearJson, sectionJson } from './admin.js';
import { comptaRights, insertEntry, isAmount, isDate, readActivityId } from './compta.js';

// A payment QR code's communication holds 140 characters (EPC069-12), an entry's description 200.
const COMMUNICATION = 140;
const DESCRIPTION = 200;
const MAX_QUANTITY = 1000;
const MAX_LINES = 50;

const cut = (text, length) => (text.length > length ? `${text.slice(0, length - 1)}…` : text);

/** « Vente 12 : 3 × Calendrier, 2 × Gaufres », as the payer and the books read it. */
const describe = (id, lines) => `Vente ${id} : ${lines.map((l) => `${l.quantity} × ${l.name}`).join(', ')}`;

// The SEPA character set, which every bank takes in a transfer's communication: Latin letters
// without accents, digits and a few signs.
const sepa = (text) =>
  text
    .normalize('NFD')
    .replace(/\p{Mn}/gu, '')
    .replace(/×/g, 'x')
    .replace(/’/g, "'")
    .replace(/[œŒæÆß]/g, (c) => ({ œ: 'oe', Œ: 'OE', æ: 'ae', Æ: 'AE', ß: 'ss' })[c])
    .replace(/[^A-Za-z0-9/\-?:().,'+ ]/g, ' ')
    .replace(/ {2,}/g, ' ')
    .trim()
    .slice(0, COMMUNICATION);

/** 12,50 € as a payment QR code writes it: EUR12.50. */
const epcAmount = (cents) => `EUR${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, '0')}`;

/**
 * The text of a payment QR code (EPC069-12, version 002, in UTF-8: a SEPA credit transfer), which a
 * banking app reads to fill a transfer. No BIC: within the SEPA area the IBAN is enough.
 */
const epc = ({ holder, iban }, amount, communication) =>
  ['BCD', '002', '1', 'SCT', '', holder, iban, epcAmount(amount), '', '', communication].join('\n');

const total = (lines) => lines.reduce((sum, l) => sum + l.price * l.quantity, 0);

function saleJson(s) {
  const lines = JSON.parse(s.lines);
  const amount = total(lines);
  const description = describe(s.id, lines);
  return {
    id: s.id,
    sectionId: s.section_id,
    date: s.date,
    amount,
    lines,
    description: cut(description, DESCRIPTION),
    bankAccountId: s.bank_account_id,
    paid: s.paid === 1,
    seller: s.seller,
    // Only while it waits to be paid, to an account whose holder the QR code can name.
    qr: s.paid === 0 && s.holder !== null ? epc(s, amount, sepa(description)) : null,
  };
}

export function addSalesRoutes(r, db) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const sectionOf = (ctx) => {
    const section = db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(readId(ctx));
    if (!section) throw new HttpError(404, 'not_found');
    return section;
  };
  // A section's animateurs sell, and keep its articles.
  const leader = (ctx, sectionId) => {
    if (!comptaRights(db, ctx.user.id).leads(sectionId)) throw new HttpError(403, 'forbidden');
  };
  const readCategoryId = (categoryId) => {
    if (categoryId !== null && !(Number.isInteger(categoryId) && db.prepare(`SELECT 1 FROM categories WHERE id = ? AND kind = 'income'`).get(categoryId))) {
      throw new HttpError(400, 'invalid', { field: 'categoryId' });
    }
    return categoryId;
  };

  // An article's activity is one of its section's, not closed, of the current year; otherwise the
  // article is to edit, and its sales' lines have no activity.
  const activityOf = db.prepare(
    `SELECT s.closed, y.is_current FROM activities a JOIN scout_years y ON y.id = a.scout_year_id
     JOIN activity_sections s ON s.activity_id = a.id AND s.section_id = ? WHERE a.id = ?`,
  );
  const activityIssue = (activityId, sectionId) => {
    const activity = activityOf.get(sectionId, activityId);
    if (!activity) return 'not_listed';
    if (activity.closed) return 'closed';
    return activity.is_current ? null : 'other_year';
  };
  const readArticleActivityId = (activityId, sectionId) => {
    if (!(Number.isInteger(activityId) && activityIssue(activityId, sectionId) === null)) throw new HttpError(400, 'invalid', { field: 'activityId' });
    return activityId;
  };
  const articleJson = (a) => ({
    id: a.id,
    name: a.name,
    price: a.price,
    activityId: a.activity_id,
    categoryId: a.category_id,
    activityIssue: a.activity_id === null ? null : activityIssue(a.activity_id, a.section_id),
  });
  const ARTICLE = 'id, section_id, name, price, activity_id, category_id';
  const articles = (sectionId) =>
    db.prepare(`SELECT ${ARTICLE} FROM articles WHERE section_id = ? ORDER BY name COLLATE NOCASE, id`).all(sectionId).map(articleJson);

  const sales = (where, ...args) =>
    db
      .prepare(
        `SELECT s.id, s.section_id, s.date, s.bank_account_id, s.paid, u.name AS seller, b.holder, b.iban,
                (SELECT json_group_array(json_object('id', l.id, 'articleId', l.article_id, 'name', l.name, 'price', l.price, 'quantity', l.quantity,
                                                   'activityId', l.activity_id, 'categoryId', l.category_id, 'entryId', l.entry_id) ORDER BY l.id)
                 FROM sale_lines l WHERE l.sale_id = s.id) AS lines
         FROM sales s LEFT JOIN users u ON u.id = s.sold_by LEFT JOIN bank_accounts b ON b.id = s.bank_account_id
         WHERE ${where} ORDER BY s.date DESC, s.id DESC`,
      )
      .all(...args)
      .map(saleJson);
  const saleOf = (ctx) => {
    const [sale] = sales('s.id = ?', readId(ctx));
    if (!sale) throw new HttpError(404, 'not_found');
    leader(ctx, sale.sectionId);
    return sale;
  };

  r.add('GET', '/api/sales', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    const count = db.prepare(
      `SELECT COUNT(*) FILTER (WHERE paid = 0) AS unpaid,
              COUNT(*) FILTER (WHERE paid = 1 AND EXISTS (SELECT 1 FROM sale_lines l WHERE l.sale_id = s.id AND l.entry_id IS NULL)) AS to_validate
       FROM sales s WHERE section_id = ?`,
    );
    return {
      sections: db
        .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
        .all()
        .filter((s) => rights.reads(s.id))
        .sort((a, b) => rights.leads(b.id) - rights.leads(a.id) || BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
        .map((s) => {
          const { unpaid, to_validate: toValidate } = count.get(s.id);
          return { ...sectionJson(s), canSell: rights.leads(s.id), canValidate: rights.writes(s.id), unpaid, toValidate };
        }),
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  // Every sale of the section: the app works out each scout year's results from them.
  r.add('GET', '/api/sales/sections/:id', (ctx) => {
    const section = sectionOf(ctx);
    const rights = comptaRights(db, ctx.user.id);
    if (!rights.reads(section.id)) throw new HttpError(403, 'forbidden');
    const account = db.prepare('SELECT id, name, holder, iban FROM bank_accounts WHERE section_id = ? AND is_default').get(section.id);
    return {
      section: sectionJson(section),
      canSell: rights.leads(section.id),
      canValidate: rights.writes(section.id),
      articles: articles(section.id),
      account: account ?? null,
      sales: sales('s.section_id = ?', section.id),
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      activities: db
        .prepare(
          `SELECT a.id, a.scout_year_id, a.name, s.closed FROM activities a JOIN activity_sections s ON s.activity_id = a.id
           WHERE s.section_id = ? ORDER BY a.name COLLATE NOCASE, a.id`,
        )
        .all(section.id)
        .map((a) => ({ id: a.id, yearId: a.scout_year_id, name: a.name, closed: !!a.closed })),
      categories: db.prepare(`SELECT id, kind, name FROM categories WHERE kind = 'income' ORDER BY name, id`).all(),
    };
  });

  const readArticle = (body, sectionId, id = 0) => {
    const { name, price, activityId, categoryId } = body ?? {};
    const article = {
      name: str(name, { min: 1, max: 60, field: 'name' }),
      price,
      activityId: activityId === null ? null : readArticleActivityId(activityId, sectionId),
      categoryId: readCategoryId(categoryId),
    };
    if (!isAmount(price)) throw new HttpError(400, 'invalid', { field: 'price' });
    if (db.prepare('SELECT 1 FROM articles WHERE section_id = ? AND name = ? AND id <> ?').get(sectionId, article.name, id)) {
      throw new HttpError(409, 'article_name_taken');
    }
    return article;
  };
  const articleOf = (ctx) => {
    const article = db.prepare('SELECT id, section_id FROM articles WHERE id = ?').get(readId(ctx));
    if (!article) throw new HttpError(404, 'not_found');
    leader(ctx, article.section_id);
    return article;
  };
  r.add('POST', '/api/sales/sections/:id/articles', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { name, price, activityId, categoryId } = readArticle(ctx.body, sectionId);
    const row = db
      .prepare(`INSERT INTO articles (section_id, name, price, activity_id, category_id, created_at) VALUES (?, ?, ?, ?, ?, ?) RETURNING ${ARTICLE}`)
      .get(sectionId, name, price, activityId, categoryId, Date.now());
    return { status: 201, body: articleJson(row) };
  });
  // The sales made keep the name, the price, the activity and the category the article had then.
  r.add('PATCH', '/api/sales/articles/:id', (ctx) => {
    const article = articleOf(ctx);
    const { name, price, activityId, categoryId } = readArticle(ctx.body, article.section_id, article.id);
    return articleJson(
      db
        .prepare(`UPDATE articles SET name = ?, price = ?, activity_id = ?, category_id = ? WHERE id = ? RETURNING ${ARTICLE}`)
        .get(name, price, activityId, categoryId, article.id),
    );
  });
  // Several articles into another activity at once, those of a year gone into the new one's.
  r.add('POST', '/api/sales/sections/:id/articles/activity', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { articleIds, activityId } = ctx.body ?? {};
    const ofSection = db.prepare('SELECT 1 FROM articles WHERE id = ? AND section_id = ?');
    if (
      !Array.isArray(articleIds) ||
      !articleIds.length ||
      new Set(articleIds).size !== articleIds.length ||
      !articleIds.every((id) => Number.isInteger(id) && ofSection.get(id, sectionId))
    ) {
      throw new HttpError(400, 'invalid', { field: 'articleIds' });
    }
    readArticleActivityId(activityId, sectionId);
    db.prepare('UPDATE articles SET activity_id = ? WHERE id IN (SELECT value FROM json_each(?))').run(activityId, JSON.stringify(articleIds));
    return { articles: articles(sectionId) };
  });
  r.add('DELETE', '/api/sales/articles/:id', (ctx) => {
    db.prepare('DELETE FROM articles WHERE id = ?').run(articleOf(ctx).id);
    return { ok: true };
  });

  r.add('POST', '/api/sales/sections/:id/sales', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { date, lines } = ctx.body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    const article = db.prepare('SELECT id, name, price, activity_id, category_id FROM articles WHERE id = ? AND section_id = ?');
    const sold =
      Array.isArray(lines) &&
      lines.length > 0 &&
      lines.length <= MAX_LINES &&
      new Set(lines.map((l) => l?.articleId)).size === lines.length &&
      lines.every((l) => Number.isInteger(l?.articleId) && article.get(l.articleId, sectionId) && Number.isInteger(l.quantity) && l.quantity >= 1 && l.quantity <= MAX_QUANTITY);
    if (!sold) throw new HttpError(400, 'invalid', { field: 'lines' });
    const priced = lines.map((l) => ({ ...article.get(l.articleId, sectionId), quantity: l.quantity }));
    if (!isAmount(total(priced))) throw new HttpError(400, 'invalid', { field: 'lines' });
    const id = tx(db, () => {
      const { id } = db
        .prepare(
          `INSERT INTO sales (section_id, date, bank_account_id, sold_by, created_at)
           VALUES (?, ?, (SELECT id FROM bank_accounts WHERE section_id = ? AND is_default), ?, ?) RETURNING id`,
        )
        .get(sectionId, date, sectionId, ctx.user.id, Date.now());
      const line = db.prepare('INSERT INTO sale_lines (sale_id, article_id, name, price, quantity, activity_id, category_id) VALUES (?, ?, ?, ?, ?, ?, ?)');
      for (const l of priced) {
        const activityId = l.activity_id !== null && activityIssue(l.activity_id, sectionId) === null ? l.activity_id : null;
        line.run(id, l.id, l.name, l.price, l.quantity, activityId, l.category_id);
      }
      return id;
    });
    return { status: 201, body: sales('s.id = ?', id)[0] };
  });
  r.add('POST', '/api/sales/:id/paid', (ctx) => {
    const sale = saleOf(ctx);
    if (sale.paid) throw new HttpError(409, 'sale_paid');
    const { cash } = ctx.body ?? {};
    if (typeof cash !== 'boolean' || (!cash && sale.qr === null)) throw new HttpError(400, 'invalid', { field: 'cash' });
    db.prepare('UPDATE sales SET paid = 1, bank_account_id = CASE WHEN ? THEN NULL ELSE bank_account_id END WHERE id = ?').run(cash ? 1 : 0, sale.id);
    return sales('s.id = ?', sale.id)[0];
  });
  // Once an income, the sale goes with its entry.
  r.add('DELETE', '/api/sales/:id', (ctx) => {
    const sale = saleOf(ctx);
    if (sale.lines.some((l) => l.entryId !== null)) throw new HttpError(409, 'sale_validated');
    db.prepare('DELETE FROM sales WHERE id = ?').run(sale.id);
    return { ok: true };
  });

  // Each line goes into the activity and the category the treasurer chose for it, by default its
  // article's: a sale becomes one income per activity, split among its lines' categories.
  r.add('POST', '/api/sales/sections/:id/validate', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const { lines } = ctx.body ?? {};
    // A sale whose income was deleted from the books has its lines to validate again.
    const waiting = new Map();
    for (const sale of sales('s.section_id = ? AND s.paid = 1', sectionId)) {
      for (const line of sale.lines) if (line.entryId === null) waiting.set(line.id, sale);
    }
    const chosen = new Map(Array.isArray(lines) ? lines.map((l) => [l?.id, l]) : []);
    const toValidate = [...new Set([...chosen.keys()].map((id) => waiting.get(id)))];
    if (
      !chosen.size ||
      chosen.size !== lines.length ||
      toValidate.includes(undefined) ||
      !toValidate.every((sale) => sale.lines.every((l) => l.entryId !== null || chosen.has(l.id)))
    ) {
      throw new HttpError(400, 'invalid', { field: 'lines' });
    }
    for (const { activityId, categoryId } of chosen.values()) {
      readActivityId(db, activityId, sectionId);
      readCategoryId(categoryId);
    }
    tx(db, () => {
      const validated = db.prepare('UPDATE sale_lines SET entry_id = ? WHERE id = ?');
      for (const sale of toValidate) {
        const byActivity = Map.groupBy(
          sale.lines.filter((l) => chosen.has(l.id)),
          (l) => chosen.get(l.id).activityId,
        );
        for (const [activityId, group] of byActivity) {
          const byCategory = Map.groupBy(group, (l) => chosen.get(l.id).categoryId);
          const entryId = insertEntry(db, sectionId, 'income', {
            date: sale.date,
            amount: total(group),
            activityId,
            categories: [...byCategory].map(([categoryId, ls]) => ({ categoryId, amount: total(ls) })),
            description: cut(describe(sale.id, group), DESCRIPTION),
            counterpartyId: null,
            repaidOn: null,
            bankAccountId: sale.bankAccountId,
          });
          for (const l of group) validated.run(entryId, l.id);
        }
      }
    });
    return { sales: sales('s.id IN (SELECT value FROM json_each(?))', JSON.stringify(toValidate.map((s) => s.id))) };
  });
}
