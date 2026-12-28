import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit } from './unit.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const IBAN = 'BE68539007547034';
// As the app sends what it read on a file of Argenta.
const line = (reference, date, amount, cells = {}) => ({
  reference,
  date,
  amount,
  label: amount < 0 ? 'Paiement Bancontact' : 'Virement entrant',
  counterpartyName: null,
  counterpartyIban: null,
  communication: null,
  ...cells,
});

/** The meute with a current and a camp account, Baloo its treasurer, and what its tests do as him unless told. */
async function withAccounts() {
  const s = await startUnit(servers);
  await s.designate('louveteaux', 'Baloo');
  await s.designate('staff', 'Hathi');
  const section = `/api/compta/sections/${s.sections.louveteaux}`;
  const send = (method, path, body, who = 'Baloo') => s.call(path, { method, token: s.tokens[who], body });
  const account = async (name, iban) => (await send('POST', `${section}/bank-accounts`, { name, holder: 'Meute', iban, openingBalance: 0 }, 'Hathi')).data;
  const current = await account('Compte courant', IBAN);
  const camp = await account('Compte camp', 'BE71096123456769');
  const { data: activity } = await send('POST', `${section}/activities`, { yearId: s.year.id, name: 'Camp' });
  const enter = async (kind, date, amount, description, cells = {}) =>
    (
      await send('POST', `${section}/entries`, {
        kind,
        date,
        amount,
        activityId: activity.id,
        categories: [{ categoryId: null, amount }],
        description,
        counterpartyId: null,
        repaidOn: null,
        bankAccountId: current.id,
        ...cells,
      })
    ).data;
  const party = async (kind, name, cells = {}) =>
    (await send('POST', '/api/compta/counterparties', { kind, personId: null, name, email: null, iban: null, ...cells })).data;
  const importLines = (lines, { to = current, who } = {}) => send('POST', `/api/compta/bank-accounts/${to.id}/lines`, { iban: to.iban, lines }, who);
  const page = async (of = current, who = 'Baloo', yearId = s.year.id) =>
    (await s.call(`/api/compta/bank-accounts/${of.id}/years/${yearId}/lines`, { token: s.tokens[who] })).data;
  const match = (matches, of = current, who) =>
    send('POST', `/api/compta/bank-accounts/${of.id}/matches`, { matches: matches.map((m) => ({ entryIds: [], transferIds: [], ignored: false, ...m })) }, who);
  const books = async () => (await s.call(`${section}/years/${s.year.id}/entries`, { token: s.tokens.Baloo })).data;
  return { ...s, section, send, current, camp, activity, enter, party, importLines, page, match, books };
}
const said = (l) => l.suggested.map((o) => o.description);

