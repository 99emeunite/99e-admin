import { HttpError, int, str } from './http.js';
import { comptaRights, isAmount, isDate } from './compta.js';

// A photo as the app sends it, shrunk, is a few hundred kB, a PDF as it was received; the body
// carries it in base64.
const MAX_FILE = 8 * 1024 * 1024;
const BODY_LIMIT = 12 * 1024 * 1024;
const KINDS = [
  { type: 'image/jpeg', extension: 'jpg', starts: Buffer.from([0xff, 0xd8, 0xff]) },
  { type: 'application/pdf', extension: 'pdf', starts: Buffer.from('%PDF-') },
];
// As many as the app's reading of a photo offers (app/lib/core/extract.dart).
const MAX_OTHER_AMOUNTS = 5;

const receiptJson = (r) => ({
  id: r.id,
  sectionId: r.section_id,
  name: r.name,
  date: r.date,
  amount: r.amount,
  mediaType: r.media_type,
  toReview: r.to_review === 1,
  otherAmounts: JSON.parse(r.other_amounts),
  entries: JSON.parse(r.entries),
});

/** The first year of the scout year [date] is in, which starts on 1 September; null for null. */
const scoutYearOf = (date) => (date === null ? null : Number(date.slice(0, 4)) - (date.slice(5, 7) < '09' ? 1 : 0));

/** « 2026-11-03 Colruyt 42,50.jpg », as the Drive lists it: by date. */
function fileName({ name, date, amount }, mediaType) {
  const euros = amount === null ? null : `${Math.floor(amount / 100)},${String(amount % 100).padStart(2, '0')}`;
  // A slash would read as a folder in what is downloaded from the Drive.
  const place = (name ?? 'ticket').replace(/[/\\\u0000-\u001f]/g, ' ');
  const { extension } = KINDS.find((k) => k.type === mediaType);
  return `${[date ?? 'sans date', place, euros].filter((part) => part !== null).join(' ')}.${extension}`;
}

