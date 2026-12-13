// Usage: npm run reset-password -- prenom@example.be
// Prints a temporary password and logs the user out everywhere.
import path from 'node:path';
import { openDb } from '../server/db.js';
import { hashPassword, readableCode } from '../server/auth.js';

const email = process.argv[2];
if (!email) {
  console.error('Usage: npm run reset-password -- <email>');
  process.exit(1);
}
const dbFile = process.env.DB_FILE ?? path.join(process.env.DATA_DIR ?? 'data', 'admin-scouts.db');
const db = openDb(dbFile);
const user = db.prepare('SELECT id FROM users WHERE email = ?').get(email.toLowerCase());
if (!user) {
  console.error('Unknown user');
  process.exit(1);
}
const temp = readableCode(12);
db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(await hashPassword(temp), user.id);
db.prepare('DELETE FROM sessions WHERE user_id = ?').run(user.id);
console.log(`Temporary password: ${temp}`);
db.close();