describe('Compta: the statements of a bank account', () => {
  test('a section’s treasurer imports a statement; imported again with later lines, only those are added', async () => {
    const { importLines, page, current } = await withAccounts();
    const first = [
      line('C6H13AG0AT00021B', '2026-10-05', -8700, { counterpartyName: 'COLRUYT' }),
      line('C6H11PGFSK6A4B6U', '2026-10-03', 5000, { counterpartyName: 'Jean Jungle', counterpartyIban: 'BE71096123456769', communication: 'Camp' }),
    ];
    const made = await importLines(first);
    assert.deepEqual([made.status, made.data], [201, { added: 2, known: 0 }]);
    assert.deepEqual((await importLines([line('C6H14AG0AT0003XX', '2026-10-06', -100), ...first])).data, { added: 1, known: 2 });

    const { account, lines } = await page();
    assert.equal(account.iban, current.iban);
    assert.deepEqual(lines.map((l) => [l.date, l.amount]), [['2026-10-06', -100], ['2026-10-05', -8700], ['2026-10-03', 5000]]);
    const { id, ...last } = lines[2];
    assert.deepEqual(last, {
      date: '2026-10-03',
      amount: 5000,
      label: 'Virement entrant',
      counterpartyName: 'Jean Jungle',
      counterpartyIban: 'BE71096123456769',
      communication: 'Camp',
      ignored: false,
      operations: [],
      suggested: [],
    });
  });

  test('each scout year has the lines of its days', async () => {
    const { importLines, page, call, admin } = await withAccounts();
    const { data: before } = await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2025 } });
    await importLines([line('A', '2026-09-01', 100), line('B', '2026-08-31', 200)]);
    assert.deepEqual((await page()).lines.map((l) => l.amount), [100]);
    assert.deepEqual((await page(undefined, 'Baloo', before.id)).lines.map((l) => l.amount), [200]);
  });

  test('only the section’s treasurers import and match its statements, and the unit staff’s read them too: neither its animateurs, nor the rest of the unit staff, nor another section’s do', async () => {
    const { importLines, match, call, tokens, current, year, page, designate } = await withAccounts();
    await designate('eclaireurs', 'Kaa');
    await importLines([line('A', '2026-10-05', 100)]);
    const [{ id: lineId }] = (await page()).lines;
    for (const who of ['Raksha', 'Hathi', 'Bagheera', 'Kaa']) {
      assert.equal((await call(`/api/compta/bank-accounts/${current.id}/years/${year.id}/lines`, { token: tokens[who] })).status, who === 'Hathi' ? 200 : 403, who);
      assert.equal((await importLines([line('B', '2026-10-05', 100)], { who })).status, 403, who);
      assert.equal((await match([{ lineId, ignored: true }], current, who)).status, 403, who);
    }
  });

  test('the statement of another account is refused, and so is a line without a real day or amount: nothing is imported', async () => {
    const { importLines, page, send, current } = await withAccounts();
    const other = await send('POST', `/api/compta/bank-accounts/${current.id}/lines`, { iban: 'BE71096123456769', lines: [line('A', '2026-10-05', 100)] });
    assert.deepEqual([other.status, other.data], [409, { error: 'statement_other_account' }]);
    for (const [field, value] of [['date', '2026-02-30'], ['amount', 0], ['amount', 1.5], ['reference', ''], ['label', null]]) {
      const refused = await importLines([line('A', '2026-10-05', 100), { ...line('B', '2026-10-05', 100), [field]: value }]);
      assert.deepEqual(refused.data, { error: 'invalid', field }, `${field} ${value}`);
    }
    assert.deepEqual((await page()).lines, []);
  });

  test('a bank account whose statements were imported is deleted with them, as long as no operation uses it', async () => {
    const { importLines, send, camp } = await withAccounts();
    await importLines([line('A', '2026-10-05', 100)], { to: camp });
    assert.equal((await send('DELETE', `/api/compta/bank-accounts/${camp.id}`, undefined, 'Hathi')).status, 200);
  });
});