export function addReceiptRoutes(r, db, drive) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const receipts = (where, ...args) =>
    db
      .prepare(
        `SELECT id, section_id, name, date, amount, media_type, to_review, other_amounts, drive_file_id,
                (SELECT json_group_array(json_object('id', e.id, 'date', e.date, 'amount', e.amount, 'description', e.description) ORDER BY e.date, e.id)
                 FROM entry_receipts l JOIN entries e ON e.id = l.entry_id WHERE l.receipt_id = receipts.id) AS entries
         FROM receipts WHERE ${where} ORDER BY date IS NOT NULL, date DESC, id DESC`,
      )
      .all(...args);
  const readFields = (body) => {
    const { name, date, amount } = body;
    if (date !== null && !isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (amount !== null && !isAmount(amount)) throw new HttpError(400, 'invalid', { field: 'amount' });
    return { name: name === null ? null : str(name, { min: 1, max: 80, field: 'name' }), date, amount };
  };
  const receiptOf = (ctx, may) => {
    const [receipt] = receipts('id = ?', readId(ctx));
    if (!receipt) throw new HttpError(404, 'not_found');
    if (!comptaRights(db, ctx.user.id)[may](receipt.section_id)) throw new HttpError(403, 'forbidden');
    return receipt;
  };

  // A receipt without a date is of no year yet: every year lists it, first.
  r.add('GET', '/api/compta/sections/:id/years/:yearId/receipts', (ctx) => {
    const sectionId = readId(ctx);
    const year = db.prepare('SELECT start_year FROM scout_years WHERE id = ?').get(readId(ctx, 'yearId'));
    if (!year || !db.prepare('SELECT 1 FROM sections WHERE id = ?').get(sectionId)) throw new HttpError(404, 'not_found');
    const rights = comptaRights(db, ctx.user.id);
    if (!rights.reads(sectionId)) throw new HttpError(403, 'forbidden');
    return {
      canWrite: rights.writes(sectionId),
      driveLinked: !!drive.linked(),
      receipts: receipts(
        'section_id = ? AND (date IS NULL OR (date >= ? AND date < ?))',
        sectionId,
        `${year.start_year}-09-01`,
        `${year.start_year + 1}-09-01`,
      ).map(receiptJson),
    };
  });

  r.add(
    'POST',
    '/api/compta/sections/:id/receipts',
    async (ctx) => {
      const section = db.prepare('SELECT id, name FROM sections WHERE id = ?').get(readId(ctx));
      if (!section) throw new HttpError(404, 'not_found');
      if (!comptaRights(db, ctx.user.id).writes(section.id)) throw new HttpError(403, 'forbidden');
      const fields = readFields(ctx.body);
      const { toReview, otherAmounts } = ctx.body;
      if (typeof toReview !== 'boolean') throw new HttpError(400, 'invalid', { field: 'toReview' });
      if (!Array.isArray(otherAmounts) || otherAmounts.length > MAX_OTHER_AMOUNTS || !otherAmounts.every(isAmount)) {
        throw new HttpError(400, 'invalid', { field: 'otherAmounts' });
      }
      const bytes = typeof ctx.body.file === 'string' ? Buffer.from(ctx.body.file, 'base64') : Buffer.alloc(0);
      if (bytes.length > MAX_FILE) throw new HttpError(413, 'too_large');
      const kind = KINDS.find((k) => bytes.subarray(0, k.starts.length).equals(k.starts));
      if (!kind) throw new HttpError(400, 'invalid', { field: 'file' });
      const fileId = await drive.putReceipt(section, scoutYearOf(fields.date), { name: fileName(fields, kind.type), type: kind.type, bytes });
      const { id } = db
        .prepare(
          'INSERT INTO receipts (section_id, name, date, amount, media_type, to_review, other_amounts, drive_file_id, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id',
        )
        .get(section.id, fields.name, fields.date, fields.amount, kind.type, toReview ? 1 : 0, JSON.stringify(otherAmounts), fileId, Date.now());
      return { status: 201, body: receiptJson(receipts('id = ?', id)[0]) };
    },
    { bodyLimit: BODY_LIMIT },
  );

  r.add('PATCH', '/api/compta/receipts/:id', async (ctx) => {
    const receipt = receiptOf(ctx, 'writes');
    const fields = readFields(ctx.body);
    const section = db.prepare('SELECT id, name FROM sections WHERE id = ?').get(receipt.section_id);
    // Also brings a file into the folders of its year, should it be elsewhere.
    await drive.place(receipt.drive_file_id, section, scoutYearOf(fields.date), fileName(fields, receipt.media_type));
    db.prepare(`UPDATE receipts SET name = ?, date = ?, amount = ?, to_review = 0, other_amounts = '[]' WHERE id = ?`).run(fields.name, fields.date, fields.amount, receipt.id);
    return receiptJson(receipts('id = ?', receipt.id)[0]);
  });

  r.add('DELETE', '/api/compta/receipts/:id', async (ctx) => {
    const receipt = receiptOf(ctx, 'writes');
    await drive.trash(receipt.drive_file_id);
    db.prepare('DELETE FROM receipts WHERE id = ?').run(receipt.id);
    return { ok: true };
  });

  r.add('POST', '/api/compta/receipts/:id/entries', (ctx) => {
    const receipt = receiptOf(ctx, 'writes');
    const { entryId } = ctx.body;
    const expense = Number.isInteger(entryId) && db.prepare(`SELECT 1 FROM entries WHERE id = ? AND section_id = ? AND kind = 'expense'`).get(entryId, receipt.section_id);
    if (!expense) throw new HttpError(400, 'invalid', { field: 'entryId' });
    db.prepare('INSERT OR IGNORE INTO entry_receipts (entry_id, receipt_id) VALUES (?, ?)').run(entryId, receipt.id);
    return receiptJson(receipts('id = ?', receipt.id)[0]);
  });
  r.add('DELETE', '/api/compta/receipts/:id/entries/:entryId', (ctx) => {
    const receipt = receiptOf(ctx, 'writes');
    db.prepare('DELETE FROM entry_receipts WHERE receipt_id = ? AND entry_id = ?').run(receipt.id, readId(ctx, 'entryId'));
    return receiptJson(receipts('id = ?', receipt.id)[0]);
  });

  r.add('GET', '/api/compta/receipts/:id/file', async (ctx) => {
    const receipt = receiptOf(ctx, 'reads');
    const bytes = await drive.read(receipt.drive_file_id);
    if (!bytes) throw new HttpError(404, 'receipt_file_gone');
    return { bytes, type: receipt.media_type };
  });
}
