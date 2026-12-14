import { DatabaseSync } from 'node:sqlite';
import fs from 'node:fs';
import path from 'node:path';

// One entry per schema version, never edited once deployed: a change is a new entry.
const MIGRATIONS = [
  // v1. An account created through Google has password_hash = ''.
  `
  CREATE TABLE users (
    id INTEGER PRIMARY KEY,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    name TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    is_admin INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
  );
  CREATE TABLE sessions (
    token_hash TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL
  );
  CREATE INDEX sessions_user ON sessions(user_id);
  CREATE TABLE invites (
    code TEXT PRIMARY KEY,
    created_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    used_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    used_at INTEGER
  );
  CREATE TABLE google_identities (
    sub TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    linked_at INTEGER NOT NULL
  );
  `,
  // v2. The branch keys are those of BRANCHES (admin.js).
  `
  CREATE TABLE sections (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    branch TEXT NOT NULL CHECK (branch IN ('baladins', 'louveteaux', 'eclaireurs', 'pionniers', 'route', 'staff')),
    created_at INTEGER NOT NULL
  );
  `,
];

// With the foreign keys on, dropping a table deletes the rows that refer to it (ON DELETE CASCADE),
// so a migration that rebuilds a table runs with them off. Any DROP counts, and any function, whose
// SQL is not read here.
const mayDropTable = (migration) => typeof migration === 'function' || /\bDROP\b/i.test(migration);

export function openDb(file) {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(path.resolve(file)), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');
  migrate(db);
  return db;
}

export function tx(db, fn) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

/** Bring [db] to schema version [target] (default: latest). Exported for tests of old schemas. */
export function migrate(db, target = MIGRATIONS.length, migrations = MIGRATIONS) {
  db.exec('CREATE TABLE IF NOT EXISTS schema_version (version INTEGER NOT NULL)');
  let row = db.prepare('SELECT version FROM schema_version').get();
  if (!row) {
    db.prepare('INSERT INTO schema_version (version) VALUES (0)').run();
    row = { version: 0 };
  }
  // A rollback to an older release: not safe, but refusing it is a choice for whoever deploys
  // (promote.yml asks for its input rollback); the log says it.
  if (row.version > migrations.length) {
    console.warn(`The database is at schema version ${row.version}; this server knows up to ` +
      `${migrations.length}: an older release runs on a newer database.`);
  }
  for (let v = row.version; v < target; v++) {
    const rebuild = mayDropTable(migrations[v]);
    // Foreign keys can only be switched outside a transaction.
    if (rebuild) db.exec('PRAGMA foreign_keys = OFF; PRAGMA legacy_alter_table = ON;');
    try {
      tx(db, () => {
        // A migration is SQL, or a function for data the SQL alone cannot work out.
        if (typeof migrations[v] === 'function') migrations[v](db);
        else db.exec(migrations[v]);
        if (rebuild && db.prepare('PRAGMA foreign_key_check').all().length) {
          throw new Error(`migration ${v + 1} breaks foreign keys`);
        }
        db.prepare('UPDATE schema_version SET version = ?').run(v + 1);
      });
    } finally {
      if (rebuild) db.exec('PRAGMA legacy_alter_table = OFF; PRAGMA foreign_keys = ON;');
    }
  }
}
