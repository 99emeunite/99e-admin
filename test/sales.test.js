import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { migrate } from '../server/db.js';
import { startUnit, UNIT } from './unit.js';
import { csv } from './desk-file.js';
import { fakeGoogle, googleConfig } from './fake-google.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

// The meute sells calendars and waffles: Raksha and Baloo lead it, Baloo keeps its books; its
// account is the unit's.
async function withShop(config) {
  const s = await startUnit(servers, config);
  const { call, sections, tokens, designate } = s;
  await designate('louveteaux', 'Baloo');
  await designate('staff', 'Hathi');
  const account = (await call(`/api/compta/sections/${sections.louveteaux}/bank-accounts`, {
    method: 'POST',
    token: tokens.Hathi,
    body: { name: 'Compte de la meute', holder: 'Unité scoute 99e', iban: 'BE68 5390 0754 7034', openingBalance: 0 },
  })).data;
  const addList = (body, who = 'Raksha', branch = 'louveteaux') =>
    call(`/api/sales/sections/${sections[branch]}/lists`, { method: 'POST', token: tokens[who], body: { onSale: true, ...body } });
  const list = (await addList({ name: 'Fête d’unité' })).data;
  // As the app sends it: an article of the list, without an activity, in « Autre ».
  const article = async (body, who = 'Raksha', branch = 'louveteaux') =>
    call(`/api/sales/sections/${sections[branch]}/articles`, { method: 'POST', token: tokens[who], body: { listIds: [list.id], activityId: null, categoryId: null, onSale: true, ...body } });
  const editArticle = async (id, body, who = 'Raksha') =>
    call(`/api/sales/articles/${id}`, { method: 'PATCH', token: tokens[who], body: { listIds: [list.id], activityId: null, categoryId: null, onSale: true, ...body } });
  const calendar = (await article({ name: 'Calendrier', price: 1000 })).data;
  const waffles = (await article({ name: 'Gaufres', price: 350 })).data;
  const shop = async (who, branch = 'louveteaux') => call(`/api/sales/sections/${sections[branch]}`, { token: tokens[who] });
  // As the app sends it.
  const sell = (lines, who = 'Raksha', date = '2026-12-12', key) =>
    call(`/api/sales/sections/${sections.louveteaux}/sales`, { method: 'POST', token: tokens[who], key, body: { date, lines } });
  const paid = (sale, cash, who = 'Raksha') => call(`/api/sales/${sale.id}/paid`, { method: 'POST', token: tokens[who], body: { cash } });
  return { ...s, account, addList, list, article, editArticle, calendar, waffles, shop, sell, paid };
}