describe('Compta: matching a statement with the books', () => {
  test('a line is offered the operation of its amount a few days apart, the one it names first, and none when two are as likely', async () => {
    const { enter, importLines, page } = await withAccounts();
    await enter('expense', '2026-10-03', 4250, 'Courses du samedi');
    await enter('expense', '2026-10-01', 1000, 'Bois Brico');
    await enter('expense', '2026-10-04', 1000, 'Timbres');
    await enter('expense', '2026-10-01', 700, 'Pain');
    await enter('expense', '2026-10-01', 700, 'Lait');
    await enter('expense', '2026-09-10', 300, 'Trop tôt');
    await enter('expense', '2026-10-05', 900, 'En espèces', { bankAccountId: null });
    await enter('income', '2026-10-05', 600, 'Une recette');
    await importLines([
      line('A', '2026-10-05', -4250),
      line('B', '2026-10-05', -1000, { counterpartyName: 'BRICO  EVERE' }),
      line('C', '2026-10-05', -700),
      line('D', '2026-10-05', -300),
      line('E', '2026-10-05', -900),
      line('F', '2026-10-05', -600),
    ]);
    assert.deepEqual((await page()).lines.map(said), [['Courses du samedi'], ['Bois Brico'], [], [], [], []]);
  });

  test('an operation is offered for one line only', async () => {
    const { enter, importLines, page } = await withAccounts();
    await enter('expense', '2026-10-03', 4250, 'Courses');
    await importLines([line('A', '2026-10-06', -4250), line('B', '2026-10-04', -4250)]);
    assert.deepEqual((await page()).lines.map((l) => [l.date, said(l)]), [['2026-10-06', []], ['2026-10-04', ['Courses']]]);
  });

  test('an income still due is offered for the line that names its debtor in full or comes from their account; matched, it is paid that day on that account, and unpaid again once the match is undone', async () => {
    const { enter, party, importLines, page, match, books, current } = await withAccounts();
    const mowgli = await party('income', 'Mowgli Jungle');
    const hermine = await party('expense', 'Hermine', { iban: 'BE62510007547061' });
    const due = { counterpartyId: mowgli.id, bankAccountId: null };
    const dues = await enter('income', '2026-09-20', 5000, 'Cotisation 2026-2027 - Mowgli Jungle', due);
    await enter('expense', '2026-09-20', 1250, 'Ficelle', { counterpartyId: hermine.id });
    await importLines([
      line('A', '2026-11-12', 5000, { counterpartyName: 'JEAN JUNGLE', communication: 'Cotisation 2026-2027 - Mowgli Jungle' }),
      line('B', '2026-11-11', 5000, { counterpartyName: 'JEAN JUNGLE', communication: 'scouts' }),
      line('C', '2026-11-10', -1250, { counterpartyName: 'MME ERMINE', counterpartyIban: 'BE62510007547061' }),
    ]);
    const [a, b, c] = (await page()).lines;
    assert.deepEqual([a, b, c].map(said), [['Cotisation 2026-2027 - Mowgli Jungle'], [], ['Ficelle']]);

    assert.equal((await match([{ lineId: a.id, entryIds: [dues.id] }])).status, 200);
    const paid = async () => (await books()).entries.filter((e) => e.id === dues.id).map((e) => [e.repaidOn, e.bankAccountId])[0];
    assert.deepEqual(await paid(), ['2026-11-12', current.id]);
    assert.deepEqual((await page()).lines[0].operations.map((o) => [o.entryId, o.amount, o.outstanding]), [[dues.id, 5000, false]]);

    await match([{ lineId: a.id }]);
    assert.equal((await paid())[0], null);
    assert.deepEqual((await page()).lines[0].operations, []);
  });

  test('an entry already paid stays so once its match is undone', async () => {
    const { enter, party, importLines, page, match, books } = await withAccounts();
    const mowgli = await party('income', 'Mowgli Jungle');
    const paid = await enter('income', '2026-09-20', 5000, 'Cotisation', { counterpartyId: mowgli.id, repaidOn: '2026-11-12' });
    await importLines([line('A', '2026-11-12', 5000)]);
    const [{ id: lineId }] = (await page()).lines;
    await match([{ lineId, entryIds: [paid.id] }]);
    await match([{ lineId }]);
    assert.equal((await books()).entries[0].repaidOn, '2026-11-12');
  });

  test('what someone owes the section and what it owes them, paid at once as their reminder asks, is offered together', async () => {
    const { enter, importLines, page, people, party } = await withAccounts();
    const personId = (await people('louveteaux')).find((p) => p.firstName === 'Raksha').id;
    const debtor = await party('income', 'Raksha Louve', { personId });
    const creditor = await party('expense', 'Raksha Louve', { personId });
    await enter('income', '2026-09-20', 5000, 'Cotisation', { counterpartyId: debtor.id });
    await enter('income', '2026-09-21', 2000, 'T-shirt', { counterpartyId: debtor.id });
    await enter('expense', '2026-09-22', 1500, 'Bricolage', { counterpartyId: creditor.id });
    await importLines([line('A', '2026-10-05', 5500, { counterpartyName: 'RAKSHA LOUVE' })]);
    assert.deepEqual((await page()).lines.map((l) => said(l).sort()), [['Bricolage', 'Cotisation', 'T-shirt']]);
  });

  test('a line is matched with several operations, and each operation with one line of the account', async () => {
    const { enter, importLines, page, match } = await withAccounts();
    const food = await enter('expense', '2026-10-05', 3000, 'Nourriture');
    const gas = await enter('expense', '2026-10-05', 1000, 'Gaz');
    await importLines([line('A', '2026-10-06', -4000), line('B', '2026-10-05', -1000)]);
    const [a, b] = (await page()).lines;
    await match([{ lineId: a.id, entryIds: [food.id, gas.id] }]);
    const { lines, operations } = await page();
    assert.deepEqual(lines.map((l) => l.operations.map((o) => o.amount).sort()), [[-1000, -3000], []]);
    assert.deepEqual(operations, [], 'none left to match');
    const again = await match([{ lineId: b.id, entryIds: [gas.id] }]);
    assert.deepEqual([again.status, again.data.error], [409, 'operation_matched']);
  });

  test('a transfer between two accounts is matched with a line of each; a deposit with one of its account', async () => {
    const { send, section, importLines, page, match, current, camp } = await withAccounts();
    const move = async (body) => (await send('POST', `${section}/transfers`, { date: '2026-10-05', description: null, ...body })).data;
    const between = await move({ amount: 20000, fromAccountId: current.id, toAccountId: camp.id });
    const deposit = await move({ amount: 8000, fromAccountId: null, toAccountId: current.id });
    await importLines([line('A', '2026-10-05', -20000), line('B', '2026-10-06', 8000)]);
    await importLines([line('A', '2026-10-05', 20000)], { to: camp });
    const matched = [];
    for (const account of [current, camp]) {
      const { lines } = await page(account);
      const all = lines.map((l) => ({ lineId: l.id, transferIds: l.suggested.map((o) => o.transferId) }));
      assert.equal((await match(all, account)).status, 200);
      matched.push((await page(account)).lines.map((l) => l.operations.map((o) => [o.transferId, o.amount])));
    }
    assert.deepEqual(matched, [[[[deposit.id, 8000]], [[between.id, -20000]]], [[[between.id, 20000]]]]);
  });

  test('an operation entered from a line is matched with it at once', async () => {
    const { enter, send, section, importLines, page, current } = await withAccounts();
    await importLines([line('A', '2026-10-06', -4000), line('B', '2026-10-05', 8000)]);
    const [a, b] = (await page()).lines;
    await enter('expense', '2026-10-06', 3000, 'Nourriture', { bankLineId: a.id });
    await enter('expense', '2026-10-06', 1000, 'Gaz', { bankLineId: a.id });
    const deposit = { date: '2026-10-05', amount: 8000, fromAccountId: null, toAccountId: current.id, description: null };
    await send('POST', `${section}/transfers`, { ...deposit, bankLineId: b.id });
    assert.deepEqual((await page()).lines.map((l) => l.operations.map((o) => o.amount)), [[-1000, -3000], [8000]]);
    assert.deepEqual((await send('POST', `${section}/transfers`, { ...deposit, bankLineId: 999 })).data, { error: 'invalid', field: 'bankLineId' });
  });

  test('an operation changed, moved to another account or deleted since says so on its line', async () => {
    const { enter, send, importLines, page, match, camp, activity } = await withAccounts();
    const e = await enter('expense', '2026-10-05', 4000, 'Courses');
    await importLines([line('A', '2026-10-05', -4000)]);
    await match([{ lineId: (await page()).lines[0].id, entryIds: [e.id] }]);
    const amounts = async () => (await page()).lines[0].operations.map((o) => o.amount);
    const change = (amount, bankAccountId) =>
      send('PATCH', `/api/compta/entries/${e.id}`, {
        date: '2026-10-05', amount, activityId: activity.id, categories: [{ categoryId: null, amount }], description: 'Courses', counterpartyId: null, repaidOn: null, bankAccountId,
      });
    await change(4500, e.bankAccountId);
    assert.deepEqual(await amounts(), [-4500]);
    await change(4000, camp.id);
    assert.deepEqual(await amounts(), []);
    await change(4000, e.bankAccountId);
    assert.deepEqual(await amounts(), [-4000]);
    await send('DELETE', `/api/compta/entries/${e.id}`);
    assert.deepEqual(await amounts(), []);
  });

  test('an entry noted unpaid since is offered again, and matched with another line leaves the first', async () => {
    const { enter, party, send, importLines, page, match } = await withAccounts();
    const mowgli = await party('income', 'Mowgli Jungle');
    const dues = await enter('income', '2026-09-20', 5000, 'Cotisation', { counterpartyId: mowgli.id });
    await importLines([line('A', '2026-10-06', 5000), line('B', '2026-10-05', 5000)]);
    const [a, b] = (await page()).lines;
    await match([{ lineId: a.id, entryIds: [dues.id] }]);
    await send('PATCH', `/api/compta/entries/${dues.id}/repaid`, { repaidOn: null });
    assert.equal((await match([{ lineId: b.id, entryIds: [dues.id] }])).status, 200);
    assert.deepEqual((await page()).lines.map((l) => l.operations.length), [0, 1]);
  });

  test('a line may stay out of the books, until a treasurer takes that back', async () => {
    const { enter, importLines, page, match } = await withAccounts();
    const e = await enter('expense', '2026-10-05', 4000, 'Courses');
    await importLines([line('A', '2026-10-05', -4000)]);
    const [{ id: lineId }] = (await page()).lines;
    await match([{ lineId, ignored: true }]);
    assert.deepEqual((await page()).lines.map((l) => [l.ignored, said(l)]), [[true, []]]);
    assert.deepEqual((await match([{ lineId, ignored: true, entryIds: [e.id] }])).data, { error: 'invalid', field: 'ignored' });
    await match([{ lineId }]);
    assert.deepEqual((await page()).lines.map((l) => [l.ignored, said(l)]), [[false, ['Courses']]]);
  });

  test('several lines are matched together: all of them or none', async () => {
    const { enter, importLines, page, match, camp } = await withAccounts();
    const e = await enter('expense', '2026-10-05', 4000, 'Courses');
    const elsewhere = await enter('expense', '2026-10-05', 1000, 'Au camp', { bankAccountId: camp.id });
    await importLines([line('A', '2026-10-06', -4000), line('B', '2026-10-05', -1000)]);
    const [a, b] = (await page()).lines;
    const refused = await match([{ lineId: a.id, entryIds: [e.id] }, { lineId: b.id, entryIds: [elsewhere.id] }]);
    assert.deepEqual(refused.data, { error: 'invalid', field: 'entryIds' });
    assert.deepEqual((await page()).lines.map((l) => l.operations.length), [0, 0]);
  });
});
