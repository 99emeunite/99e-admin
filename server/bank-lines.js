import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { MOVES, bankAccountJson, comptaRights, isAmount, isDate } from './compta.js';
import { tellRepaid } from './debts.js';
import { plain } from './desk.js';

const MAX_LINES = 5000;
// A card payment reaches the account a few days after the day a treasurer reads on its receipt.
const DAYS_APART = 10;
// The operations of the days around a scout year are offered too, for the same reason.
const DAYS_AROUND_YEAR = 31;

const DAY = 24 * 60 * 60 * 1000;
const daysBetween = (a, b) => Math.abs(Date.parse(a) - Date.parse(b)) / DAY;
const daysAfter = (date, n) => new Date(Date.parse(date) + n * DAY).toISOString().slice(0, 10);

/** The words of [texts] that tell something, without accents, as a bank writes them. */
const wordsOf = (...texts) => new Set(plain(texts.filter(Boolean).join(' ')).split(/[^a-z0-9]+/).filter((w) => w.length > 2));

/**
 * The operations that most likely are each of [lines], for a treasurer to confirm; a line for which
 * two are as likely has none. An operation already on the account is one of the same amount a few
 * days apart; an entry still to pay, whose account and day nobody knows yet, is one whose
 * counterparty the line names in full or whose IBAN it has. All someone owes and is owed for a year
 * may be paid at once, as their reminder asks (reminder.js).
 */
function suggest(lines, operations) {
  const outstanding = operations.filter((o) => o.outstanding);
  const settledAtOnce = [...Map.groupBy(outstanding, (o) => `${o.yearId} ${o.personId ?? plain(o.counterpartyName)}`).values()].filter((g) => g.length > 1);
  const candidates = [...operations.map((o) => [o]), ...settledAtOnce].map((group) => ({
    group,
    amount: group.reduce((sum, o) => sum + o.amount, 0),
    names: group[0].outstanding ? [...wordsOf(group[0].counterpartyName)] : [],
    words: wordsOf(...group.flatMap((o) => [o.counterpartyName, o.description])),
  }));
  const likely = lines
    .map((line) => {
      const said = wordsOf(line.counterparty_name, line.communication);
      const ranked = candidates
        .filter(({ group: [first, ...others], amount, names }) => {
          if (amount !== line.amount) return false;
          if (!first.outstanding) return daysBetween(first.date, line.date) <= DAYS_APART;
          const sameIban = [first, ...others].some((o) => o.iban !== null && o.iban === line.counterparty_iban);
          return sameIban || (names.length > 0 && names.every((w) => said.has(w)));
        })
        .map((c) => ({
          line,
          group: c.group,
          common: [...c.words].filter((w) => said.has(w)).length,
          days: c.group[0].outstanding ? 0 : daysBetween(c.group[0].date, line.date),
        }))
        .sort(byLikelihood);
      return ranked.length > 1 && byLikelihood(ranked[0], ranked[1]) === 0 ? undefined : ranked[0];
    })
    .filter(Boolean)
    .sort((a, b) => byLikelihood(a, b) || a.line.date.localeCompare(b.line.date) || a.line.id - b.line.id);
  const suggested = new Map();
  const taken = new Set();
  for (const { line, group } of likely) {
    if (group.some((o) => taken.has(o))) continue;
    for (const o of group) taken.add(o);
    suggested.set(line.id, group);
  }
  return suggested;
}
const byLikelihood = (a, b) => b.common - a.common || a.days - b.days;

const keyOf = (o) => (o.entry_id !== null ? `entry ${o.entry_id}` : `transfer ${o.transfer_id}`);

/**
 * The statements of a section's bank accounts, which its treasurers match with its books and the unit
 * staff's read; no one else, since they name who pays it, and from which account.
 */
