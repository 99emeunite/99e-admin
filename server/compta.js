import { HttpError, int, str } from './http.js';
import { BRANCHES, sectionJson } from './admin.js';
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
    bankAccounts: led.some((l) => l.branch === 'staff' && l.treasurer),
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

export function addComptaRoutes(r, db) {
  const admin = { auth: 'admin' };
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);

  r.add('GET', '/api/compta', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    const accounts = db.prepare('SELECT id, name, iban FROM bank_accounts WHERE section_id = ? ORDER BY name COLLATE NOCASE, id');
    return {
      sections: db
        .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
        .all()
        .filter((s) => rights.reads(s.id))
        .sort((a, b) => BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch))
        .map((s) => ({ ...sectionJson(s), canWrite: rights.writes(s.id), bankAccounts: accounts.all(s.id).map(bankAccountJson) })),
      canEditBankAccounts: rights.bankAccounts,
    };
  });

  const keepsBankAccounts = (ctx) => {
    if (!comptaRights(db, ctx.user.id).bankAccounts) throw new HttpError(403, 'forbidden');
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
    keepsBankAccounts(ctx);
    const sectionId = readId(ctx);
    if (!db.prepare('SELECT 1 FROM sections WHERE id = ?').get(sectionId)) throw new HttpError(404, 'not_found');
    const { name, iban } = readBankAccount(ctx.body);
    const row = db
      .prepare('INSERT INTO bank_accounts (section_id, name, iban, created_at) VALUES (?, ?, ?, ?) RETURNING id, name, iban')
      .get(sectionId, name, iban, Date.now());
    return { status: 201, body: bankAccountJson(row) };
  });
  r.add('PATCH', '/api/compta/bank-accounts/:id', (ctx) => {
    keepsBankAccounts(ctx);
    const id = readId(ctx);
    const { name, iban } = readBankAccount(ctx.body, id);
    const row = db.prepare('UPDATE bank_accounts SET name = ?, iban = ? WHERE id = ? RETURNING id, name, iban').get(name, iban, id);
    if (!row) throw new HttpError(404, 'not_found');
    return bankAccountJson(row);
  });
  r.add('DELETE', '/api/compta/bank-accounts/:id', (ctx) => {
    keepsBankAccounts(ctx);
    if (!db.prepare('DELETE FROM bank_accounts WHERE id = ?').run(readId(ctx)).changes) throw new HttpError(404, 'not_found');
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
