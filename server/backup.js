import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import zlib from 'node:zlib';
import { addDays, belgianTime } from './calendar.js';

const CIPHER = 'aes-256-gcm';
const IV_BYTES = 12;
const TAG_BYTES = 16;
const NAME = /^admin-scouts-((\d{4}-\d{2})-\d{2})\.db\.gz\.enc$/;
const DAYS_KEPT = 30;

/** [bytes] compressed, then encrypted with [key] (32 bytes): the IV, the ciphertext, the tag. */
export function seal(bytes, key) {
  const iv = crypto.randomBytes(IV_BYTES);
  const cipher = crypto.createCipheriv(CIPHER, key, iv);
  return Buffer.concat([iv, cipher.update(zlib.gzipSync(bytes)), cipher.final(), cipher.getAuthTag()]);
}

/** What seal() was given; throws under another key, or when [sealed] was cut short or changed. */
export function unseal(sealed, key) {
  const decipher = crypto.createDecipheriv(CIPHER, key, sealed.subarray(0, IV_BYTES), { authTagLength: TAG_BYTES });
  decipher.setAuthTag(sealed.subarray(-TAG_BYTES));
  return zlib.gunzipSync(Buffer.concat([decipher.update(sealed.subarray(IV_BYTES, -TAG_BYTES)), decipher.final()]));
}

export function backupKey(base64) {
  const key = Buffer.from(base64, 'base64');
  if (key.length !== 32) throw new Error('BACKUP_KEY must be 32 bytes in base64: openssl rand -base64 32');
  return key;
}

// VACUUM INTO: the file alone misses what is still in the WAL.
function copyOf(db) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'backup-'));
  try {
    const file = path.join(dir, 'copy.db');
    db.prepare('VACUUM INTO ?').run(file);
    return fs.readFileSync(file);
  } finally {
    fs.rmSync(dir, { recursive: true });
  }
}

// Kept: the last DAYS_KEPT days, and the first copy of each month until that month a year later.
function expired(files, today) {
  const lastYear = `${Number(today.slice(0, 4)) - 1}${today.slice(4, 7)}`;
  const months = new Set();
  return files
    .filter((f) => NAME.test(f.name))
    .sort((a, b) => (a.name < b.name ? -1 : 1))
    .filter(({ name }) => {
      const [, day, month] = NAME.exec(name);
      const first = !months.has(month);
      months.add(month);
      return day <= addDays(today, -DAYS_KEPT) && !(first && month >= lastYear);
    });
}

/** Puts a copy of the database, encrypted with [key], in the linked Drive: once a day, in Belgium. */
export function createBackups(db, { key, drive }) {
  return async function backUp(now = new Date()) {
    const linked = drive.linked();
    if (!key || !linked) return;
    const today = belgianTime(now).slice(0, 10);
    if (linked.backed_up_at !== null && belgianTime(new Date(linked.backed_up_at)).slice(0, 10) === today) return;
    await drive.putBackup({ name: `admin-scouts-${today}.db.gz.enc`, type: 'application/octet-stream', bytes: seal(copyOf(db), key) });
    db.prepare('UPDATE drive SET backed_up_at = ?').run(now.getTime());
    for (const { id } of expired(await drive.backups(), today)) await drive.trash(id);
  };
}