export function addBankLineRoutes(r, db, notifications) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const accountOf = (ctx) => {
    const account = db.prepare('SELECT * FROM bank_accounts WHERE id = ?').get(readId(ctx));
    if (!account) throw new HttpError(404, 'not_found');
    return { account, rights: comptaRights(db, ctx.user.id) };
  };
  const readableAccount = (ctx) => {
    const { account, rights } = accountOf(ctx);
    if (!rights.writes(account.section_id) && !rights.unitTreasurer) throw new HttpError(403, 'forbidden');
    return account;
  };
  const writableAccount = (ctx) => {
    const { account, rights } = accountOf(ctx);
    if (!rights.writes(account.section_id)) throw new HttpError(403, 'forbidden');
    return account;
  };

  // What moved the account's money, and the section's entries still to pay, which may be paid
  // through it: each with the line of the account it is matched with.
  const operationsOf = (account) => {
    const matched = db
      .prepare('SELECT o.line_id, o.entry_id, o.transfer_id FROM bank_line_operations o JOIN bank_lines l ON l.id = o.line_id WHERE l.bank_account_id = ?')
      .all(account.id);
    const lineOf = new Map(matched.map((o) => [keyOf(o), o.line_id]));
    return db
      .prepare(
        `WITH moved AS (
           SELECT entry_id, transfer_id, amount, day, 0 AS outstanding FROM (${MOVES}) WHERE section_id = :section AND account_id = :account
           UNION ALL SELECT id, NULL, CASE kind WHEN 'income' THEN amount ELSE -amount END, COALESCE(due_on, date), 1
           FROM entries WHERE section_id = :section AND counterparty_id IS NOT NULL AND repaid_on IS NULL
         )
         SELECT m.*, COALESCE(e.description, t.description) AS description, c.name AS counterparty_name, c.person_id, c.iban,
                a.name AS activity, a.scout_year_id, t.from_account_id, t.to_account_id
         FROM moved m LEFT JOIN entries e ON e.id = m.entry_id LEFT JOIN activities a ON a.id = e.activity_id
         LEFT JOIN counterparties c ON c.id = e.counterparty_id LEFT JOIN transfers t ON t.id = m.transfer_id
         ORDER BY m.day DESC, m.entry_id DESC, m.transfer_id DESC`,
      )
      .all({ section: account.section_id, account: account.id })
      .map((o) => ({
        entryId: o.entry_id,
        transferId: o.transfer_id,
        amount: o.amount,
        date: o.day,
        outstanding: o.outstanding === 1,
        description: o.description,
        counterpartyName: o.counterparty_name,
        personId: o.person_id,
        iban: o.iban,
        activity: o.activity,
        yearId: o.scout_year_id,
        fromAccountId: o.from_account_id,
        toAccountId: o.to_account_id,
        // Noted unpaid since, an entry no longer explains the line it was matched with.
        lineId: o.outstanding ? null : (lineOf.get(keyOf(o)) ?? null),
      }));
  };
  const operationJson = ({ personId, iban, yearId, lineId, ...o }) => o;

  r.add('GET', '/api/compta/bank-accounts/:id/years/:yearId/lines', (ctx) => {
    const account = readableAccount(ctx);
    const year = db.prepare('SELECT start_year FROM scout_years WHERE id = ?').get(readId(ctx, 'yearId'));
    if (!year) throw new HttpError(404, 'not_found');
    const from = `${year.start_year}-09-01`;
    const to = `${year.start_year + 1}-08-31`;
    const lines = db.prepare('SELECT * FROM bank_lines WHERE bank_account_id = ? AND date BETWEEN ? AND ? ORDER BY date DESC, id').all(account.id, from, to);
    const operations = operationsOf(account);
    const matched = Map.groupBy(operations.filter((o) => o.lineId !== null), (o) => o.lineId);
    const free = operations.filter(
      (o) => o.lineId === null && (o.outstanding || (o.date >= daysAfter(from, -DAYS_AROUND_YEAR) && o.date <= daysAfter(to, DAYS_AROUND_YEAR))),
    );
    const suggested = suggest(lines.filter((l) => !l.ignored && !matched.has(l.id)), free);
    return {
      account: bankAccountJson(account),
      lines: lines.map((l) => ({
        id: l.id,
        date: l.date,
        amount: l.amount,
        label: l.label,
        counterpartyName: l.counterparty_name,
        counterpartyIban: l.counterparty_iban,
        communication: l.communication,
        ignored: l.ignored === 1,
        operations: (matched.get(l.id) ?? []).map(operationJson),
        suggested: (suggested.get(l.id) ?? []).map(operationJson),
      })),
      operations: free.map(operationJson),
    };
  });

  const optional = (v, max, field) => (v === null ? null : str(v, { min: 1, max, field }));
  const readLine = (l) => {
    if (!isDate(l?.date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (!Number.isInteger(l.amount) || !isAmount(Math.abs(l.amount))) throw new HttpError(400, 'invalid', { field: 'amount' });
    return {
      reference: str(l.reference, { min: 1, max: 100, field: 'reference' }),
      date: l.date,
      amount: l.amount,
      label: str(l.label, { min: 1, max: 200, field: 'label' }),
      counterpartyName: optional(l.counterpartyName, 200, 'counterpartyName'),
      counterpartyIban: optional(l.counterpartyIban, 50, 'counterpartyIban'),
      communication: optional(l.communication, 1000, 'communication'),
    };
  };
  r.add('POST', '/api/compta/bank-accounts/:id/lines', (ctx) => {
    const account = writableAccount(ctx);
    const { iban, lines } = ctx.body;
    if (!Array.isArray(lines) || lines.length === 0 || lines.length > MAX_LINES) throw new HttpError(400, 'invalid', { field: 'lines' });
    const read = lines.map(readLine);
    if (iban !== account.iban) throw new HttpError(409, 'statement_other_account');
    const added = tx(db, () => {
      const insert = db.prepare(
        `INSERT INTO bank_lines (bank_account_id, reference, date, amount, label, counterparty_name, counterparty_iban, communication, created_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`,
      );
      const now = Date.now();
      return read.reduce(
        (n, l) => n + insert.run(account.id, l.reference, l.date, l.amount, l.label, l.counterpartyName, l.counterpartyIban, l.communication, now).changes,
        0,
      );
    });
    return { status: 201, body: { added, known: read.length - added } };
  });

  // What each line is, in place of what it was matched with: operations of the books, some still to
  // pay, which are then paid that day through the account, or nothing the books should know of.
  /** The ids of the entries it settles. */
  const matchOne = (account, match) => {
    const { lineId, entryIds, transferIds, ignored } = match ?? {};
    const line = Number.isInteger(lineId) && db.prepare('SELECT id, date FROM bank_lines WHERE id = ? AND bank_account_id = ?').get(lineId, account.id);
    if (!line) throw new HttpError(400, 'invalid', { field: 'lineId' });
    const areIds = (ids) => Array.isArray(ids) && ids.every(Number.isInteger) && new Set(ids).size === ids.length;
    if (!areIds(entryIds)) throw new HttpError(400, 'invalid', { field: 'entryIds' });
    if (!areIds(transferIds)) throw new HttpError(400, 'invalid', { field: 'transferIds' });
    if (typeof ignored !== 'boolean' || (ignored && entryIds.length + transferIds.length > 0)) throw new HttpError(400, 'invalid', { field: 'ignored' });

    const before = db.prepare('DELETE FROM bank_line_operations WHERE line_id = ? RETURNING entry_id, settled').all(line.id);
    const settledBefore = new Set(before.filter((o) => o.settled).map((o) => o.entry_id));
    // Unless a treasurer has changed since how it was paid.
    const takeBack = db.prepare('UPDATE entries SET repaid_on = NULL WHERE id = ? AND repaid_on = ? AND bank_account_id = ?');
    for (const id of settledBefore) if (!entryIds.includes(id)) takeBack.run(id, line.date, account.id);
    db.prepare('UPDATE bank_lines SET ignored = ? WHERE id = ?').run(ignored ? 1 : 0, line.id);

    const operations = new Map(operationsOf(account).map((o) => [keyOf({ entry_id: o.entryId, transfer_id: o.transferId }), o]));
    const settled = [];
    const link = db.prepare('INSERT INTO bank_line_operations (line_id, entry_id, transfer_id, settled) VALUES (?, ?, ?, ?)');
    for (const [field, entryId, transferId] of [...entryIds.map((id) => ['entryIds', id, null]), ...transferIds.map((id) => ['transferIds', null, id])]) {
      const operation = operations.get(keyOf({ entry_id: entryId, transfer_id: transferId }));
      if (!operation) throw new HttpError(400, 'invalid', { field });
      if (operation.lineId !== null) throw new HttpError(409, 'operation_matched');
      if (operation.outstanding) {
        // Once paid and matched with another line of the account, then noted unpaid.
        db.prepare('DELETE FROM bank_line_operations WHERE entry_id = ? AND line_id IN (SELECT id FROM bank_lines WHERE bank_account_id = ?)').run(entryId, account.id);
        db.prepare('UPDATE entries SET repaid_on = ?, bank_account_id = ? WHERE id = ?').run(line.date, account.id, entryId);
        // Settled by this line already, it was only taken back above to be settled again.
        settled.push(entryId);
      }
      link.run(line.id, entryId, transferId, operation.outstanding || settledBefore.has(entryId) ? 1 : 0);
    }
    return settled;
  };
  r.add('POST', '/api/compta/bank-accounts/:id/matches', (ctx) => {
    const account = writableAccount(ctx);
    const { matches } = ctx.body;
    if (!Array.isArray(matches) || matches.length === 0 || matches.length > MAX_LINES) throw new HttpError(400, 'invalid', { field: 'matches' });
    const settled = tx(db, () => matches.flatMap((m) => matchOne(account, m)));
    tellRepaid(db, notifications, settled, ctx.user.id);
    return { ok: true };
  });
}