/** The year, an activity of the meute in it and an income category, for Baloo to put the sales in. */
async function withBooks(s) {
  const { year } = s;
  const activity = (await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities`, {
    method: 'POST',
    token: s.tokens.Baloo,
    body: { yearId: year.id, name: 'Vente de calendriers' },
  })).data;
  const category = (await s.call('/api/compta/categories', { method: 'POST', token: s.tokens.Hathi, body: { kind: 'income', name: 'Ventes' } })).data;
  const validate = (body, who = 'Baloo') =>
    s.call(`/api/sales/sections/${s.sections.louveteaux}/validate`, { method: 'POST', token: s.tokens[who], body });
  /** Every line of [sales] into [activityId] and [categoryId], as the app sends them. */
  const into = (sales, activityId, categoryId = null) => ({
    lines: sales.flatMap((sale) => sale.lines.map((l) => ({ id: l.id, activityId, categoryId }))),
  });
  const books = async () =>
    (await s.call(`/api/compta/sections/${s.sections.louveteaux}/years/${year.id}/entries`, { token: s.tokens.Baloo })).data;
  return { year, activity, category, validate, into, books };
}

describe('Ventes: articles', () => {
  test('a section’s animateurs list the articles it sells, by name; the unit staff reads them, and cannot change them', async () => {
    const { call, list, article, editArticle, shop, calendar, waffles, tokens } = await withShop();
    assert.deepEqual(calendar, { id: calendar.id, listIds: [list.id], name: 'Calendrier', price: 1000, activityId: null, categoryId: null, onSale: true, imageId: null, activityIssue: null });
    for (const who of ['Raksha', 'Baloo', 'Bagheera']) {
      const { status, data } = await shop(who);
      assert.equal(status, 200, who);
      assert.deepEqual(data.articles, [calendar, waffles], who);
      assert.equal(data.canSell, who !== 'Bagheera', who);
    }
    for (const who of ['Kaa', 'Mowgli']) assert.equal((await shop(who)).status, 403, who);

    for (const who of ['Bagheera', 'Kaa', 'Mowgli']) {
      assert.equal((await article({ name: 'Bougies', price: 500 }, who)).status, 403, who);
      assert.equal((await editArticle(calendar.id, { name: 'Calendrier', price: 1 }, who)).status, 403, who);
      assert.equal((await call(`/api/sales/articles/${calendar.id}`, { method: 'DELETE', token: tokens[who] })).status, 403, who);
    }

    const edited = await editArticle(calendar.id, { name: 'Calendrier 2027', price: 1200 }, 'Baloo');
    assert.deepEqual(edited.data, { ...calendar, name: 'Calendrier 2027', price: 1200 });
    assert.equal((await call(`/api/sales/articles/${waffles.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    assert.deepEqual((await shop('Raksha')).data.articles, [edited.data]);
  });

  test('an article has a name of its own in each of its lists, and a price', async () => {
    const { addList, article } = await withShop();
    const taken = await article({ name: ' gaufres ', price: 400 });
    assert.deepEqual([taken.status, taken.data.error], [409, 'article_name_taken']);
    const ofTroupe = (await addList({ name: 'Souper' }, 'Kaa', 'eclaireurs')).data;
    assert.equal((await article({ listIds: [ofTroupe.id], name: 'Gaufres', price: 400 }, 'Kaa', 'eclaireurs')).status, 201);
    for (const [field, body] of [['name', { name: ' ', price: 100 }], ['price', { name: 'Bougies', price: 0 }], ['price', { name: 'Bougies', price: 2.5 }]]) {
      const tried = await article(body);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], JSON.stringify(body));
    }
  });

  test('an article is prepared without being on sale, put on sale, then withdrawn without being deleted: it cannot be sold meanwhile, and its sales stay', async () => {
    const { call, sections, tokens, article, editArticle, sell, shop, calendar } = await withShop();
    const candles = (await article({ name: 'Bougies', price: 500, onSale: false })).data;
    assert.equal(candles.onSale, false);
    const lines = [{ articleId: calendar.id, quantity: 1 }, { articleId: candles.id, quantity: 2 }];
    const early = await sell(lines);
    assert.deepEqual([early.status, early.data.error], [409, 'article_off_sale']);
    assert.deepEqual((await shop('Raksha')).data.sales, []);

    assert.equal((await editArticle(candles.id, { name: 'Bougies', price: 500, onSale: true })).data.onSale, true);
    const sale = (await sell(lines)).data;
    await editArticle(candles.id, { name: 'Bougies', price: 500, onSale: false });
    assert.equal((await sell(lines)).status, 409);
    const { articles, sales } = (await shop('Raksha')).data;
    assert.deepEqual(articles[0], candles);
    assert.deepEqual(sales, [sale]);

    // As the app sends a sale made without a connection, before the article was withdrawn.
    const offline = await call(`/api/sales/sections/${sections.louveteaux}/sales`, {
      method: 'POST',
      token: tokens.Raksha,
      body: { date: '2026-12-12', lines, reference: 'K7Q2MX' },
    });
    assert.deepEqual([offline.status, offline.data.amount], [201, 2000]);

    const unsaid = await article({ name: 'Savons', price: 500, onSale: 'no' });
    assert.deepEqual([unsaid.status, unsaid.data], [400, { error: 'invalid', field: 'onSale' }]);
  });

  test('an animateur withdraws an article from sale and puts it back on its own, one to edit too, whose activity a whole change refuses', async () => {
    const s = await withShop();
    const { activity } = await withBooks(s);
    const fields = { name: 'Calendrier', price: 1000, activityId: activity.id };
    await s.editArticle(s.calendar.id, fields);
    await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities/${activity.id}/closed`, { method: 'PATCH', token: s.tokens.Baloo, body: { closed: true } });
    assert.equal((await s.editArticle(s.calendar.id, { ...fields, onSale: false })).status, 400);

    // As the app sends it.
    const put = (onSale, who = 'Raksha') => s.call(`/api/sales/articles/${s.calendar.id}/on-sale`, { method: 'POST', token: s.tokens[who], body: { onSale } });
    const withdrawn = await put(false);
    assert.deepEqual([withdrawn.status, withdrawn.data], [200, { ...s.calendar, activityId: activity.id, activityIssue: 'closed', onSale: false }]);
    assert.equal((await s.sell([{ articleId: s.calendar.id, quantity: 1 }])).status, 409);
    assert.equal((await put(true, 'Baloo')).data.onSale, true);
    assert.equal((await s.sell([{ articleId: s.calendar.id, quantity: 1 }])).status, 201);

    for (const who of ['Bagheera', 'Kaa', 'Mowgli']) assert.equal((await put(false, who)).status, 403, who);
    const unsaid = await put('no');
    assert.deepEqual([unsaid.status, unsaid.data], [400, { error: 'invalid', field: 'onSale' }]);
  });

  describe('with an image', () => {
    const jpeg = (text) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.from(text)]);
    const sent = (text) => jpeg(text).toString('base64');
    const SECTION = 'MEUTE FLEUR ROUGE';

    async function withDrive() {
      const google = fakeGoogle({
        'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
        'code-2': { email: 'tresorier@gmail.com', refreshToken: 'lasting-2' },
      });
      const s = await withShop(googleConfig(google));
      const link = (code) => s.call('/api/admin/drive', { method: 'POST', token: s.admin, body: { code } });
      const root = (await link('code-1')).data.drive.folderId;
      // What the account's Drive shows in the folder at the end of [path], from the app's.
      const drive = (...path) => google.listed('unite@gmail.com', google.folderAt('unite@gmail.com', root, ...path)).sort();
      const image = async (id, who = 'Raksha') => {
        const res = await fetch(`${s.base}/api/sales/images/${id}`, { headers: { Authorization: `Bearer ${s.tokens[who]}` } });
        return { status: res.status, type: res.headers.get('content-type'), bytes: Buffer.from(await res.arrayBuffer()) };
      };
      return { ...s, google, link, drive, image };
    }

    test('it goes to « articles » in the linked Drive, in the folder of its section, under the article’s name, and whoever reads the section’s sales sees it', async () => {
      const { call, tokens, addList, article, editArticle, shop, drive, image } = await withDrive();
      const candles = (await article({ name: 'Bougies 1/2', price: 500, image: sent('candles') })).data;
      assert.deepEqual(drive(), ['articles/']);
      assert.deepEqual(drive('articles'), [`${SECTION}/`]);
      assert.deepEqual(drive('articles', SECTION), ['Bougies 1 2.jpg']);
      assert.equal((await shop('Raksha')).data.driveLinked, true);
      for (const who of ['Raksha', 'Baloo', 'Bagheera']) {
        assert.equal((await shop(who)).data.articles[0].imageId, candles.imageId, who);
        assert.deepEqual(await image(candles.imageId, who), { status: 200, type: 'image/jpeg', bytes: jpeg('candles') }, who);
      }
      for (const who of ['Kaa', 'Mowgli']) assert.equal((await image(candles.imageId, who)).status, 403, who);

      const edited = (await editArticle(candles.id, { name: 'Bougies', price: 600 })).data;
      assert.deepEqual(edited, { ...candles, name: 'Bougies', price: 600 });
      assert.deepEqual(drive('articles', SECTION), ['Bougies.jpg']);
      assert.deepEqual((await image(candles.imageId)).bytes, jpeg('candles'));

      const ofTroupe = (await addList({ name: 'Bar' }, 'Kaa', 'eclaireurs')).data;
      const kaas = (await article({ listIds: [ofTroupe.id], name: 'Savons', price: 300, image: sent('soap') }, 'Kaa', 'eclaireurs')).data;
      assert.equal((await image(kaas.imageId, 'Raksha')).status, 403);
      assert.equal(drive('articles').length, 2);
      assert.equal((await call(`/api/sales/articles/${candles.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
      assert.deepEqual(drive('articles', SECTION), []);
    });

    test('replaced or taken away, the file before goes to the Drive’s bin; the app, which keeps an image under its id for good, never sees an id twice', async () => {
      const { article, editArticle, drive, image, google } = await withDrive();
      const candles = (await article({ name: 'Bougies', price: 500, image: sent('candles') })).data;
      const replaced = (await editArticle(candles.id, { name: 'Bougies', price: 500, image: sent('new candles') })).data;
      assert.ok(replaced.imageId > candles.imageId);
      assert.deepEqual(drive('articles', SECTION), ['Bougies.jpg']);
      assert.equal((await image(candles.imageId)).status, 404);
      assert.deepEqual((await image(replaced.imageId)).bytes, jpeg('new candles'));

      assert.equal((await editArticle(candles.id, { name: 'Bougies', price: 500, image: null })).data.imageId, null);
      assert.deepEqual(drive('articles', SECTION), []);
      const again = (await editArticle(candles.id, { name: 'Bougies', price: 500, image: sent('candles') })).data;
      assert.ok(again.imageId > replaced.imageId);

      google.files.delete([...google.files.keys()].at(-1));
      assert.equal((await image(again.imageId)).status, 404);
    });

    test('while the Drive does not answer, an article is still withdrawn from sale, and one is not saved without the image it was given', async () => {
      const { article, editArticle, shop, google } = await withDrive();
      const candles = (await article({ name: 'Bougies', price: 500, image: sent('candles') })).data;
      google.down = true;
      assert.equal((await editArticle(candles.id, { name: 'Bougies', price: 500, onSale: false })).data.onSale, false);
      const refused = await article({ name: 'Savons', price: 300, image: sent('soap') });
      assert.deepEqual([refused.status, refused.data.error], [503, 'drive_unavailable']);
      assert.deepEqual((await shop('Raksha')).data.articles.map((a) => a.name), ['Bougies', 'Calendrier', 'Gaufres']);
    });

    test('without a linked Drive, an article has no image to be given; with images in it, the Drive is not changed for another account’s', async () => {
      const unlinked = await withShop();
      assert.equal((await unlinked.shop('Raksha')).data.driveLinked, false);
      const refused = await unlinked.article({ name: 'Bougies', price: 500, image: sent('candles') });
      assert.deepEqual([refused.status, refused.data.error], [409, 'drive_not_linked']);

      const { article, link } = await withDrive();
      await article({ name: 'Bougies', price: 500, image: sent('candles') });
      const other = await link('code-2');
      assert.deepEqual([other.status, other.data.error], [409, 'drive_in_use']);
    });

    test('it is a JPEG of 512 kB at most', async () => {
      const { article, drive } = await withDrive();
      const text = await article({ name: 'Savons', price: 500, image: Buffer.from('GIF89a').toString('base64') });
      assert.deepEqual([text.status, text.data], [400, { error: 'invalid', field: 'image' }]);
      assert.equal((await article({ name: 'Savons', price: 500, image: sent('x'.repeat(512 * 1024)) })).status, 413);
      assert.deepEqual(drive(), []);
    });
  });
});

