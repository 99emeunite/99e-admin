import { HttpError, JPEG_START, fileBytes, int, startsWith, str } from './http.js';
import { tx } from './db.js';
import { BRANCHES, scoutYearJson, sectionJson } from './admin.js';
import { ACTIVITY_ORDER, comptaRights, debtorOf, insertEntry, isAmount, isDate, readActivityId, readIncomeCategoryId } from './compta.js';
import { currentYearId, listPeople } from './desk.js';
import { inFileName } from './drive.js';
import { epc, sepa } from './epc.js';

// An entry's description holds 200 characters.
const DESCRIPTION = 200;
const MAX_QUANTITY = 1000;
const MAX_LINES = 50;
// The app sends 512 pixels a side at most (app/lib/core/shrink.dart), well under it.
const MAX_IMAGE = 512 * 1024;

// What a sale made without a connection is called: six of the letters and digits no one takes for
// another, drawn by the app (app/lib/data/outbox.dart).
const REFERENCE = /^[A-HJ-NP-Z2-9]{6}$/;

const cut = (text, length) => (text.length > length ? `${text.slice(0, length - 1)}…` : text);

/** « Vente 12 : 3 × Calendrier, 2 × Gaufres », as the payer and the books read it; « Vente K7Q2MX : … » for one made without a connection. */
const describe = (sale, lines) => `Vente ${sale.reference ?? sale.id} : ${lines.map((l) => `${l.quantity} × ${l.name}`).join(', ')}`;

const total = (lines) => lines.reduce((sum, l) => sum + l.price * l.quantity, 0);

function saleJson(s) {
  const lines = JSON.parse(s.lines);
  const amount = total(lines);
  const description = describe(s, lines);
  return {
    id: s.id,
    reference: s.reference,
    sectionId: s.section_id,
    date: s.date,
    amount,
    lines,
    description: cut(description, DESCRIPTION),
    bankAccountId: s.bank_account_id,
    paid: s.paid === 1,
    debtorId: s.counterparty_id,
    debtor: s.debtor,
    seller: s.seller,
    // Only while it waits to be paid, to an account whose holder the QR code can name.
    qr: s.paid === 0 && s.counterparty_id === null && s.holder !== null ? epc(s, amount, sepa(description)) : null,
  };
}

// Paid, or on credit to a member: for a treasurer to validate.
const OVER = '(s.paid = 1 OR s.counterparty_id IS NOT NULL)';

/** How many sales of the section wait to be paid, and to be validated into its books. */
export const salesCount = (db, sectionId) =>
  db
    .prepare(
      `SELECT COUNT(*) FILTER (WHERE NOT ${OVER}) AS unpaid,
              COUNT(*) FILTER (WHERE ${OVER} AND EXISTS (SELECT 1 FROM sale_lines l WHERE l.sale_id = s.id AND l.entry_id IS NULL)) AS toValidate
       FROM sales s WHERE section_id = ?`,
    )
    .get(sectionId);

