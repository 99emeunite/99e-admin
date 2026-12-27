// Usage: BACKUP_KEY=… node scripts/open-backup.js <admin-scouts-2026-12-27.db.gz.enc> <restored.db>
// Decrypts a backup downloaded from the Drive into a SQLite file.
import fs from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { backupKey, unseal } from '../server/backup.js';

const [sealed, restored] = process.argv.slice(2);
if (!sealed || !restored || !process.env.BACKUP_KEY) {
  console.error('Usage: BACKUP_KEY=… node scripts/open-backup.js <backup.db.gz.enc> <restored.db>');
  process.exit(1);
}
// wx: never over a database that is there already.
fs.writeFileSync(restored, unseal(fs.readFileSync(sealed), backupKey(process.env.BACKUP_KEY)), { flag: 'wx', mode: 0o600 });
const db = new DatabaseSync(restored, { readOnly: true });
const { integrity_check: integrity } = db.prepare('PRAGMA integrity_check').get();
const { users } = db.prepare('SELECT COUNT(*) AS users FROM users').get();
db.close();
console.log(`${restored}: integrity ${integrity}, ${users} user(s)`);
if (integrity !== 'ok') process.exit(1);