describe('Ventes: lists of articles', () => {
  const editList = (s, id, body, who = 'Raksha') => s.call(`/api/sales/lists/${id}`, { method: 'PATCH', token: s.tokens[who], body });
  const deleteList = (s, id, who = 'Raksha') => s.call(`/api/sales/lists/${id}`, { method: 'DELETE', token: s.tokens[who] });

  test('a section’s animateurs name its lists, put them on sale or withdraw them; the unit staff reads them, and cannot change them', async () => {
    const s = await withShop();
    const bar = await s.addList({ name: ' Bar ', onSale: false });
    assert.deepEqual([bar.status, bar.data], [201, { id: bar.data.id, name: 'Bar', onSale: false }]);
    for (const who of ['Raksha', 'Baloo', 'Bagheera']) assert.deepEqual((await s.shop(who)).data.lists, [bar.data, s.list], who);

    for (const who of ['Bagheera', 'Kaa', 'Mowgli']) {
      assert.equal((await s.addList({ name: 'Souper' }, who)).status, 403, who);
      assert.equal((await editList(s, bar.data.id, { name: 'Bar', onSale: true }, who)).status, 403, who);
      assert.equal((await deleteList(s, bar.data.id, who)).status, 403, who);
    }

    const edited = await editList(s, bar.data.id, { name: 'Bar du souper', onSale: true }, 'Baloo');
    assert.deepEqual(edited.data, { id: bar.data.id, name: 'Bar du souper', onSale: true });
    const taken = await editList(s, bar.data.id, { name: 'fête d’unité', onSale: true });
    assert.deepEqual([taken.status, taken.data.error], [409, 'list_name_taken']);
    assert.equal((await s.addList({ name: 'Bar du souper' }, 'Kaa', 'eclaireurs')).status, 201);
    for (const [field, body] of [['name', { name: ' ' }], ['onSale', { name: 'Souper', onSale: 'yes' }]]) {
      const tried = await s.addList(body);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }]);
    }
    assert.equal((await editList(s, 999, { name: 'Bar', onSale: true })).status, 404);
  });

  test('an article is in one or several lists of its section, and goes from one to another', async () => {
    const s = await withShop();
    const bar = (await s.addList({ name: 'Bar' })).data;
    const ofTroupe = (await s.addList({ name: 'Bar' }, 'Kaa', 'eclaireurs')).data;
    for (const listIds of [[s.list.id, ofTroupe.id], [bar.id, bar.id], [], undefined]) {
      const tried = await s.article({ listIds, name: 'Bougies', price: 500 });
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field: 'listIds' }], JSON.stringify(listIds));
    }
    assert.deepEqual((await s.editArticle(s.waffles.id, { listIds: [bar.id], name: 'Gaufres', price: 350 })).data.listIds, [bar.id]);
    const both = [s.list.id, bar.id];
    assert.deepEqual((await s.editArticle(s.calendar.id, { listIds: both, name: 'Calendrier', price: 1000 })).data.listIds, both);
    assert.deepEqual((await s.article({ listIds: both, name: 'Bougies', price: 500 })).data.listIds, both);
    assert.deepEqual((await s.shop('Raksha')).data.articles.map((a) => [a.name, a.listIds]), [['Bougies', both], ['Calendrier', both], ['Gaufres', [bar.id]]]);
  });

  test('while a list is withdrawn from sale, none of its articles is sold, unless the sale was made without a connection; one sale takes articles of several lists', async () => {
    const s = await withShop();
    const bar = (await s.addList({ name: 'Bar' })).data;
    await s.editArticle(s.waffles.id, { listIds: [bar.id], name: 'Gaufres', price: 350 });
    const lines = [{ articleId: s.calendar.id, quantity: 1 }, { articleId: s.waffles.id, quantity: 2 }];
    assert.deepEqual([(await s.sell(lines)).data.amount], [1700]);

    await editList(s, bar.id, { name: 'Bar', onSale: false });
    const withdrawn = await s.sell(lines);
    assert.deepEqual([withdrawn.status, withdrawn.data.error], [409, 'article_off_sale']);
    assert.equal((await s.sell([lines[0]])).status, 201);
    const offline = await s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
      method: 'POST',
      token: s.tokens.Raksha,
      body: { date: '2026-12-12', lines, reference: 'K7Q2MX' },
    });
    assert.equal(offline.status, 201);
    // The articles keep their own state for when the list is back on sale.
    assert.deepEqual((await s.shop('Raksha')).data.articles.map((a) => a.onSale), [true, true]);

    await editList(s, bar.id, { name: 'Bar', onSale: true });
    assert.equal((await s.sell(lines)).status, 201);
  });

  test('two lists each have an article of the same name at its own price, and one sale takes both', async () => {
    const s = await withShop();
    const bar = (await s.addList({ name: 'Bar' })).data;
    const dear = await s.article({ listIds: [bar.id], name: 'Gaufres', price: 400 });
    assert.equal(dear.status, 201);
    const sale = (await s.sell([{ articleId: s.waffles.id, quantity: 1 }, { articleId: dear.data.id, quantity: 2 }])).data;
    assert.deepEqual([sale.amount, sale.lines.map((l) => [l.name, l.price, l.quantity])], [1150, [['Gaufres', 350, 1], ['Gaufres', 400, 2]]]);

    assert.equal((await s.editArticle(dear.data.id, { listIds: [bar.id], name: 'Gaufres', price: 450 })).data.price, 450);
    for (const tried of [
      await s.article({ listIds: [bar.id], name: 'gaufres', price: 500 }),
      await s.editArticle(s.waffles.id, { listIds: [s.list.id, bar.id], name: 'Gaufres', price: 350 }),
    ]) {
      assert.deepEqual([tried.status, tried.data.error], [409, 'article_name_taken']);
    }
    assert.deepEqual((await s.shop('Raksha')).data.articles.map((a) => [a.name, a.price, a.listIds]), [
      ['Calendrier', 1000, [s.list.id]],
      ['Gaufres', 350, [s.list.id]],
      ['Gaufres', 450, [bar.id]],
    ]);
  });

  test('an article of several lists is sold while one of them is on sale', async () => {
    const s = await withShop();
    const bar = (await s.addList({ name: 'Bar', onSale: false })).data;
    await s.editArticle(s.waffles.id, { listIds: [s.list.id, bar.id], name: 'Gaufres', price: 350 });
    const lines = [{ articleId: s.waffles.id, quantity: 2 }];
    assert.equal((await s.sell(lines)).data.amount, 700);
    await editList(s, s.list.id, { name: 'Fête d’unité', onSale: false });
    const withdrawn = await s.sell(lines);
    assert.deepEqual([withdrawn.status, withdrawn.data.error], [409, 'article_off_sale']);
    await editList(s, bar.id, { name: 'Bar', onSale: true });
    assert.equal((await s.sell(lines)).status, 201);
  });

  test('a list is deleted once each of its articles is in another, where it stays', async () => {
    const s = await withShop();
    const bar = (await s.addList({ name: 'Bar' })).data;
    await s.editArticle(s.calendar.id, { listIds: [s.list.id, bar.id], name: 'Calendrier', price: 1000 });
    const alone = await deleteList(s, s.list.id);
    assert.deepEqual([alone.status, alone.data.error], [409, 'list_has_articles']);
    await s.editArticle(s.waffles.id, { listIds: [s.list.id, bar.id], name: 'Gaufres', price: 350 });
    assert.equal((await deleteList(s, s.list.id)).status, 200);
    const { lists, articles } = (await s.shop('Raksha')).data;
    assert.deepEqual(lists, [bar]);
    assert.deepEqual(articles.map((a) => [a.name, a.listIds]), [['Calendrier', [bar.id]], ['Gaufres', [bar.id]]]);
  });

  test('a list without articles is deleted', async () => {
    const s = await withShop();
    const full = await deleteList(s, s.list.id);
    assert.deepEqual([full.status, full.data.error], [409, 'list_has_articles']);
    for (const a of [s.calendar, s.waffles]) await s.call(`/api/sales/articles/${a.id}`, { method: 'DELETE', token: s.tokens.Raksha });
    assert.equal((await deleteList(s, s.list.id)).status, 200);
    assert.deepEqual((await s.shop('Raksha')).data.lists, []);
  });

  test('a section without sales is deleted with its lists and their articles', async () => {
    const s = await withShop();
    const id = s.db.prepare(`INSERT INTO sections (name, branch, created_at) VALUES ('Ronde', 'baladins', 0) RETURNING id`).get().id;
    const listId = s.db.prepare(`INSERT INTO article_lists (section_id, name, on_sale, created_at) VALUES (?, 'Bar', 1, 0) RETURNING id`).get(id).id;
    const articleId = s.db.prepare(`INSERT INTO articles (section_id, name, price, created_at) VALUES (?, 'Gaufres', 350, 0) RETURNING id`).get(id).id;
    s.db.prepare('INSERT INTO listed_articles (article_id, list_id) VALUES (?, ?)').run(articleId, listId);
    assert.equal((await s.call(`/api/admin/sections/${id}`, { method: 'DELETE', token: s.admin })).status, 200);
    assert.equal(s.db.prepare('SELECT COUNT(*) AS n FROM article_lists WHERE section_id = ?').get(id).n, 0);
  });
});

