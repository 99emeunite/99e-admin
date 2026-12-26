import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit } from './unit.js';
import { fakeGoogle, googleConfig } from './fake-google.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

// A photo as the app sends it: a JPEG, shrunk. Its content is the test's to tell apart.
const photo = (content = 'ticket') => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff, 0xe0]), Buffer.from(content)]);

// The unit's Drive is linked, 2026-2027 is a scout year, and Baloo keeps the meute's books.
async function start({ linked = true } = {}) {
  const google = fakeGoogle({ 'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' } });
  const unit = await startUnit(servers, googleConfig(google));
  const { call, admin, sections, designate, tokens, base } = unit;
  if (linked) await call('/api/admin/drive', { method: 'POST', token: admin, body: { code: 'code-1' } });
  const yearId = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2026 } })).data.id;
  await designate('louveteaux', 'Baloo');
  const meute = sections.louveteaux;
  const add = (who, file, fields = {}, sectionId = meute) =>
    call(`/api/compta/sections/${sectionId}/receipts`, {
      method: 'POST',
      token: tokens[who],
      body: { file: file.toString('base64'), name: null, date: null, amount: null, toReview: false, otherAmounts: [], ...fields },
    });
  const list = (who, sectionId = meute, year = yearId) => call(`/api/compta/sections/${sectionId}/years/${year}/receipts`, { token: tokens[who] });
  const file = async (who, id) => {
    const res = await fetch(`${base}/api/compta/receipts/${id}/file`, { headers: { Authorization: `Bearer ${tokens[who]}` } });
    return { status: res.status, type: res.headers.get('content-type'), bytes: Buffer.from(await res.arrayBuffer()) };
  };
  const root = (await call('/api/admin/drive', { token: admin })).data.drive?.folderId;
  // What the account's Drive shows in the folder at the end of [path], from « Compta » in the app's, by name.
  const drive = (...path) => google.listed('unite@gmail.com', google.folderAt('unite@gmail.com', root, 'Compta', ...path)).sort();
  return { ...unit, google, meute, yearId, add, list, file, root, drive };
}

