import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';
import { startUnit } from './unit.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

// The meute sells calendars and waffles: Raksha and Baloo lead it, Baloo keeps its books; its
// account is the unit's.
async function withShop() {
  const s = await startUnit(servers);
  const { call, sections, tokens, designate } = s;
  await designate('louveteaux', 'Baloo');
  await designate('staff', 'Hathi');
  const account = (await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
    method: 'POST',
    token: tokens.Hathi,
    body: { name: 'Compte de la meute', holder: 'Unité scoute 99e', iban: 'BE68 5390 0754 7034', openingBalance: 0 },
  })).data;
  const article = async (body, who = 'Raksha', branch = 'louveteaux') =>
    call(`/api/sales/sections/${sections[branch]}/articles`, { method: 'POST', token: tokens[who], body });
  const calendar = (await article({ name: 'Calendrier', price: 1000 })).data;
  const waffles = (await article({ name: 'Gaufres', price: 350 })).data;
  const shop = async (who, branch = 'louveteaux') => call(`/api/sales/sections/${sections[branch]}`, { token: tokens[who] });
  // As the app sends it.
  const sell = (lines, who = 'Raksha', date = '2026-12-12') =>
    call(`/api/sales/sections/${sections.louveteaux}/sales`, { method: 'POST', token: tokens[who], body: { date, lines } });
  const paid = (sale, cash, who = 'Raksha') => call(`/api/sales/${sale.id}/paid`, { method: 'POST', token: tokens[who], body: { cash } });
  return { ...s, account, article, calendar, waffles, shop, sell, paid };
}

/** The year, an activity of the meute in it and an income category, for Baloo to put the sales in. */
async function withBooks(s) {
  const year = (await s.call('/api/admin/years', { method: 'POST', token: s.admin, body: { startYear: 2026 } })).data;
  const activity = (await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities`, {
    method: 'POST',
    token: s.tokens.Baloo,
    body: { yearId: year.id, name: 'Vente de calendriers' },
  })).data;
  const category = (await s.call('/api/compta/categories', { method: 'POST', token: s.tokens.Hathi, body: { kind: 'income', name: 'Ventes' } })).data;
  const validate = (body, who = 'Baloo') =>
    s.call(`/api/sales/sections/${s.sections.louveteaux}/validate`, { method: 'POST', token: s.tokens[who], body });
  const books = async () =>
    (await s.call(`/api/compta/sections/${s.sections.louveteaux}/years/${year.id}/entries`, { token: s.tokens.Baloo })).data;
  return { year, activity, category, validate, books };
}

describe('Ventes: articles', () => {
  test('a section’s animateurs list the articles it sells, by name; the unit staff reads them, and cannot change them', async () => {
    const { call, article, shop, calendar, waffles, tokens } = await withShop();
    assert.deepEqual(calendar, { id: calendar.id, name: 'Calendrier', price: 1000 });
    for (const who of ['Raksha', 'Baloo', 'Bagheera']) {
      const { status, data } = await shop(who);
      assert.equal(status, 200, who);
      assert.deepEqual(data.articles, [calendar, waffles], who);
      assert.equal(data.canSell, who !== 'Bagheera', who);
    }
    for (const who of ['Kaa', 'Mowgli']) assert.equal((await shop(who)).status, 403, who);

    for (const who of ['Bagheera', 'Kaa', 'Mowgli']) {
      assert.equal((await article({ name: 'Bougies', price: 500 }, who)).status, 403, who);
      assert.equal((await call(`/api/sales/articles/${calendar.id}`, { method: 'PATCH', token: tokens[who], body: { name: 'Calendrier', price: 1 } })).status, 403, who);
      assert.equal((await call(`/api/sales/articles/${calendar.id}`, { method: 'DELETE', token: tokens[who] })).status, 403, who);
    }

    const edited = await call(`/api/sales/articles/${calendar.id}`, { method: 'PATCH', token: tokens.Baloo, body: { name: 'Calendrier 2027', price: 1200 } });
    assert.deepEqual(edited.data, { id: calendar.id, name: 'Calendrier 2027', price: 1200 });
    assert.equal((await call(`/api/sales/articles/${waffles.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    assert.deepEqual((await shop('Raksha')).data.articles, [edited.data]);
  });

  test('an article has a name of its own in the section and a price', async () => {
    const { article } = await withShop();
    const taken = await article({ name: ' gaufres ', price: 400 });
    assert.deepEqual([taken.status, taken.data.error], [409, 'article_name_taken']);
    assert.equal((await article({ name: 'Gaufres', price: 400 }, 'Kaa', 'eclaireurs')).status, 201);
    for (const [field, body] of [['name', { name: ' ', price: 100 }], ['price', { name: 'Bougies', price: 0 }], ['price', { name: 'Bougies', price: 2.5 }]]) {
      const tried = await article(body);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], JSON.stringify(body));
    }
  });
});