test('the articles a section had before the lists are in a first one, « Articles », on sale; their images and their sales’ lines stay theirs', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 72);
  db.exec(`INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 0), (2, 'Troupe', 'eclaireurs', 0), (3, 'Ronde', 'baladins', 0);
    INSERT INTO articles (id, section_id, name, price, on_sale, created_at) VALUES (4, 1, 'Gaufres', 350, 1, 5), (5, 1, 'Bougies', 500, 0, 6), (6, 2, 'Gaufres', 400, 1, 7);
    INSERT INTO article_images (id, article_id, drive_file_id) VALUES (3, 5, 'file-1');
    INSERT INTO sales (id, section_id, date, created_at) VALUES (1, 1, '2026-12-12', 0);
    INSERT INTO sale_lines (sale_id, article_id, name, price, quantity) VALUES (1, 4, 'Gaufres', 350, 1);`);
  migrate(db);
  const rows = (sql) => db.prepare(sql).all().map((x) => Object.values(x));
  assert.deepEqual(rows('SELECT section_id, name, on_sale FROM article_lists ORDER BY section_id'), [[1, 'Articles', 1], [2, 'Articles', 1]]);
  assert.deepEqual(
    rows('SELECT a.id, l.section_id, a.name, a.price, a.on_sale, a.created_at FROM articles a JOIN listed_articles x ON x.article_id = a.id JOIN article_lists l ON l.id = x.list_id ORDER BY a.id'),
    [[4, 1, 'Gaufres', 350, 1, 5], [5, 1, 'Bougies', 500, 0, 6], [6, 2, 'Gaufres', 400, 1, 7]],
  );
  assert.deepEqual(rows('SELECT id, article_id FROM article_images'), [[3, 5]]);
  db.exec('DELETE FROM articles WHERE id = 4');
  assert.deepEqual(rows('SELECT article_id FROM sale_lines'), [[null]]);
});