export function addSalesRoutes(r, db, drive) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const sectionOf = (ctx) => {
    const section = db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(readId(ctx));
    if (!section) throw new HttpError(404, 'not_found');
    return section;
  };
  // A section's animateurs sell, and keep its lists and their articles.
  const leader = (ctx, sectionId) => {
    if (!comptaRights(db, ctx.user.id).leads(sectionId)) throw new HttpError(403, 'forbidden');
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
  const lists = (sectionId) =>
    db
      .prepare('SELECT id, name, on_sale FROM article_lists WHERE section_id = ? ORDER BY name COLLATE NOCASE')
      .all(sectionId)
      .map((l) => ({ id: l.id, name: l.name, onSale: l.on_sale === 1 }));
  const articleJson = (a) => ({
    id: a.id,
    listIds: JSON.parse(a.lists),
    name: a.name,
    price: a.price,
    activityId: a.activity_id,
    categoryId: a.category_id,
    onSale: a.on_sale === 1,
    imageId: a.image_id,
    activityIssue: a.activity_id === null ? null : activityIssue(a.activity_id, a.section_id),
  });
  const articlesWhere = (where, ...args) =>
    db
      .prepare(
        `SELECT a.id, a.section_id, a.name, a.price, a.activity_id, a.category_id, a.on_sale, i.id AS image_id,
                (SELECT json_group_array(l.list_id ORDER BY l.list_id) FROM listed_articles l WHERE l.article_id = a.id) AS lists
         FROM articles a LEFT JOIN article_images i ON i.article_id = a.id WHERE ${where} ORDER BY a.name COLLATE NOCASE, a.id`,
      )
      .all(...args)
      .map(articleJson);
  const articles = (sectionId) => articlesWhere('a.section_id = ?', sectionId);

  const sales = (where, ...args) =>
    db
      .prepare(
        `SELECT s.id, s.reference, s.section_id, s.date, s.bank_account_id, s.paid, s.counterparty_id, c.name AS debtor, u.name AS seller, b.holder, b.iban,
                (SELECT json_group_array(json_object('id', l.id, 'articleId', l.article_id, 'name', l.name, 'price', l.price, 'quantity', l.quantity,
                                                   'activityId', l.activity_id, 'categoryId', l.category_id, 'entryId', l.entry_id) ORDER BY l.id)
                 FROM sale_lines l WHERE l.sale_id = s.id) AS lines
         FROM sales s LEFT JOIN users u ON u.id = s.sold_by LEFT JOIN bank_accounts b ON b.id = s.bank_account_id
              LEFT JOIN counterparties c ON c.id = s.counterparty_id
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
    return {
      sections: db
        .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
        .all()
        .filter((s) => rights.reads(s.id))
        .sort((a, b) => rights.leads(b.id) - rights.leads(a.id) || BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
        .map((s) => ({ ...sectionJson(s), canSell: rights.leads(s.id), canValidate: rights.writes(s.id), ...salesCount(db, s.id) })),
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
      driveLinked: !!drive.linked(),
      lists: lists(section.id),
      articles: articles(section.id),
      account: account ?? null,
      // Those its animateurs may sell to on credit: the whole unit, of which they read no more here
      // than what tells one member from another.
      members: rights.leads(section.id)
        ? listPeople(db, currentYearId(db)).map(({ id, firstName, lastName, totem, cubTotem, sections }) => ({ id, firstName, lastName, totem, cubTotem, sections }))
        : [],
      sales: sales('s.section_id = ?', section.id),
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      activities: db
        .prepare(
          `SELECT a.id, a.scout_year_id, a.name, s.closed FROM activities a JOIN activity_sections s ON s.activity_id = a.id
           WHERE s.section_id = ? ORDER BY ${ACTIVITY_ORDER}`,
        )
        .all(section.id)
        .map((a) => ({ id: a.id, yearId: a.scout_year_id, name: a.name, closed: !!a.closed })),
      categories: db.prepare(`SELECT id, kind, name FROM categories WHERE kind = 'income' ORDER BY name, id`).all(),
    };
  });

  const readOnSale = (onSale) => {
    if (typeof onSale !== 'boolean') throw new HttpError(400, 'invalid', { field: 'onSale' });
    return onSale ? 1 : 0;
  };
  const readList = (body, sectionId, id = 0) => {
    const { name, onSale } = body ?? {};
    const list = { name: str(name, { min: 1, max: 60, field: 'name' }), onSale: readOnSale(onSale) };
    if (db.prepare('SELECT 1 FROM article_lists WHERE section_id = ? AND name = ? AND id <> ?').get(sectionId, list.name, id)) {
      throw new HttpError(409, 'list_name_taken');
    }
    return list;
  };
  const listOf = (ctx) => {
    const list = db.prepare('SELECT id, section_id FROM article_lists WHERE id = ?').get(readId(ctx));
    if (!list) throw new HttpError(404, 'not_found');
    leader(ctx, list.section_id);
    return list;
  };
  r.add('POST', '/api/sales/sections/:id/lists', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { name, onSale } = readList(ctx.body, sectionId);
    const { id } = db
      .prepare('INSERT INTO article_lists (section_id, name, on_sale, created_at) VALUES (?, ?, ?, ?) RETURNING id')
      .get(sectionId, name, onSale, Date.now());
    return { status: 201, body: lists(sectionId).find((l) => l.id === id) };
  });
  r.add('PATCH', '/api/sales/lists/:id', (ctx) => {
    const list = listOf(ctx);
    const { name, onSale } = readList(ctx.body, list.section_id, list.id);
    db.prepare('UPDATE article_lists SET name = ?, on_sale = ? WHERE id = ?').run(name, onSale, list.id);
    return lists(list.section_id).find((l) => l.id === list.id);
  });
  r.add('DELETE', '/api/sales/lists/:id', (ctx) => {
    const list = listOf(ctx);
    const alone = db.prepare(
      `SELECT 1 FROM listed_articles l WHERE l.list_id = ?
       AND NOT EXISTS (SELECT 1 FROM listed_articles o WHERE o.article_id = l.article_id AND o.list_id <> l.list_id)`,
    );
    if (alone.get(list.id)) throw new HttpError(409, 'list_has_articles');
    db.prepare('DELETE FROM article_lists WHERE id = ?').run(list.id);
    return { ok: true };
  });

  const readListIds = (listIds, sectionId) => {
    const ofSection = db.prepare('SELECT 1 FROM article_lists WHERE id = ? AND section_id = ?');
    if (
      !Array.isArray(listIds) ||
      !listIds.length ||
      new Set(listIds).size !== listIds.length ||
      !listIds.every((id) => Number.isInteger(id) && ofSection.get(id, sectionId))
    ) {
      throw new HttpError(400, 'invalid', { field: 'listIds' });
    }
    return listIds;
  };
  const setLists = (articleId, listIds) => {
    db.prepare('DELETE FROM listed_articles WHERE article_id = ?').run(articleId);
    db.prepare('INSERT INTO listed_articles (article_id, list_id) SELECT ?, value FROM json_each(?)').run(articleId, JSON.stringify(listIds));
  };
  const readArticle = (body, sectionId, id = 0) => {
    const { listIds, name, price, activityId, categoryId, onSale } = body ?? {};
    const article = {
      listIds: readListIds(listIds, sectionId),
      name: str(name, { min: 1, max: 60, field: 'name' }),
      price,
      activityId: activityId === null ? null : readArticleActivityId(activityId, sectionId),
      categoryId: readIncomeCategoryId(db, categoryId),
      onSale: readOnSale(onSale),
    };
    if (!isAmount(price)) throw new HttpError(400, 'invalid', { field: 'price' });
    const sameName = db.prepare(
      `SELECT 1 FROM articles a JOIN listed_articles l ON l.article_id = a.id
       WHERE a.name = ? AND a.id <> ? AND l.list_id IN (SELECT value FROM json_each(?))`,
    );
    if (sameName.get(article.name, id, JSON.stringify(article.listIds))) {
      throw new HttpError(409, 'article_name_taken');
    }
    return article;
  };
  // Without the key, an article keeps its image; null takes it away.
  const readImage = ({ image }) => {
    if (image === undefined || image === null) return image;
    const jpeg = fileBytes(image);
    if (jpeg.length > MAX_IMAGE) throw new HttpError(413, 'too_large');
    if (!startsWith(jpeg, JPEG_START)) throw new HttpError(400, 'invalid', { field: 'image' });
    return jpeg;
  };
  const fileName = (name) => `${inFileName(name)}.jpg`;
  // The image's id in the Drive; [jpeg] as readImage() gives it, none to put there passes through.
  const putImage = (sectionId, name, jpeg) =>
    jpeg ? drive.putArticleImage(db.prepare('SELECT id, name FROM sections WHERE id = ?').get(sectionId), { name: fileName(name), type: 'image/jpeg', bytes: jpeg }) : jpeg;
  const setImage = (articleId, fileId) => {
    if (fileId === undefined) return;
    db.prepare('DELETE FROM article_images WHERE article_id = ?').run(articleId);
    if (fileId !== null) db.prepare('INSERT INTO article_images (article_id, drive_file_id) VALUES (?, ?)').run(articleId, fileId);
  };
  const articleOf = (ctx) => {
    const article = db
      .prepare('SELECT a.id, a.section_id, a.name, i.drive_file_id FROM articles a LEFT JOIN article_images i ON i.article_id = a.id WHERE a.id = ?')
      .get(readId(ctx));
    if (!article) throw new HttpError(404, 'not_found');
    leader(ctx, article.section_id);
    return article;
  };
  r.add('POST', '/api/sales/sections/:id/articles', async (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { listIds, name, price, activityId, categoryId, onSale } = readArticle(ctx.body, sectionId);
    const fileId = await putImage(sectionId, name, readImage(ctx.body));
    const id = tx(db, () => {
      const { id } = db
        .prepare('INSERT INTO articles (section_id, name, price, activity_id, category_id, on_sale, created_at) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id')
        .get(sectionId, name, price, activityId, categoryId, onSale, Date.now());
      setLists(id, listIds);
      setImage(id, fileId);
      return id;
    });
    return { status: 201, body: articlesWhere('a.id = ?', id)[0] };
  });
  // The sales made keep the name, the price, the activity and the category the article had then.
  r.add('PATCH', '/api/sales/articles/:id', async (ctx) => {
    const article = articleOf(ctx);
    const { listIds, name, price, activityId, categoryId, onSale } = readArticle(ctx.body, article.section_id, article.id);
    const image = readImage(ctx.body);
    const fileId = await putImage(article.section_id, name, image);
    if (article.drive_file_id !== null) {
      if (image !== undefined) await drive.trash(article.drive_file_id);
      else if (name !== article.name) await drive.rename(article.drive_file_id, fileName(name));
    }
    tx(db, () => {
      db.prepare('UPDATE articles SET name = ?, price = ?, activity_id = ?, category_id = ?, on_sale = ? WHERE id = ?').run(name, price, activityId, categoryId, onSale, article.id);
      setLists(article.id, listIds);
      setImage(article.id, fileId);
    });
    return articlesWhere('a.id = ?', article.id)[0];
  });
  // Alone: a whole change is refused to an article to edit until its activity is chosen again.
  r.add('POST', '/api/sales/articles/:id/on-sale', (ctx) => {
    const article = articleOf(ctx);
    db.prepare('UPDATE articles SET on_sale = ? WHERE id = ?').run(readOnSale(ctx.body?.onSale), article.id);
    return articlesWhere('a.id = ?', article.id)[0];
  });
  r.add('GET', '/api/sales/images/:id', async (ctx) => {
    const image = db.prepare('SELECT a.section_id, i.drive_file_id FROM article_images i JOIN articles a ON a.id = i.article_id WHERE i.id = ?').get(readId(ctx));
    if (!image) throw new HttpError(404, 'not_found');
    if (!comptaRights(db, ctx.user.id).reads(image.section_id)) throw new HttpError(403, 'forbidden');
    const bytes = await drive.read(image.drive_file_id);
    if (!bytes) throw new HttpError(404, 'not_found');
    return { bytes, type: 'image/jpeg' };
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
  r.add('DELETE', '/api/sales/articles/:id', async (ctx) => {
    const article = articleOf(ctx);
    if (article.drive_file_id !== null) await drive.trash(article.drive_file_id);
    db.prepare('DELETE FROM articles WHERE id = ?').run(article.id);
    return { ok: true };
  });

  const waitsForPayment = (sale) => {
    if (sale.paid) throw new HttpError(409, 'sale_paid');
    if (sale.debtorId !== null) throw new HttpError(409, 'sale_on_credit');
  };
  const pay = (sale, cash) => {
    waitsForPayment(sale);
    if (typeof cash !== 'boolean' || (!cash && sale.qr === null)) throw new HttpError(400, 'invalid', { field: 'cash' });
    db.prepare('UPDATE sales SET paid = 1, bank_account_id = CASE WHEN ? THEN NULL ELSE bank_account_id END WHERE id = ?').run(cash ? 1 : 0, sale.id);
  };
  const sellOnCredit = (sale, personId) => {
    waitsForPayment(sale);
    const member =
      Number.isInteger(personId) && db.prepare('SELECT 1 FROM registrations WHERE person_id = ? AND scout_year_id = ?').get(personId, currentYearId(db));
    if (!member) throw new HttpError(400, 'invalid', { field: 'personId' });
    db.prepare('UPDATE sales SET counterparty_id = ? WHERE id = ?').run(debtorOf(db, personId), sale.id);
  };
  r.add('POST', '/api/sales/sections/:id/sales', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    leader(ctx, sectionId);
    const { date, lines, reference, paid, credit } = ctx.body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (reference !== undefined && !(typeof reference === 'string' && REFERENCE.test(reference))) throw new HttpError(400, 'invalid', { field: 'reference' });
    if (reference !== undefined && db.prepare('SELECT 1 FROM sales WHERE reference = ?').get(reference)) throw new HttpError(409, 'sale_reference_taken');
    const article = db.prepare(
      `SELECT a.id, a.name, a.price, a.activity_id, a.category_id,
              a.on_sale AND EXISTS (SELECT 1 FROM listed_articles x JOIN article_lists l ON l.id = x.list_id WHERE x.article_id = a.id AND l.on_sale) AS on_sale
       FROM articles a WHERE a.id = ? AND a.section_id = ?`,
    );
    const sold =
      Array.isArray(lines) &&
      lines.length > 0 &&
      lines.length <= MAX_LINES &&
      new Set(lines.map((l) => l?.articleId)).size === lines.length &&
      lines.every((l) => Number.isInteger(l?.articleId) && article.get(l.articleId, sectionId) && Number.isInteger(l.quantity) && l.quantity >= 1 && l.quantity <= MAX_QUANTITY);
    if (!sold) throw new HttpError(400, 'invalid', { field: 'lines' });
    const priced = lines.map((l) => ({ ...article.get(l.articleId, sectionId), quantity: l.quantity }));
    if (!isAmount(total(priced))) throw new HttpError(400, 'invalid', { field: 'lines' });
    // Made without a connection, the sale is over: its buyer has left with the article.
    if (reference === undefined && priced.some((l) => !l.on_sale)) throw new HttpError(409, 'article_off_sale');
    const id = tx(db, () => {
      const { id } = db
        .prepare(
          `INSERT INTO sales (section_id, date, reference, bank_account_id, sold_by, created_at)
           VALUES (?, ?, ?, (SELECT id FROM bank_accounts WHERE section_id = ? AND is_default), ?, ?) RETURNING id`,
        )
        .get(sectionId, date, reference ?? null, sectionId, ctx.user.id, Date.now());
      const line = db.prepare('INSERT INTO sale_lines (sale_id, article_id, name, price, quantity, activity_id, category_id) VALUES (?, ?, ?, ?, ?, ?, ?)');
      for (const l of priced) {
        const activityId = l.activity_id !== null && activityIssue(l.activity_id, sectionId) === null ? l.activity_id : null;
        line.run(id, l.id, l.name, l.price, l.quantity, activityId, l.category_id);
      }
      // Made and paid without a connection, it arrives with how it was paid, or on whose credit.
      if (paid !== undefined) pay(sales('s.id = ?', id)[0], paid?.cash);
      if (credit !== undefined) sellOnCredit(sales('s.id = ?', id)[0], credit?.personId);
      return id;
    });
    return { status: 201, body: sales('s.id = ?', id)[0] };
  });
  r.add('POST', '/api/sales/:id/paid', (ctx) => {
    const sale = saleOf(ctx);
    pay(sale, ctx.body?.cash);
    return sales('s.id = ?', sale.id)[0];
  });
  r.add('POST', '/api/sales/:id/credit', (ctx) => {
    const sale = saleOf(ctx);
    tx(db, () => sellOnCredit(sale, ctx.body?.personId));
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
  // article's: a sale becomes one income per activity, split among its lines' categories, due by its
  // debtor when it was made on credit.
  r.add('POST', '/api/sales/sections/:id/validate', (ctx) => {
    const { id: sectionId } = sectionOf(ctx);
    if (!comptaRights(db, ctx.user.id).writes(sectionId)) throw new HttpError(403, 'forbidden');
    const { lines } = ctx.body ?? {};
    // A sale whose income was deleted from the books has its lines to validate again.
    const waiting = new Map();
    for (const sale of sales(`s.section_id = ? AND ${OVER}`, sectionId)) {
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
      readIncomeCategoryId(db, categoryId);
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
            description: cut(describe(sale, group), DESCRIPTION),
            counterpartyId: sale.debtorId,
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