describe('Ventes: selling', () => {
  test('a sale waits for its payment with a QR code for the section’s default account, its holder, its total and what was sold', async () => {
    const { sell, calendar, waffles, account, shop } = await withShop();
    const made = await sell([{ articleId: calendar.id, quantity: 3 }, { articleId: waffles.id, quantity: 2 }]);
    assert.equal(made.status, 201);
    const { id } = made.data;
    assert.deepEqual(made.data, {
      id,
      sectionId: made.data.sectionId,
      date: '2026-12-12',
      amount: 3700,
      lines: [
        { id: made.data.lines[0].id, articleId: calendar.id, name: 'Calendrier', price: 1000, quantity: 3, entryId: null },
        { id: made.data.lines[1].id, articleId: waffles.id, name: 'Gaufres', price: 350, quantity: 2, entryId: null },
      ],
      description: `Vente ${id} : 3 × Calendrier, 2 × Gaufres`,
      bankAccountId: account.id,
      paid: false,
      seller: 'Raksha',
      qr: ['BCD', '002', '1', 'SCT', '', 'Unité scoute 99e', 'BE68539007547034', 'EUR37.00', '', '', `Vente ${id} : 3 x Calendrier, 2 x Gaufres`].join('\n'),
    });
    const { data } = await shop('Baloo');
    assert.deepEqual(data.sales, [made.data]);
    assert.deepEqual(data.account, { id: account.id, name: 'Compte de la meute', holder: 'Unité scoute 99e', iban: 'BE68539007547034' });
  });

  test('the QR code’s communication keeps to the letters every bank takes, 140 of them at most', async () => {
    const { article, sell } = await withShop();
    const pâté = (await article({ name: 'Pâté de campagne & œufs', price: 1 })).data;
    const long = (await article({ name: 'x'.repeat(60), price: 1 })).data;
    const sale = (await sell([{ articleId: pâté.id, quantity: 1 }, { articleId: long.id, quantity: 1 }])).data;
    const communication = sale.qr.split('\n').at(-1);
    assert.equal(communication, `Vente ${sale.id} : 1 x Pate de campagne oeufs, 1 x ${'x'.repeat(60)}`.slice(0, 140));
    assert.equal(sale.qr.split('\n')[7], 'EUR0.02');

    const many = [];
    for (let i = 0; i < 5; i++) many.push({ articleId: (await article({ name: `${'y'.repeat(55)} ${i}`, price: 100 })).data.id, quantity: 1 });
    const big = (await sell(many)).data;
    const words = many.map((_, i) => `1 x ${'y'.repeat(55)} ${i}`).join(', ');
    assert.equal(big.qr.split('\n').at(-1), `Vente ${big.id} : ${words}`.slice(0, 140));
    assert.equal(big.description.length, 200);
    assert.ok(big.description.endsWith('…'));
  });

  test('paid by a transfer, a sale keeps its account; paid in cash, it has none', async () => {
    const { sell, paid, calendar, account } = await withShop();
    const lines = [{ articleId: calendar.id, quantity: 1 }];
    const byTransfer = await paid((await sell(lines)).data, false, 'Baloo');
    assert.deepEqual([byTransfer.status, byTransfer.data.paid, byTransfer.data.bankAccountId, byTransfer.data.qr], [200, true, account.id, null]);
    const inCash = await paid((await sell(lines)).data, true);
    assert.deepEqual([inCash.data.paid, inCash.data.bankAccountId], [true, null]);
    const again = await paid(inCash.data, true);
    assert.deepEqual([again.status, again.data.error], [409, 'sale_paid']);
  });

  test('without a holder for its account, or without an account, a sale has no QR code and is paid in cash only', async () => {
    const { db, call, sections, tokens, sell, paid, calendar, article, account } = await withShop();
    // Recorded before its holder was asked.
    db.prepare('UPDATE bank_accounts SET holder = NULL WHERE id = ?').run(account.id);
    const noHolder = (await sell([{ articleId: calendar.id, quantity: 1 }])).data;
    assert.deepEqual([noHolder.bankAccountId, noHolder.qr], [account.id, null]);
    const candles = (await article({ name: 'Bougies', price: 500 }, 'Kaa', 'eclaireurs')).data;
    const noAccount = (await call(`/api/sales/sections/${sections.eclaireurs}/sales`, {
      method: 'POST',
      token: tokens.Kaa,
      body: { date: '2026-12-12', lines: [{ articleId: candles.id, quantity: 1 }] },
    })).data;
    assert.deepEqual([noAccount.bankAccountId, noAccount.qr], [null, null]);
    for (const [sale, who] of [[noHolder, 'Raksha'], [noAccount, 'Kaa']]) {
      const tried = await paid(sale, false, who);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field: 'cash' }], who);
      assert.equal((await paid(sale, true, who)).data.bankAccountId, null, who);
    }
  });

  test('only a section’s animateurs sell, its own articles, each once in a sale, a whole number of them', async () => {
    const { sell, paid, calendar, waffles, article } = await withShop();
    const kaas = (await article({ name: 'Bougies', price: 500 }, 'Kaa', 'eclaireurs')).data;
    for (const who of ['Kaa', 'Bagheera', 'Mowgli']) assert.equal((await sell([{ articleId: calendar.id, quantity: 1 }], who)).status, 403, who);
    for (const lines of [
      [],
      [{ articleId: kaas.id, quantity: 1 }],
      [{ articleId: calendar.id, quantity: 0 }],
      [{ articleId: calendar.id, quantity: 1.5 }],
      [{ articleId: calendar.id, quantity: 1001 }],
      [{ articleId: calendar.id, quantity: 1 }, { articleId: calendar.id, quantity: 2 }],
      'calendrier',
    ]) {
      const tried = await sell(lines);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field: 'lines' }], JSON.stringify(lines));
    }
    assert.deepEqual((await sell([{ articleId: waffles.id, quantity: 1 }], 'Raksha', '2026-13-01')).data, { error: 'invalid', field: 'date' });
    const sale = (await sell([{ articleId: waffles.id, quantity: 1 }])).data;
    assert.equal((await paid(sale, true, 'Kaa')).status, 403);
  });

  test('a sale keeps the name and the price its articles had, changed or deleted since', async () => {
    const { call, tokens, sell, shop, calendar, waffles } = await withShop();
    const sale = (await sell([{ articleId: calendar.id, quantity: 2 }, { articleId: waffles.id, quantity: 1 }])).data;
    await call(`/api/sales/articles/${calendar.id}`, { method: 'PATCH', token: tokens.Raksha, body: { name: 'Calendrier 2027', price: 1500 } });
    await call(`/api/sales/articles/${waffles.id}`, { method: 'DELETE', token: tokens.Raksha });
    const [kept] = (await shop('Raksha')).data.sales;
    assert.deepEqual(kept.lines, [
      { id: sale.lines[0].id, articleId: calendar.id, name: 'Calendrier', price: 1000, quantity: 2, entryId: null },
      { id: sale.lines[1].id, articleId: null, name: 'Gaufres', price: 350, quantity: 1, entryId: null },
    ]);
    assert.deepEqual([kept.amount, kept.description], [2350, sale.description]);
  });

  test('an animateur cancels a sale until it is in the books', async () => {
    const s = await withShop();
    const { call, tokens, sell, paid, calendar, shop } = s;
    const { activity, validate } = await withBooks(s);
    const lines = [{ articleId: calendar.id, quantity: 1 }];
    const unpaid = (await sell(lines)).data;
    const done = (await paid((await sell(lines)).data, true)).data;
    const validated = (await paid((await sell(lines)).data, true)).data;
    await validate({ saleIds: [validated.id], activityId: activity.id, categoryId: null });

    assert.equal((await call(`/api/sales/${unpaid.id}`, { method: 'DELETE', token: tokens.Kaa })).status, 403);
    assert.equal((await call(`/api/sales/${unpaid.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.equal((await call(`/api/sales/${done.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    const refused = await call(`/api/sales/${validated.id}`, { method: 'DELETE', token: tokens.Raksha });
    assert.deepEqual([refused.status, refused.data.error], [409, 'sale_validated']);
    assert.deepEqual((await shop('Raksha')).data.sales.map((x) => x.id), [validated.id]);
  });
});

describe('Ventes: into the books', () => {
  test('a treasurer makes the paid sales incomes of an activity, each on its day and received where it was paid', async () => {
    const s = await withShop();
    const { sell, paid, shop, calendar, waffles, account } = s;
    const { activity, category, validate, books, year } = await withBooks(s);
    const byTransfer = (await paid((await sell([{ articleId: calendar.id, quantity: 3 }], 'Raksha', '2026-12-12')).data, false)).data;
    const inCash = (await paid((await sell([{ articleId: waffles.id, quantity: 2 }], 'Raksha', '2026-12-13')).data, true)).data;
    const unpaid = (await sell([{ articleId: waffles.id, quantity: 1 }])).data;

    const shown = (await shop('Baloo')).data;
    assert.equal(shown.canValidate, true);
    assert.deepEqual(shown.activities, [{ id: activity.id, yearId: year.id, name: 'Vente de calendriers' }]);
    assert.deepEqual(shown.categories, [{ id: category.id, kind: 'income', name: 'Ventes' }]);
    assert.deepEqual((await shop('Raksha')).data.activities, []);

    const done = await validate({ saleIds: [byTransfer.id, inCash.id], activityId: activity.id, categoryId: category.id });
    assert.equal(done.status, 200);
    const { entries } = await books();
    assert.deepEqual(
      entries.map((e) => [e.date, e.amount, e.activityId, e.categories, e.description, e.bankAccountId, e.counterpartyId]),
      [
        ['2026-12-13', 700, activity.id, [{ categoryId: category.id, amount: 700 }], inCash.description, null, null],
        ['2026-12-12', 3000, activity.id, [{ categoryId: category.id, amount: 3000 }], byTransfer.description, account.id, null],
      ],
    );
    assert.deepEqual(
      done.data.sales.map((x) => [x.id, x.lines[0].entryId]).sort(),
      [[byTransfer.id, entries[1].id], [inCash.id, entries[0].id]].sort(),
    );

    for (const saleIds of [[byTransfer.id], [unpaid.id], [], [byTransfer.id, byTransfer.id]]) {
      const again = await validate({ saleIds, activityId: activity.id, categoryId: null });
      assert.deepEqual([again.status, again.data], [400, { error: 'invalid', field: 'saleIds' }], JSON.stringify(saleIds));
    }
  });

  test('only the section’s treasurers make its sales incomes, in an activity of the section and an income category', async () => {
    const s = await withShop();
    const { call, sell, paid, calendar, sections, tokens } = s;
    const { activity, validate, year } = await withBooks(s);
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }])).data, true)).data;
    const body = { saleIds: [sale.id], activityId: activity.id, categoryId: null };
    for (const who of ['Raksha', 'Hathi', 'Kaa']) assert.equal((await validate(body, who)).status, 403, who);

    await s.designate('eclaireurs', 'Kaa');
    const troupe = (await call(`/api/compta/sections/${sections.eclaireurs}/activities`, { method: 'POST', token: tokens.Kaa, body: { yearId: year.id, name: 'Hike' } })).data;
    const dues = (await call('/api/compta/categories', { method: 'POST', token: tokens.Hathi, body: { kind: 'expense', name: 'Nourriture' } })).data;
    for (const [field, change] of [['activityId', { activityId: troupe.id }], ['categoryId', { categoryId: dues.id }]]) {
      const tried = await validate({ ...body, ...change });
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], field);
    }
  });

  test('a closed activity is not offered for the sales, nor takes them', async () => {
    const s = await withShop();
    const { call, tokens, sections, sell, paid, shop, calendar } = s;
    const { activity, validate } = await withBooks(s);
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }])).data, true)).data;
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    assert.deepEqual((await shop('Baloo')).data.activities, []);
    const refused = await validate({ saleIds: [sale.id], activityId: activity.id, categoryId: null });
    assert.deepEqual([refused.status, refused.data.error], [409, 'activity_closed']);
  });

  test('an income deleted from the books puts its sale back among those to validate', async () => {
    const s = await withShop();
    const { call, tokens, sell, paid, shop, calendar } = s;
    const { activity, validate, books } = await withBooks(s);
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }])).data, true)).data;
    await validate({ saleIds: [sale.id], activityId: activity.id, categoryId: null });
    const [entry] = (await books()).entries;
    assert.equal((await call(`/api/compta/entries/${entry.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.equal((await shop('Baloo')).data.sales[0].lines[0].entryId, null);
    assert.equal((await validate({ saleIds: [sale.id], activityId: activity.id, categoryId: null })).status, 200);
  });

  test('a section with sales, or a bank account a sale went to, is not deleted', async () => {
    const { call, admin, tokens, sections, sell, calendar, account } = await withShop();
    await sell([{ articleId: calendar.id, quantity: 1 }]);
    const section = await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.deepEqual([section.status, section.data.error], [409, 'section_has_sales']);
    const removed = await call(`/api/compta/bank-accounts/${account.id}`, { method: 'DELETE', token: tokens.Hathi });
    assert.deepEqual([removed.status, removed.data.error], [409, 'bank_account_in_use']);
  });
});

describe('Ventes: the module', () => {
  test('lists the sections a member reads, those they lead first, with the sales waiting to be paid and to be validated', async () => {
    const { call, tokens, sell, paid, calendar } = await withShop();
    const lines = [{ articleId: calendar.id, quantity: 1 }];
    await sell(lines);
    await paid((await sell(lines)).data, true);
    await paid((await sell(lines)).data, true);
    const listed = async (who) => (await call('/api/sales', { token: tokens[who] })).data;

    const baloo = await listed('Baloo');
    assert.deepEqual(
      baloo.sections.map((x) => [x.branch, x.canSell, x.canValidate, x.unpaid, x.toValidate]),
      [['louveteaux', true, true, 1, 2]],
    );
    assert.equal(baloo.linked, true);
    assert.deepEqual((await listed('Hathi')).sections.map((x) => [x.branch, x.canSell, x.canValidate]), [
      ['staff', true, true],
      ['louveteaux', false, false],
      ['eclaireurs', false, false],
    ]);
    assert.deepEqual((await listed('Mowgli')).sections, []);
    const akela = (await call('/api/sales', { token: (await call('/api/auth/login', { method: 'POST', body: { email: 'akela@example.be', password: 'correct horse' } })).data.token })).data;
    assert.deepEqual([akela.sections, akela.linked], [[], false]);
  });
});

test('the income a sale became before is that of each of its lines', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 31);
  db.exec(`
    INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 1);
    INSERT INTO scout_years (id, start_year, created_at) VALUES (1, 2026, 1);
    INSERT INTO activities (id, scout_year_id, name, common, created_at) VALUES (1, 1, 'Calendriers', 0, 1);
    INSERT INTO entries (id, section_id, activity_id, kind, date, amount, description, created_at) VALUES (1, 1, 1, 'income', '2026-12-12', 1350, 'Vente 1', 1);
    INSERT INTO sales (id, section_id, date, paid, entry_id, created_at) VALUES (1, 1, '2026-12-12', 1, 1, 1), (2, 1, '2026-12-13', 1, NULL, 1);
    INSERT INTO sale_lines (sale_id, name, price, quantity) VALUES (1, 'Calendrier', 1000, 1), (1, 'Gaufres', 350, 1), (2, 'Gaufres', 350, 2);
  `);
  migrate(db);
  assert.deepEqual(
    db.prepare('SELECT id, sale_id, name, entry_id FROM sale_lines ORDER BY id').all().map((l) => Object.values(l)),
    [[1, 1, 'Calendrier', 1], [2, 1, 'Gaufres', 1], [3, 2, 'Gaufres', null]],
  );
  db.exec('DELETE FROM entries WHERE id = 1');
  assert.deepEqual(db.prepare('SELECT entry_id FROM sale_lines WHERE sale_id = 1').all().map((l) => l.entry_id), [null, null]);
  db.exec('DELETE FROM sales WHERE id = 2');
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM sale_lines').get().n, 2);
});