describe('Ventes: selling', () => {
  test('a sale waits for its payment with a QR code for the section’s default account, its holder, its total and what was sold', async () => {
    const { sell, calendar, waffles, account, shop } = await withShop();
    const made = await sell([{ articleId: calendar.id, quantity: 3 }, { articleId: waffles.id, quantity: 2 }]);
    assert.equal(made.status, 201);
    const { id } = made.data;
    assert.deepEqual(made.data, {
      id,
      reference: null,
      sectionId: made.data.sectionId,
      date: '2026-12-12',
      amount: 3700,
      lines: [
        { id: made.data.lines[0].id, articleId: calendar.id, name: 'Calendrier', price: 1000, quantity: 3, activityId: null, categoryId: null, entryId: null },
        { id: made.data.lines[1].id, articleId: waffles.id, name: 'Gaufres', price: 350, quantity: 2, activityId: null, categoryId: null, entryId: null },
      ],
      description: `Vente ${id} : 3 × Calendrier, 2 × Gaufres`,
      bankAccountId: account.id,
      paid: false,
      debtorId: null,
      debtor: null,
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
    const { db, call, sections, tokens, sell, paid, calendar, addList, article, account } = await withShop();
    // Recorded before its holder was asked.
    db.prepare('UPDATE bank_accounts SET holder = NULL WHERE id = ?').run(account.id);
    const noHolder = (await sell([{ articleId: calendar.id, quantity: 1 }])).data;
    assert.deepEqual([noHolder.bankAccountId, noHolder.qr], [account.id, null]);
    const ofTroupe = (await addList({ name: 'Bar' }, 'Kaa', 'eclaireurs')).data;
    const candles = (await article({ listIds: [ofTroupe.id], name: 'Bougies', price: 500 }, 'Kaa', 'eclaireurs')).data;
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

  test('a sale made without a connection is called by the reference of the QR code its buyer was shown, in the books too', async () => {
    const s = await withShop();
    const { validate, into, activity, books } = await withBooks(s);
    // As the app sends what it kept: the sale with its reference, not paid yet.
    const made = await s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
      method: 'POST',
      token: s.tokens.Raksha,
      body: { date: '2026-12-12', lines: [{ articleId: s.calendar.id, quantity: 3 }], reference: 'K7Q2MX' },
    });
    assert.equal(made.status, 201);
    assert.equal(made.data.reference, 'K7Q2MX');
    assert.equal(made.data.description, 'Vente K7Q2MX : 3 × Calendrier');
    assert.equal(made.data.qr.split('\n').at(-1), 'Vente K7Q2MX : 3 x Calendrier');
    assert.equal(made.data.paid, false);

    await s.paid(made.data, false);
    await validate(into([made.data], activity.id));
    assert.deepEqual((await books()).entries.map((e) => e.description), ['Vente K7Q2MX : 3 × Calendrier']);
  });

  test('a sale made and paid without a connection arrives paid: in cash without an account, by the transfer with the account of its QR code', async () => {
    const s = await withShop();
    const offline = (reference, paid) =>
      s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
        method: 'POST',
        token: s.tokens.Raksha,
        body: { date: '2026-12-12', lines: [{ articleId: s.waffles.id, quantity: 2 }], reference, paid },
      });
    const cash = (await offline('AAAAAA', { cash: true })).data;
    assert.deepEqual([cash.paid, cash.bankAccountId, cash.qr], [true, null, null]);
    const transfer = (await offline('BBBBBB', { cash: false })).data;
    assert.deepEqual([transfer.paid, transfer.bankAccountId, transfer.qr], [true, s.account.id, null]);

    const unknown = await offline('CCCCCC', { cash: 'yes' });
    assert.deepEqual([unknown.status, unknown.data.field], [400, 'cash']);
    assert.equal((await s.shop('Raksha')).data.sales.length, 2);
  });

  test('a reference is six letters and digits that no one takes for another, and names one sale', async () => {
    const s = await withShop();
    const offline = (reference) =>
      s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
        method: 'POST',
        token: s.tokens.Raksha,
        body: { date: '2026-12-12', lines: [{ articleId: s.waffles.id, quantity: 1 }], reference },
      });
    for (const reference of ['K7Q2M', 'K7Q2MXX', 'k7q2mx', 'K7Q2M0', 'K7Q2MI', 12, null]) {
      const refused = await offline(reference);
      assert.deepEqual([refused.status, refused.data.field], [400, 'reference'], String(reference));
    }
    assert.equal((await offline('K7Q2MX')).status, 201);
    const again = await offline('K7Q2MX');
    assert.deepEqual([again.status, again.data.error], [409, 'sale_reference_taken']);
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
    const { call, tokens, sell, shop, calendar, waffles, editArticle } = await withShop();
    const sale = (await sell([{ articleId: calendar.id, quantity: 2 }, { articleId: waffles.id, quantity: 1 }])).data;
    await editArticle(calendar.id, { name: 'Calendrier 2027', price: 1500 });
    await call(`/api/sales/articles/${waffles.id}`, { method: 'DELETE', token: tokens.Raksha });
    const [kept] = (await shop('Raksha')).data.sales;
    assert.deepEqual(kept.lines, [
      { id: sale.lines[0].id, articleId: calendar.id, name: 'Calendrier', price: 1000, quantity: 2, activityId: null, categoryId: null, entryId: null },
      { id: sale.lines[1].id, articleId: null, name: 'Gaufres', price: 350, quantity: 1, activityId: null, categoryId: null, entryId: null },
    ]);
    assert.deepEqual([kept.amount, kept.description], [2350, sale.description]);
  });

  test('an animateur cancels a sale until it is in the books', async () => {
    const s = await withShop();
    const { call, tokens, sell, paid, calendar, shop } = s;
    const { activity, validate, into } = await withBooks(s);
    const lines = [{ articleId: calendar.id, quantity: 1 }];
    const unpaid = (await sell(lines)).data;
    const done = (await paid((await sell(lines)).data, true)).data;
    const validated = (await paid((await sell(lines)).data, true)).data;
    await validate(into([validated], activity.id));

    assert.equal((await call(`/api/sales/${unpaid.id}`, { method: 'DELETE', token: tokens.Kaa })).status, 403);
    assert.equal((await call(`/api/sales/${unpaid.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.equal((await call(`/api/sales/${done.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    const refused = await call(`/api/sales/${validated.id}`, { method: 'DELETE', token: tokens.Raksha });
    assert.deepEqual([refused.status, refused.data.error], [409, 'sale_validated']);
    assert.deepEqual((await shop('Raksha')).data.sales.map((x) => x.id), [validated.id]);
  });
});

describe('Ventes: on credit', () => {
  // As the app sends it, the member chosen among those of the section's page.
  async function withCredit() {
    const s = await withShop();
    const members = (await s.shop('Raksha')).data.members;
    const member = (firstName) => members.find((m) => m.firstName === firstName);
    const credit = (sale, personId, who = 'Raksha') => s.call(`/api/sales/${sale.id}/credit`, { method: 'POST', token: s.tokens[who], body: { personId } });
    const debts = async (who) => (await s.call('/api/me/debts', { token: s.tokens[who] })).data.sections;
    return { ...s, member, credit, debts };
  }

  test('a section’s animateurs choose the debtor among the whole unit, of which they read the names, the totems and the sections only', async () => {
    const { shop, member, sell, credit, calendar } = await withCredit();
    const { data } = await shop('Raksha');
    assert.deepEqual(data.members.map((m) => m.firstName).sort(), ['Bagheera', 'Baloo', 'Hathi', 'Kaa', 'Mowgli', 'Raksha']);
    for (const m of data.members) assert.deepEqual(Object.keys(m), ['id', 'firstName', 'lastName', 'totem', 'cubTotem', 'sections']);
    assert.deepEqual((await shop('Bagheera')).data.members, []);

    const sale = (await sell([{ articleId: calendar.id, quantity: 1 }])).data;
    assert.equal((await credit(sale, member('Mowgli').id, 'Kaa')).status, 403);
    for (const personId of [null, 999, `${member('Mowgli').id}`]) {
      const tried = await credit(sale, personId);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field: 'personId' }], `${personId}`);
    }
  });

  test('sold on credit, a sale is no longer to pay but to validate; a treasurer makes it an income the member owes until they pay it', async () => {
    const s = await withCredit();
    const { call, tokens, sell, credit, debts, member, calendar, account } = s;
    const { activity, validate, into, books } = await withBooks(s);
    const made = (await sell([{ articleId: calendar.id, quantity: 2 }])).data;
    const { status, data: sale } = await credit(made, member('Kaa').id);
    const debtor = `Kaa ${member('Kaa').lastName}`;
    assert.deepEqual([status, sale.paid, sale.debtor, sale.qr, sale.bankAccountId], [200, false, debtor, null, account.id]);
    const [listed] = (await call('/api/sales', { token: tokens.Baloo })).data.sections;
    assert.deepEqual([listed.unpaid, listed.toValidate], [0, 1]);
    assert.deepEqual(await debts('Kaa'), []);

    assert.equal((await validate(into([sale], activity.id))).status, 200);
    const [entry] = (await books()).entries;
    assert.deepEqual(
      [entry.kind, entry.amount, entry.description, entry.counterpartyName, entry.personId, entry.repaidOn, entry.bankAccountId],
      ['income', 2000, sale.description, debtor, member('Kaa').id, null, account.id],
    );
    const [owed] = await debts('Kaa');
    assert.deepEqual([owed.balance, owed.due.map((e) => e.description)], [2000, [sale.description]]);

    await call(`/api/compta/entries/${entry.id}/repaid`, { method: 'PATCH', token: tokens.Baloo, body: { repaidOn: '2026-12-20' } });
    assert.deepEqual(await debts('Kaa'), []);
  });

  test('a sale on credit of articles of two activities is an income of each, both due by the member, who is once among the debtors', async () => {
    const s = await withCredit();
    const { year, activity, validate, books } = await withBooks(s);
    const other = (await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities`, { method: 'POST', token: s.tokens.Baloo, body: { yearId: year.id, name: 'Vente de gaufres' } })).data;
    const sale = (await s.credit((await s.sell([{ articleId: s.calendar.id, quantity: 1 }, { articleId: s.waffles.id, quantity: 1 }])).data, s.member('Mowgli').id)).data;
    const [calendars, waffleLine] = sale.lines;
    await validate({ lines: [{ id: calendars.id, activityId: activity.id, categoryId: null }, { id: waffleLine.id, activityId: other.id, categoryId: null }] });
    const { entries, counterparties } = await books();
    assert.deepEqual(entries.map((e) => [e.amount, e.personId]).sort((a, b) => b[0] - a[0]), [[1000, s.member('Mowgli').id], [350, s.member('Mowgli').id]]);
    assert.equal(counterparties.filter((c) => c.kind === 'income' && c.personId === s.member('Mowgli').id).length, 1);
  });

  test('a sale is paid or on credit, not both; on credit, an animateur deletes it until it is in the books', async () => {
    const { call, tokens, sell, paid, credit, member, shop, calendar } = await withCredit();
    const lines = [{ articleId: calendar.id, quantity: 1 }];
    const settled = (await paid((await sell(lines)).data, true)).data;
    const late = await credit(settled, member('Mowgli').id);
    assert.deepEqual([late.status, late.data.error], [409, 'sale_paid']);

    const owed = (await credit((await sell(lines)).data, member('Mowgli').id)).data;
    for (const again of [await paid(owed, true), await credit(owed, member('Kaa').id)]) {
      assert.deepEqual([again.status, again.data.error], [409, 'sale_on_credit']);
    }
    assert.equal((await call(`/api/sales/${owed.id}`, { method: 'DELETE', token: tokens.Raksha })).status, 200);
    assert.deepEqual((await shop('Raksha')).data.sales.map((x) => x.id), [settled.id]);
  });

  test('a sale made on credit without a connection arrives with its debtor; refused, nothing of it stays', async () => {
    const { call, sections, tokens, member, shop, waffles } = await withCredit();
    const offline = (reference, personId) =>
      call(`/api/sales/sections/${sections.louveteaux}/sales`, {
        method: 'POST',
        token: tokens.Raksha,
        body: { date: '2026-12-12', lines: [{ articleId: waffles.id, quantity: 2 }], reference, credit: { personId } },
      });
    const made = await offline('AAAAAA', member('Mowgli').id);
    assert.deepEqual([made.status, made.data.paid, made.data.debtor, made.data.qr], [201, false, `Mowgli ${member('Mowgli').lastName}`, null]);
    const unknown = await offline('BBBBBB', 999);
    assert.deepEqual([unknown.status, unknown.data.field], [400, 'personId']);
    assert.deepEqual((await shop('Raksha')).data.sales.map((x) => x.reference), ['AAAAAA']);
  });

  test('a member gone from Desk before their sale is validated still owes it, under their name', async () => {
    const s = await withCredit();
    const { activity, validate, into, books } = await withBooks(s);
    const mowgli = s.member('Mowgli');
    const sale = (await s.credit((await s.sell([{ articleId: s.calendar.id, quantity: 1 }])).data, mowgli.id)).data;
    await s.importDesk(csv(...UNIT.slice(1)));
    assert.equal((await s.shop('Raksha')).data.members.some((m) => m.id === mowgli.id), false);
    assert.equal((await validate(into([sale], activity.id))).status, 200);
    assert.deepEqual((await books()).entries.map((e) => [e.counterpartyName, e.personId, e.repaidOn]), [[`Mowgli ${mowgli.lastName}`, null, null]]);
  });
});

describe('Ventes: an article’s activity and category', () => {
  test('the section’s activities are offered in the order its treasurer put them in, in the Compta', async () => {
    const s = await withShop();
    const { year, activity } = await withBooks(s);
    const camp = (await s.call(`/api/compta/sections/${s.sections.louveteaux}/activities`, { method: 'POST', token: s.tokens.Baloo, body: { yearId: year.id, name: 'Camp' } })).data;
    const listed = async () => (await s.shop('Raksha')).data.activities.map((a) => a.name);
    assert.deepEqual(await listed(), ['Camp', 'Vente de calendriers']);
    await s.call(`/api/compta/sections/${s.sections.louveteaux}/years/${year.id}/activities/order`, {
      method: 'PATCH',
      token: s.tokens.Baloo,
      body: { activityIds: [activity.id, camp.id] },
    });
    assert.deepEqual(await listed(), ['Vente de calendriers', 'Camp']);
  });

  test('an article may have an activity of its section, open, of the current year, and an income category, which each line of its sales takes', async () => {
    const s = await withShop();
    const { call, admin, tokens, sections, editArticle, shop, sell, calendar, waffles } = s;
    const { year, activity, category } = await withBooks(s);
    const edited = await editArticle(calendar.id, { name: 'Calendrier', price: 1000, activityId: activity.id, categoryId: category.id });
    assert.deepEqual(edited.data, { ...calendar, activityId: activity.id, categoryId: category.id, activityIssue: null });
    for (const who of ['Raksha', 'Bagheera']) {
      const { data } = await shop(who);
      assert.deepEqual(data.articles[0], edited.data, who);
      assert.deepEqual(data.activities, [{ id: activity.id, yearId: year.id, name: 'Vente de calendriers', closed: false }], who);
      assert.deepEqual(data.categories, [category], who);
    }

    const sale = (await sell([{ articleId: calendar.id, quantity: 1 }, { articleId: waffles.id, quantity: 1 }])).data;
    assert.deepEqual(
      sale.lines.map((l) => [l.name, l.activityId, l.categoryId]),
      [['Calendrier', activity.id, category.id], ['Gaufres', null, null]],
    );

    await s.designate('eclaireurs', 'Kaa');
    const hike = (await call(`/api/compta/sections/${sections.eclaireurs}/activities`, { method: 'POST', token: tokens.Kaa, body: { yearId: year.id, name: 'Hike' } })).data;
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    const later = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: next.id, name: 'Vente de calendriers' } })).data;
    const closed = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: year.id, name: 'Souper' } })).data;
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${closed.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    const food = (await call('/api/compta/categories', { method: 'POST', token: tokens.Hathi, body: { kind: 'expense', name: 'Nourriture' } })).data;
    for (const [field, change] of [
      ['activityId', { activityId: hike.id }],
      ['activityId', { activityId: later.id }],
      ['activityId', { activityId: closed.id }],
      ['activityId', { activityId: 999 }],
      ['categoryId', { categoryId: food.id }],
    ]) {
      const tried = await editArticle(waffles.id, { name: 'Gaufres', price: 350, ...change });
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], JSON.stringify(change));
    }
  });

  test('an article whose activity is closed, of another year than the current one, or no longer its section’s is to edit, and its sales have no activity', async () => {
    const s = await withShop();
    const { call, admin, tokens, sections, editArticle, shop, sell, calendar, waffles } = s;
    const { activity, category } = await withBooks(s);
    await editArticle(calendar.id, { name: 'Calendrier', price: 1000, activityId: activity.id, categoryId: category.id });
    const issues = async () => (await shop('Raksha')).data.articles.map((a) => [a.name, a.activityIssue]);

    await call(`/api/compta/sections/${sections.louveteaux}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    assert.deepEqual(await issues(), [['Calendrier', 'closed'], ['Gaufres', null]]);
    const sale = (await sell([{ articleId: calendar.id, quantity: 1 }])).data;
    assert.deepEqual(sale.lines.map((l) => [l.activityId, l.categoryId]), [[null, category.id]]);
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: false } });
    assert.deepEqual(await issues(), [['Calendrier', null], ['Gaufres', null]]);

    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    await s.importDesk(csv(...UNIT), next.id);
    await call(`/api/admin/years/${next.id}/current`, { method: 'POST', token: admin, body: {} });
    assert.deepEqual(await issues(), [['Calendrier', 'other_year'], ['Gaufres', null]]);

    const supper = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: next.id, name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.staff] },
    })).data;
    await editArticle(waffles.id, { name: 'Gaufres', price: 350, activityId: supper.id, categoryId: null });
    assert.deepEqual(await issues(), [['Calendrier', 'other_year'], ['Gaufres', null]]);
    await call(`/api/compta/activities/${supper.id}`, { method: 'PATCH', token: tokens.Hathi, body: { name: 'Souper d’unité', sectionIds: [sections.staff] } });
    assert.deepEqual(await issues(), [['Calendrier', 'other_year'], ['Gaufres', 'not_listed']]);
  });

  test('the articles of a section and its sales to validate follow a common activity that becomes one of its own', async () => {
    const s = await withShop();
    const { call, tokens, sections, editArticle, shop, sell, calendar } = s;
    const { year } = await withBooks(s);
    const supper = (await call('/api/compta/activities', {
      method: 'POST',
      token: tokens.Hathi,
      body: { yearId: year.id, name: 'Souper d’unité', sectionIds: [sections.louveteaux, sections.staff] },
    })).data;
    await editArticle(calendar.id, { name: 'Calendrier', price: 1000, activityId: supper.id });
    await sell([{ articleId: calendar.id, quantity: 1 }]);
    await call(`/api/compta/sections/${sections.louveteaux}/entries`, {
      method: 'POST',
      token: tokens.Baloo,
      body: { kind: 'expense', date: '2026-12-12', amount: 4250, activityId: supper.id, categories: [{ categoryId: null, amount: 4250 }], description: 'Courses', counterpartyId: null, repaidOn: null, bankAccountId: null },
    });
    assert.equal((await call(`/api/compta/activities/${supper.id}/split`, { method: 'POST', token: tokens.Hathi, body: {} })).status, 200);

    const { activities, articles, sales } = (await shop('Raksha')).data;
    const own = activities.find((a) => a.name === 'Souper d’unité');
    assert.notEqual(own.id, supper.id);
    assert.deepEqual([articles[0].activityId, articles[0].activityIssue], [own.id, null]);
    assert.deepEqual(sales[0].lines.map((l) => l.activityId), [own.id]);
  });

  test('a section’s animateur moves several of its articles into an activity at once', async () => {
    const s = await withShop();
    const { call, admin, tokens, sections, addList, editArticle, shop, article, calendar, waffles } = s;
    const { activity } = await withBooks(s);
    for (const [a, name, price] of [[calendar, 'Calendrier', 1000], [waffles, 'Gaufres', 350]]) {
      await editArticle(a.id, { name, price, activityId: activity.id, categoryId: null });
    }
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data;
    await s.importDesk(csv(...UNIT), next.id);
    await call(`/api/admin/years/${next.id}/current`, { method: 'POST', token: admin, body: {} });
    const again = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: next.id, name: 'Vente de calendriers' } })).data;
    const move = (body, who = 'Raksha') =>
      call(`/api/sales/sections/${sections.louveteaux}/articles/activity`, { method: 'POST', token: tokens[who], body });

    for (const who of ['Bagheera', 'Kaa']) assert.equal((await move({ articleIds: [calendar.id], activityId: again.id }, who)).status, 403, who);
    const ofTroupe = (await addList({ name: 'Bar' }, 'Kaa', 'eclaireurs')).data;
    const candles = (await article({ listIds: [ofTroupe.id], name: 'Bougies', price: 500 }, 'Kaa', 'eclaireurs')).data;
    for (const [field, body] of [
      ['articleIds', { articleIds: [], activityId: again.id }],
      ['articleIds', { articleIds: [calendar.id, candles.id], activityId: again.id }],
      ['articleIds', { articleIds: [calendar.id, calendar.id], activityId: again.id }],
      ['activityId', { articleIds: [calendar.id], activityId: activity.id }],
      ['activityId', { articleIds: [calendar.id], activityId: null }],
    ]) {
      const tried = await move(body);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], JSON.stringify(body));
    }

    const moved = await move({ articleIds: [calendar.id, waffles.id], activityId: again.id });
    assert.equal(moved.status, 200);
    assert.deepEqual(moved.data.articles.map((a) => [a.name, a.activityId, a.activityIssue]), [['Calendrier', again.id, null], ['Gaufres', again.id, null]]);
    assert.deepEqual((await shop('Raksha')).data.articles, moved.data.articles);
  });
});