describe('Receipts', () => {
  test('a treasurer adds a receipt’s photo: it goes to « Compta » in the linked Drive, in the folder of its scout year, then of its section, and the section’s animateurs and the unit staff see it', async () => {
    const { google, add, list, file, drive, meute } = await start();
    const added = await add('Baloo', photo('colruyt'), { name: 'Colruyt', date: '2026-11-03', amount: 4250 });
    assert.equal(added.status, 201);
    assert.deepEqual(added.data, {
      id: 1,
      sectionId: meute,
      name: 'Colruyt',
      date: '2026-11-03',
      amount: 4250,
      mediaType: 'image/jpeg',
      toReview: false,
      otherAmounts: [],
      entries: [],
    });

    assert.deepEqual(drive(), ['2026-2027/']);
    assert.deepEqual(drive('2026-2027'), ['MEUTE FLEUR ROUGE/']);
    assert.deepEqual(drive('2026-2027', 'MEUTE FLEUR ROUGE'), ['2026-11-03 Colruyt 42,50.jpg']);
    const kept = google.files.get(google.idOf('2026-11-03 Colruyt 42,50.jpg'));
    assert.equal(kept.mimeType, 'image/jpeg');
    assert.deepEqual(kept.bytes, photo('colruyt'));

    for (const who of ['Baloo', 'Raksha', 'Hathi']) {
      const seen = await list(who);
      assert.deepEqual(seen.data.receipts, [added.data], who);
      assert.equal(seen.data.canWrite, who === 'Baloo', who);
      assert.equal(seen.data.driveLinked, true);
      const shown = await file(who, 1);
      assert.deepEqual([shown.status, shown.type], [200, 'image/jpeg'], who);
      assert.deepEqual(shown.bytes, photo('colruyt'), who);
    }
  });

  test('an administrator chooses the Drive folder: « Compta » moves into it with its years, and the receipts added later go there too', async () => {
    const { google, add, call, admin, root } = await start();
    await add('Baloo', photo('colruyt'), { name: 'Colruyt', date: '2026-11-03', amount: 4250 });
    const scouts = google.made('unite@gmail.com', { name: 'Scouts', mimeType: 'application/vnd.google-apps.folder' });
    const chosen = await call('/api/admin/drive', { method: 'PATCH', token: admin, body: { folderId: scouts } });
    assert.equal(chosen.status, 200);
    assert.deepEqual([chosen.data.drive.folderId, chosen.data.drive.folderName], [scouts, 'Scouts']);

    await add('Baloo', photo('brico'), { name: 'Brico', date: '2027-03-12', amount: 1990 });
    const inScouts = (...path) => google.listed('unite@gmail.com', google.folderAt('unite@gmail.com', scouts, 'Compta', ...path)).sort();
    assert.deepEqual(inScouts(), ['2026-2027/']);
    assert.deepEqual(inScouts('2026-2027', 'MEUTE FLEUR ROUGE'), ['2026-11-03 Colruyt 42,50.jpg', '2027-03-12 Brico 19,90.jpg']);
    assert.deepEqual(google.listed('unite@gmail.com', root), []);
  });

  test('the years’ folders made before « Compta » was move into it, all of them, with their receipts', async () => {
    const { google, add, file, drive, root } = await start();
    await add('Baloo', photo('colruyt'), { name: 'Colruyt', date: '2026-11-03' });
    await add('Baloo', photo('brico'), { name: 'Brico', date: '2025-11-03' });
    for (const year of ['2025-2026', '2026-2027']) google.files.get(google.idOf(year)).parents = [root];
    google.files.get(google.idOf('Compta')).trashed = true;
    google.made('unite@gmail.com', { name: 'Notes', mimeType: 'text/plain', parents: [root] });

    assert.equal((await add('Baloo', photo('aldi'), { name: 'Aldi', date: '2026-11-04' })).status, 201);
    assert.deepEqual(google.listed('unite@gmail.com', root).sort(), ['Compta/', 'Notes']);
    assert.deepEqual(drive(), ['2025-2026/', '2026-2027/']);
    assert.deepEqual(drive('2026-2027', 'MEUTE FLEUR ROUGE'), ['2026-11-03 Colruyt.jpg', '2026-11-04 Aldi.jpg']);
    assert.deepEqual((await file('Baloo', 2)).bytes, photo('brico'));
  });

  test('the Compta and a section’s page tell the treasurer whether a Drive is linked to add receipts to', async () => {
    for (const linked of [true, false]) {
      const { call, tokens, meute, yearId } = await start({ linked });
      assert.equal((await call('/api/compta', { token: tokens.Baloo })).data.driveLinked, linked);
      assert.equal((await call(`/api/compta/sections/${meute}/years/${yearId}/entries`, { token: tokens.Baloo })).data.driveLinked, linked);
    }
  });

  test('a receipt without a date goes to « Sans date »; a second one to the same folder, even once the section is renamed; the access to the Drive is asked from Google once', async () => {
    const { google, add, call, admin, meute, drive } = await start();
    await add('Baloo', photo('a'));
    await call(`/api/admin/sections/${meute}`, { method: 'PATCH', token: admin, body: { name: 'Seeonee', branch: 'louveteaux' } });
    assert.equal((await add('Baloo', photo('b'), { name: 'Brico' })).status, 201);
    assert.deepEqual(drive(), ['Sans date/']);
    assert.deepEqual(drive('Sans date'), ['MEUTE FLEUR ROUGE/']);
    assert.deepEqual(drive('Sans date', 'MEUTE FLEUR ROUGE'), ['sans date Brico.jpg', 'sans date ticket.jpg']);
    assert.equal(google.refreshed, 1);
  });

  test('only the section’s treasurers add receipts; a cub and another section’s animateur read none', async () => {
    const { add, list, file, drive } = await start();
    assert.equal((await add('Baloo', photo())).status, 201);
    for (const who of ['Raksha', 'Hathi', 'Kaa', 'Mowgli']) assert.equal((await add(who, photo())).status, 403, who);
    for (const who of ['Kaa', 'Mowgli']) {
      assert.equal((await list(who)).status, 403, who);
      assert.equal((await file(who, 1)).status, 403, who);
    }
    assert.equal(drive('Sans date', 'MEUTE FLEUR ROUGE').length, 1);
  });

  test('a year lists its receipts, the latest first, after those without a date, which every year lists', async () => {
    const { add, list, call, admin } = await start();
    const next = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2027 } })).data.id;
    await add('Baloo', photo(), { name: 'Septembre', date: '2026-09-01' });
    await add('Baloo', photo(), { name: 'Août', date: '2027-08-31' });
    await add('Baloo', photo(), { name: 'Sans date' });
    await add('Baloo', photo(), { name: 'Année suivante', date: '2027-09-01' });
    const names = async (year) => (await list('Baloo', undefined, year)).data.receipts.map((r) => r.name);
    assert.deepEqual(await names(undefined), ['Sans date', 'Août', 'Septembre']);
    assert.deepEqual(await names(next), ['Sans date', 'Année suivante']);
  });

  test('a treasurer completes a receipt: its file takes its date, its name and its amount in the Drive, and goes to its scout year', async () => {
    const { add, list, call, tokens, drive } = await start();
    await add('Baloo', photo());
    const patch = (who, body) => call('/api/compta/receipts/1', { method: 'PATCH', token: tokens[who], body });
    const changed = await patch('Baloo', { name: 'Brico / Plan-it', date: '2026-10-12', amount: 1205 });
    assert.equal(changed.status, 200);
    assert.deepEqual((await list('Raksha')).data.receipts, [
      {
        id: 1,
        sectionId: changed.data.sectionId,
        name: 'Brico / Plan-it',
        date: '2026-10-12',
        amount: 1205,
        mediaType: 'image/jpeg',
        toReview: false,
        otherAmounts: [],
        entries: [],
      },
    ]);
    assert.deepEqual(drive('2026-2027', 'MEUTE FLEUR ROUGE'), ['2026-10-12 Brico   Plan-it 12,05.jpg']);
    assert.deepEqual(drive('Sans date', 'MEUTE FLEUR ROUGE'), []);

    assert.equal((await patch('Raksha', { name: null, date: null, amount: null })).status, 403);
    for (const [field, body] of [
      ['date', { name: null, date: '2026-02-30', amount: null }],
      ['amount', { name: null, date: null, amount: 0 }],
      ['name', { name: '', date: null, amount: null }],
    ]) {
      const refused = await patch('Baloo', body);
      assert.deepEqual([refused.status, refused.data.field], [400, field]);
    }
  });

  test('a treasurer deletes a receipt: its file goes to the Drive’s bin', async () => {
    const { google, add, list, call, tokens } = await start();
    await add('Baloo', photo());
    assert.equal((await call('/api/compta/receipts/1', { method: 'DELETE', token: tokens.Raksha })).status, 403);
    assert.equal((await call('/api/compta/receipts/1', { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.deepEqual((await list('Baloo')).data.receipts, []);
    assert.equal(google.files.get(google.idOf('sans date ticket.jpg')).trashed, true);
  });

  test('a treasurer adds an invoice as a PDF: the Drive keeps it as it is, under its date, its name and its amount, and it is read as a PDF', async () => {
    const { google, add, list, file, call, tokens } = await start();
    const invoice = Buffer.from('%PDF-1.7 facture');
    const added = await add('Baloo', invoice, { name: 'Decathlon', date: '2026-10-05', amount: 12990 });
    assert.deepEqual([added.status, added.data.mediaType], [201, 'application/pdf']);
    const kept = google.files.get(google.idOf('2026-10-05 Decathlon 129,90.pdf'));
    assert.equal(kept.mimeType, 'application/pdf');
    assert.deepEqual(kept.bytes, invoice);
    assert.equal((await list('Raksha')).data.receipts[0].mediaType, 'application/pdf');
    const shown = await file('Raksha', 1);
    assert.deepEqual([shown.status, shown.type], [200, 'application/pdf']);
    assert.deepEqual(shown.bytes, invoice);

    await call('/api/compta/receipts/1', { method: 'PATCH', token: tokens.Baloo, body: { name: 'Decathlon', date: '2026-10-05', amount: 12900 } });
    assert.equal(google.files.get(google.idOf('2026-10-05 Decathlon 129,00.pdf')).mimeType, 'application/pdf');
  });

  test('a scout year runs from September to August: a receipt follows its date from one year’s folder to another, and one found elsewhere in the Drive is brought in when saved', async () => {
    const { google, add, call, tokens, drive, root } = await start();
    await add('Baloo', photo(), { name: 'Août', date: '2027-08-31' });
    await add('Baloo', photo(), { name: 'Septembre', date: '2027-09-01' });
    assert.deepEqual(drive(), ['2026-2027/', '2027-2028/']);
    assert.deepEqual(drive('2026-2027', 'MEUTE FLEUR ROUGE'), ['2027-08-31 Août.jpg']);
    assert.deepEqual(drive('2027-2028', 'MEUTE FLEUR ROUGE'), ['2027-09-01 Septembre.jpg']);

    const patch = (id, body) => call(`/api/compta/receipts/${id}`, { method: 'PATCH', token: tokens.Baloo, body });
    assert.equal((await patch(1, { name: 'Août', date: '2027-09-02', amount: null })).status, 200);
    assert.deepEqual(drive('2026-2027', 'MEUTE FLEUR ROUGE'), []);
    assert.deepEqual(drive('2027-2028', 'MEUTE FLEUR ROUGE'), ['2027-09-01 Septembre.jpg', '2027-09-02 Août.jpg']);

    // Where the app put a receipt before it kept them by year, or where someone moved it.
    google.files.get(google.idOf('2027-09-01 Septembre.jpg')).parents = [root];
    await patch(2, { name: 'Septembre', date: '2027-09-01', amount: 1500 });
    assert.deepEqual(drive('2027-2028', 'MEUTE FLEUR ROUGE'), ['2027-09-01 Septembre 15,00.jpg', '2027-09-02 Août.jpg']);
    assert.deepEqual(drive(), ['2026-2027/', '2027-2028/']);
  });

  test('what is neither a JPEG nor a PDF, or is too large, is refused and nothing goes to the Drive', async () => {
    const { google, add, root } = await start();
    const text = await add('Baloo', Buffer.from('PK notes.docx'));
    assert.deepEqual([text.status, text.data.field], [400, 'file']);
    const large = await add('Baloo', Buffer.concat([photo(), Buffer.alloc(8 * 1024 * 1024)]));
    assert.deepEqual([large.status, large.data.error], [413, 'too_large']);
    assert.deepEqual(google.listed('unite@gmail.com', root), []);
  });

  test('without a Drive linked, the list says so and no receipt is added', async () => {
    const { add, list } = await start({ linked: false });
    assert.equal((await list('Baloo')).data.driveLinked, false);
    const refused = await add('Baloo', photo());
    assert.deepEqual([refused.status, refused.data.error], [409, 'drive_not_linked']);
    assert.deepEqual((await list('Baloo')).data.receipts, []);
  });

  test('once the account took its grant back, or the app’s folder is gone from the Drive, adding says so', async () => {
    const { google, add, root } = await start();
    google.files.delete(root);
    const gone = await add('Baloo', photo());
    assert.deepEqual([gone.status, gone.data.error], [409, 'drive_folder_gone']);

    const other = await start();
    other.google.revoked.push('lasting-1');
    const lost = await other.add('Baloo', photo());
    assert.deepEqual([lost.status, lost.data.error], [409, 'drive_access_lost']);
  });

  test('a photo someone removed from the Drive is told gone; its receipt can still be completed and deleted', async () => {
    const { google, add, file, call, tokens } = await start();
    await add('Baloo', photo());
    google.files.delete(google.idOf('sans date ticket.jpg'));
    const shown = await file('Baloo', 1);
    assert.equal(shown.status, 404);
    assert.equal(JSON.parse(shown.bytes).error, 'receipt_file_gone');
    assert.equal((await call('/api/compta/receipts/1', { method: 'PATCH', token: tokens.Baloo, body: { name: 'Colruyt', date: null, amount: null } })).status, 200);
    assert.equal((await call('/api/compta/receipts/1', { method: 'DELETE', token: tokens.Baloo })).status, 200);
  });

  test('what the treasurer’s device read on a photo waits to be checked, with the other amounts the receipt may be of, until they save it', async () => {
    const { add, list, call, tokens } = await start();
    const read = { name: 'COLRUYT', date: '2026-11-03', amount: 4250, toReview: true, otherAmounts: [4520, 226] };
    const added = await add('Baloo', photo(), read);
    assert.equal(added.status, 201);
    assert.deepEqual([added.data.toReview, added.data.otherAmounts], [true, [4520, 226]]);
    assert.deepEqual((await list('Raksha')).data.receipts.map((r) => [r.name, r.toReview, r.otherAmounts]), [['COLRUYT', true, [4520, 226]]]);

    for (const [field, value] of [
      ['toReview', 1],
      ['toReview', undefined],
      ['otherAmounts', undefined],
      ['otherAmounts', '4520'],
      ['otherAmounts', [0]],
      ['otherAmounts', [45.2]],
      ['otherAmounts', [1, 2, 3, 4, 5, 6]],
    ]) {
      const refused = await add('Baloo', photo(), { ...read, [field]: value });
      assert.deepEqual([refused.status, refused.data.field], [400, field], `${field} ${JSON.stringify(value)}`);
    }

    const saved = await call('/api/compta/receipts/1', { method: 'PATCH', token: tokens.Baloo, body: { name: 'Colruyt', date: '2026-11-03', amount: 4520 } });
    assert.deepEqual([saved.data.amount, saved.data.toReview, saved.data.otherAmounts], [4520, false, []]);
    assert.equal((await list('Raksha')).data.receipts.length, 1);
  });

  test('a treasurer links a receipt to expenses of its section, several for one shared between activities, and unlinks one; an expense deleted leaves it', async () => {
    const { add, list, call, tokens, meute, yearId, sections, designate } = await start();
    await designate('eclaireurs', 'Kaa');
    const activity = async (who, sectionId, name) =>
      (await call(`/api/compta/sections/${sectionId}/activities`, { method: 'POST', token: tokens[who], body: { yearId, name } })).data.id;
    const enter = async (who, sectionId, activityId, kind, amount, description) =>
      (
        await call(`/api/compta/sections/${sectionId}/entries`, {
          method: 'POST',
          token: tokens[who],
          body: { kind, date: '2026-11-03', amount, activityId, categories: [{ categoryId: null, amount }], description, counterpartyId: null, repaidOn: null, bankAccountId: null },
        })
      ).data.id;
    const camp = await activity('Baloo', meute, 'Camp');
    const hike = await activity('Baloo', meute, 'Hike');
    const food = await enter('Baloo', meute, camp, 'expense', 3000, 'Courses du camp');
    const snacks = await enter('Baloo', meute, hike, 'expense', 1250, 'Collations du hike');
    const fees = await enter('Baloo', meute, camp, 'income', 4250, 'Participation');
    const troupe = await enter('Kaa', sections.eclaireurs, await activity('Kaa', sections.eclaireurs, 'Camp'), 'expense', 4250, 'Courses de la troupe');
    await add('Baloo', photo(), { name: 'Colruyt', date: '2026-11-03', amount: 4250 });

    const link = (who, entryId) => call('/api/compta/receipts/1/entries', { method: 'POST', token: tokens[who], body: { entryId } });
    const linked = async () => (await list('Raksha')).data.receipts[0].entries;
    const books = async () => (await call(`/api/compta/sections/${meute}/years/${yearId}/entries`, { token: tokens.Raksha })).data.entries;
    assert.equal((await link('Baloo', snacks)).status, 200);
    assert.equal((await link('Baloo', food)).status, 200);
    assert.equal((await link('Baloo', food)).status, 200);
    assert.deepEqual(await linked(), [
      { id: food, date: '2026-11-03', amount: 3000, description: 'Courses du camp' },
      { id: snacks, date: '2026-11-03', amount: 1250, description: 'Collations du hike' },
    ]);
    assert.deepEqual((await books()).map((e) => [e.description, e.receipts]), [
      ['Participation', 0],
      ['Collations du hike', 1],
      ['Courses du camp', 1],
    ]);

    assert.equal((await link('Raksha', food)).status, 403);
    for (const other of [fees, troupe, 999]) {
      const refused = await link('Baloo', other);
      assert.deepEqual([refused.status, refused.data.field], [400, 'entryId'], String(other));
    }

    const unlink = (who, entryId) => call(`/api/compta/receipts/1/entries/${entryId}`, { method: 'DELETE', token: tokens[who] });
    assert.equal((await unlink('Raksha', snacks)).status, 403);
    assert.equal((await unlink('Baloo', snacks)).status, 200);
    assert.deepEqual((await linked()).map((e) => e.id), [food]);

    assert.equal((await call(`/api/compta/entries/${food}`, { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.deepEqual(await linked(), []);
    await link('Baloo', snacks);
    assert.equal((await call('/api/compta/receipts/1', { method: 'DELETE', token: tokens.Baloo })).status, 200);
    assert.deepEqual((await books()).map((e) => [e.description, e.receipts]), [['Participation', 0], ['Collations du hike', 0]]);
  });

  test('an expense entered from a receipt is linked to it at once; an income, or an expense of another section, is not entered from it', async () => {
    const { add, list, call, tokens, meute, yearId, sections, designate } = await start();
    await designate('eclaireurs', 'Kaa');
    const activity = async (who, sectionId) =>
      (await call(`/api/compta/sections/${sectionId}/activities`, { method: 'POST', token: tokens[who], body: { yearId, name: 'Camp' } })).data.id;
    const enter = (who, sectionId, activityId, kind, receiptId) =>
      call(`/api/compta/sections/${sectionId}/entries`, {
        method: 'POST',
        token: tokens[who],
        body: {
          kind,
          date: '2026-11-03',
          amount: 4250,
          activityId,
          categories: [{ categoryId: null, amount: 4250 }],
          description: 'Colruyt',
          counterpartyId: null,
          repaidOn: null,
          bankAccountId: null,
          receiptId,
        },
      });
    const camp = await activity('Baloo', meute);
    const troupeCamp = await activity('Kaa', sections.eclaireurs);
    await add('Baloo', photo(), { name: 'Colruyt', date: '2026-11-03', amount: 4250 });

    const entered = await enter('Baloo', meute, camp, 'expense', 1);
    assert.equal(entered.status, 201);
    assert.equal(entered.data.receipts, 1);
    assert.deepEqual((await list('Baloo')).data.receipts[0].entries, [{ id: entered.data.id, date: '2026-11-03', amount: 4250, description: 'Colruyt' }]);

    for (const [who, sectionId, activityId, kind, receiptId] of [
      ['Baloo', meute, camp, 'income', 1],
      ['Kaa', sections.eclaireurs, troupeCamp, 'expense', 1],
      ['Baloo', meute, camp, 'expense', 999],
      ['Baloo', meute, camp, 'expense', '1'],
    ]) {
      const refused = await enter(who, sectionId, activityId, kind, receiptId);
      assert.deepEqual([refused.status, refused.data.field], [400, 'receiptId'], `${kind} ${receiptId}`);
      const books = await call(`/api/compta/sections/${sectionId}/years/${yearId}/entries`, { token: tokens[who] });
      assert.equal(books.data.entries.length, sectionId === meute ? 1 : 0);
    }
  });

  // The meute's books, with the supplier Decathlon among the creditors and a bank account.
  async function withSupplier() {
    const s = await start();
    const { call, tokens, meute, yearId, designate } = s;
    await designate('staff', 'Hathi');
    const camp = (await call(`/api/compta/sections/${meute}/activities`, { method: 'POST', token: tokens.Baloo, body: { yearId, name: 'Camp' } })).data.id;
    const account = (
      await call(`/api/compta/sections/${meute}/bank-accounts`, {
        method: 'POST',
        token: tokens.Hathi,
        body: { name: 'Compte courant', holder: 'Meute Fleur Rouge', iban: 'BE68 5390 0754 7034', openingBalance: 50000 },
      })
    ).data.id;
    const supplier = (
      await call('/api/compta/counterparties', { method: 'POST', token: tokens.Baloo, body: { kind: 'expense', personId: null, name: 'Decathlon', email: 'factures@decathlon.example', iban: null } })
    ).data.id;
    // As the app sends it.
    const invoice = {
      kind: 'expense',
      date: '2026-10-05',
      amount: 12990,
      activityId: camp,
      categories: [{ categoryId: null, amount: 12990 }],
      description: 'Tentes',
      counterpartyId: supplier,
      dueOn: '2026-11-04',
      repaidOn: null,
      bankAccountId: account,
    };
    const enter = (body) => call(`/api/compta/sections/${meute}/entries`, { method: 'POST', token: tokens.Baloo, body });
    const books = async (who = 'Raksha') => (await call(`/api/compta/sections/${meute}/years/${yearId}/entries`, { token: tokens[who] })).data;
    return { ...s, camp, account, supplier, invoice, enter, books };
  }

  test('an invoice is an expense of its activity from the day it is entered, with its due date and its pages; it leaves the account the day it is paid only', async () => {
    const { add, call, tokens, meute, invoice, enter, books, compta, account } = await withSupplier();
    await add('Baloo', Buffer.from('%PDF-1.7 deux pages'), { name: 'Decathlon', date: '2026-10-05', amount: 12990 });
    const made = await enter({ ...invoice, receiptId: 1 });
    assert.equal(made.status, 201);
    const held = (b) => b.balances.find((x) => x.bankAccountId === account).amount;

    let seen = await books();
    assert.deepEqual(
      seen.entries.map((e) => [e.description, e.counterpartyName, e.dueOn, e.repaidOn, e.receiptIds]),
      [['Tentes', 'Decathlon', '2026-11-04', null, [1]]],
    );
    assert.equal(held(seen), 50000);
    assert.equal((await compta('Baloo')).sections.find((s) => s.id === meute).totals[0].expenses, 12990);

    await call(`/api/compta/entries/${made.data.id}/repaid`, { method: 'PATCH', token: tokens.Baloo, body: { repaidOn: '2026-11-02' } });
    seen = await books();
    assert.deepEqual([seen.entries[0].dueOn, seen.entries[0].repaidOn], ['2026-11-04', '2026-11-02']);
    assert.equal(held(seen), 50000 - 12990);
  });

  test('an invoice has a supplier and a valid due date, and is no income; changed by an app installed before the invoices, it keeps its due date', async () => {
    const { call, tokens, invoice, enter, books } = await withSupplier();
    for (const refused of [{ dueOn: '2026-02-30' }, { counterpartyId: null }, { kind: 'income', counterpartyId: null }]) {
      const { status, data } = await enter({ ...invoice, ...refused });
      assert.deepEqual([status, data.field], [400, 'dueOn'], JSON.stringify(refused));
    }
    const { id } = (await enter(invoice)).data;
    const { kind, ...fields } = invoice;
    const patch = (body) => call(`/api/compta/entries/${id}`, { method: 'PATCH', token: tokens.Baloo, body });
    assert.equal((await patch({ ...fields, dueOn: '2026-11-30' })).data.dueOn, '2026-11-30');
    const { dueOn, ...before } = fields;
    assert.equal((await patch({ ...before, description: 'Deux tentes' })).status, 200);
    assert.deepEqual((await books()).entries.map((e) => [e.description, e.dueOn]), [['Deux tentes', '2026-11-30']]);
    const without = await patch({ ...before, counterpartyId: null });
    assert.deepEqual([without.status, without.data.field], [400, 'counterpartyId']);
  });

  test('the récapitulatif of a supplier tells the invoices the section still has to pay them, not advances', async () => {
    const { call, tokens, meute, yearId, supplier, invoice, enter } = await withSupplier();
    await enter(invoice);
    const read = async () => (await call(`/api/compta/sections/${meute}/years/${yearId}/counterparties/${supplier}/reminder`, { token: tokens.Baloo })).data.preview;
    const { subject, text } = await read();
    assert.equal(subject, 'Paiement : Decathlon (MEUTE FLEUR ROUGE)');
    assert.match(text, /MEUTE FLEUR ROUGE doit encore payer ces factures de Decathlon \(année scoute 2026-2027\) :\n\n- 05\/10\/2026 · Camp · Tentes : 129,90/);
    assert.match(text, /Pour recevoir ce paiement, répondez/);

    const { dueOn, ...advanced } = invoice;
    await enter({ ...advanced, description: 'Gourdes' });
    assert.match((await read()).text, /doit encore régler ces dépenses, avancées ou facturées par Decathlon/);
  });

  test('while there are receipts, no other account’s Drive is linked, and their section is not deleted', async () => {
    const google = fakeGoogle({
      'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
      'code-2': { email: 'autre@gmail.com', refreshToken: 'lasting-2' },
      'code-3': { email: 'unite@gmail.com' },
    });
    const { call, admin, sections, designate, tokens } = await startUnit(servers, googleConfig(google));
    const link = (code) => call('/api/admin/drive', { method: 'POST', token: admin, body: { code } });
    await link('code-1');
    await designate('louveteaux', 'Baloo');
    await call(`/api/compta/sections/${sections.louveteaux}/receipts`, {
      method: 'POST',
      token: tokens.Baloo,
      body: { file: photo().toString('base64'), name: null, date: null, amount: null, toReview: false, otherAmounts: [] },
    });
    const other = await link('code-2');
    assert.deepEqual([other.status, other.data.error], [409, 'drive_in_use']);
    assert.equal((await link('code-3')).status, 200);
    assert.deepEqual(google.revoked, []);
    const removed = await call(`/api/admin/sections/${sections.louveteaux}`, { method: 'DELETE', token: admin });
    assert.deepEqual([removed.status, removed.data.error], [409, 'section_has_receipts']);
  });
});