describe('Ventes: into the books', () => {
  test('a treasurer makes the paid sales incomes of an activity, each on its day and received where it was paid', async () => {
    const s = await withShop();
    const { sell, paid, shop, calendar, waffles, account } = s;
    const { activity, category, validate, into, books } = await withBooks(s);
    const byTransfer = (await paid((await sell([{ articleId: calendar.id, quantity: 3 }], 'Raksha', '2026-12-12')).data, false)).data;
    const inCash = (await paid((await sell([{ articleId: waffles.id, quantity: 2 }], 'Raksha', '2026-12-13')).data, true)).data;
    const unpaid = (await sell([{ articleId: waffles.id, quantity: 1 }])).data;
    assert.equal((await shop('Baloo')).data.canValidate, true);

    const done = await validate(into([byTransfer, inCash], activity.id, category.id));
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

    const twoLines = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }, { articleId: waffles.id, quantity: 1 }])).data, true)).data;
    for (const lines of [
      into([byTransfer], activity.id).lines,
      into([unpaid], activity.id).lines,
      [],
      [...into([twoLines], activity.id).lines, ...into([twoLines], activity.id).lines],
      into([twoLines], activity.id).lines.slice(1),
    ]) {
      const again = await validate({ lines });
      assert.deepEqual([again.status, again.data], [400, { error: 'invalid', field: 'lines' }], JSON.stringify(lines));
    }
  });

  test('a sale of articles of two activities becomes an income of each, split among its lines’ categories', async () => {
    const s = await withShop();
    const { call, tokens, sections, article, sell, paid, calendar, waffles } = s;
    const { year, activity, category, validate, books } = await withBooks(s);
    const waffleSale = (await call(`/api/compta/sections/${sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: year.id, name: 'Vente de gaufres' } })).data;
    const candles = (await article({ name: 'Bougies', price: 500 })).data;
    const sale = (await paid((await sell([
      { articleId: calendar.id, quantity: 3 },
      { articleId: waffles.id, quantity: 2 },
      { articleId: candles.id, quantity: 1 },
    ])).data, true)).data;
    const [calendars, waffleLine, candleLine] = sale.lines;
    const done = await validate({
      lines: [
        { id: calendars.id, activityId: activity.id, categoryId: category.id },
        { id: waffleLine.id, activityId: waffleSale.id, categoryId: null },
        { id: candleLine.id, activityId: activity.id, categoryId: null },
      ],
    });
    assert.equal(done.status, 200);
    const { entries } = await books();
    assert.deepEqual(
      entries.map((e) => [e.activityId, e.amount, e.categories, e.description]).sort((a, b) => b[1] - a[1]),
      [
        [activity.id, 3500, [{ categoryId: category.id, amount: 3000 }, { categoryId: null, amount: 500 }], `Vente ${sale.id} : 3 × Calendrier, 1 × Bougies`],
        [waffleSale.id, 700, [{ categoryId: null, amount: 700 }], `Vente ${sale.id} : 2 × Gaufres`],
      ],
    );
    const [validated] = done.data.sales;
    const entryOf = (activityId) => entries.find((e) => e.activityId === activityId).id;
    assert.deepEqual(validated.lines.map((l) => l.entryId), [entryOf(activity.id), entryOf(waffleSale.id), entryOf(activity.id)]);
  });

  test('only the section’s treasurers make its sales incomes, in an activity of the section and an income category', async () => {
    const s = await withShop();
    const { call, sell, paid, calendar, sections, tokens } = s;
    const { activity, validate, into, year } = await withBooks(s);
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }])).data, true)).data;
    for (const who of ['Raksha', 'Hathi', 'Kaa']) assert.equal((await validate(into([sale], activity.id), who)).status, 403, who);

    await s.designate('eclaireurs', 'Kaa');
    const troupe = (await call(`/api/compta/sections/${sections.eclaireurs}/activities`, { method: 'POST', token: tokens.Kaa, body: { yearId: year.id, name: 'Hike' } })).data;
    const dues = (await call('/api/compta/categories', { method: 'POST', token: tokens.Hathi, body: { kind: 'expense', name: 'Nourriture' } })).data;
    for (const [field, body] of [['activityId', into([sale], troupe.id)], ['activityId', into([sale], null)], ['categoryId', into([sale], activity.id, dues.id)]]) {
      const tried = await validate(body);
      assert.deepEqual([tried.status, tried.data], [400, { error: 'invalid', field }], field);
    }
  });

  test('a closed activity is listed as such, and takes no sale', async () => {
    const s = await withShop();
    const { call, tokens, sections, sell, paid, shop, calendar } = s;
    const { activity, validate, into } = await withBooks(s);
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }])).data, true)).data;
    await call(`/api/compta/sections/${sections.louveteaux}/activities/${activity.id}/closed`, { method: 'PATCH', token: tokens.Baloo, body: { closed: true } });
    assert.deepEqual((await shop('Baloo')).data.activities.map((a) => [a.id, a.closed]), [[activity.id, true]]);
    const refused = await validate(into([sale], activity.id));
    assert.deepEqual([refused.status, refused.data.error], [409, 'activity_closed']);
  });

  test('an income deleted from the books puts its lines of the sale back among those to validate', async () => {
    const s = await withShop();
    const { call, tokens, sell, paid, shop, calendar, waffles } = s;
    const { year, activity, validate, into, books } = await withBooks(s);
    const other = (await call(`/api/compta/sections/${s.sections.louveteaux}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId: year.id, name: 'Vente de gaufres' } })).data;
    const sale = (await paid((await sell([{ articleId: calendar.id, quantity: 1 }, { articleId: waffles.id, quantity: 1 }])).data, true)).data;
    const [calendars, waffleLine] = sale.lines;
    await validate({ lines: [{ id: calendars.id, activityId: activity.id, categoryId: null }, { id: waffleLine.id, activityId: other.id, categoryId: null }] });
    const gone = (await books()).entries.find((e) => e.activityId === other.id);
    assert.equal((await call(`/api/compta/entries/${gone.id}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.deepEqual((await shop('Baloo')).data.sales[0].lines.map((l) => l.entryId === null), [false, true]);
    const listed = (await call('/api/sales', { token: tokens.Baloo })).data.sections[0];
    assert.equal(listed.toValidate, 1);

    assert.equal((await validate(into([sale], activity.id))).status, 400);
    const again = await validate({ lines: [{ id: waffleLine.id, activityId: activity.id, categoryId: null }] });
    assert.equal(again.status, 200);
    const entries = (await books()).entries.filter((e) => e.activityId === activity.id);
    assert.deepEqual(entries.map((e) => e.description).sort(), [`Vente ${sale.id} : 1 × Calendrier`, `Vente ${sale.id} : 1 × Gaufres`]);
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

describe('Ventes: a write sent again', () => {
  // As the app sends a sale it kept: under a name of its own for this write, here one that no
  // scanner of secrets takes for a password.
  const SAME_WRITE = 'the-sale-sent-twice';

  test('a sale the app sends twice, not knowing whether the first arrived, is made once, and answered the same', async () => {
    const s = await withShop();
    const send = (key, who = 'Raksha') =>
      s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
        method: 'POST',
        token: s.tokens[who],
        key,
        body: { date: '2026-12-12', lines: [{ articleId: s.calendar.id, quantity: 1 }], reference: 'K7Q2MX', paid: { cash: true } },
      });
    const first = await send(SAME_WRITE);
    assert.equal(first.status, 201);
    const again = await send(SAME_WRITE);
    assert.deepEqual(again, first);
    assert.equal((await s.shop('Raksha')).data.sales.length, 1);

    // Another member's write under the same key is their own.
    const other = await send(SAME_WRITE, 'Baloo');
    assert.deepEqual([other.status, other.data.error], [409, 'sale_reference_taken']);
  });

  test('a write the server refused is tried anew when sent again', async () => {
    const s = await withShop();
    const send = (quantity) =>
      s.call(`/api/sales/sections/${s.sections.louveteaux}/sales`, {
        method: 'POST',
        token: s.tokens.Raksha,
        key: SAME_WRITE,
        body: { date: '2026-12-12', lines: [{ articleId: s.calendar.id, quantity }] },
      });
    assert.equal((await send(0)).status, 400);
    assert.equal((await send(1)).status, 201);
  });

  test('a write sent again while its first copy has no answer yet is told to come back; one a restart cut short, two minutes old, is done anew', async () => {
    const s = await withShop();
    const raksha = s.db.prepare('SELECT id FROM users WHERE email = ?').get('raksha@example.be').id;
    const begun = (at) =>
      s.db.prepare(`INSERT OR REPLACE INTO answered_writes (user_id, key, status, body, created_at) VALUES (?, ?, 0, '', ?)`).run(raksha, SAME_WRITE, at);
    const send = () => s.sell([{ articleId: s.calendar.id, quantity: 1 }], 'Raksha', '2026-12-12', SAME_WRITE);

    begun(Date.now());
    const meanwhile = await send();
    assert.deepEqual([meanwhile.status, meanwhile.data.error], [503, 'write_in_progress']);
    assert.equal((await s.shop('Raksha')).data.sales.length, 0);

    begun(Date.now() - 121_000);
    assert.equal((await send()).status, 201);
    assert.equal((await s.shop('Raksha')).data.sales.length, 1);
  });

  test('a key is 16 to 64 letters, digits, hyphens or underscores', async () => {
    const s = await withShop();
    for (const key of ['short', 'with spaces in the key', 'x'.repeat(65)]) {
      const refused = await s.sell([{ articleId: s.calendar.id, quantity: 1 }], 'Raksha', '2026-12-12', key);
      assert.deepEqual([refused.status, refused.data.field], [400, 'Idempotency-Key'], key);
    }
  });
});

test('the articles’ images kept in the database are deleted, those in the Drive stay, and the ids go on from the last one given', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 68);
  db.exec(`INSERT INTO sections (id, name, branch, created_at) VALUES (1, 'Meute', 'louveteaux', 0);
    INSERT INTO articles (id, section_id, name, price, created_at) VALUES (1, 1, 'Gaufres', 350, 0), (2, 1, 'Bougies', 500, 0);
    INSERT INTO article_images (id, article_id, jpeg) VALUES (8, 1, x'ffd8ff');`);
  migrate(db, 69);
  db.exec(`INSERT INTO article_images (id, article_id, drive_file_id) VALUES (3, 2, 'file-1')`);
  migrate(db);
  assert.deepEqual(db.prepare('SELECT * FROM article_images').all().map((i) => ({ ...i })), [{ id: 3, article_id: 2, drive_file_id: 'file-1' }]);
  assert.equal(db.prepare('SELECT COUNT(*) AS n FROM articles').get().n, 2);
  assert.equal(db.prepare(`INSERT INTO article_images (article_id, drive_file_id) VALUES (1, 'file-2') RETURNING id`).get().id, 9);
});
