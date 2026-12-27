import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { openDb } from '../server/db.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { startUnit } from './unit.js';

const servers = [];
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'backup-test-'));
after(() => {
  servers.forEach((s) => s.close());
  fs.rmSync(dir, { recursive: true });
});

const KEY = crypto.randomBytes(32);
const OWNER = 'unite@gmail.com';

async function start(config = { backupKey: KEY }) {
  const google = fakeGoogle({ 'code-1': { email: OWNER, refreshToken: 'lasting-1' } });
  const unit = await startUnit(servers, { ...googleConfig(google), ...config });
  const link = () => unit.call('/api/admin/drive', { method: 'POST', token: unit.admin, body: { code: 'code-1' } });
  const drive = async () => (await unit.call('/api/admin/drive', { token: unit.admin })).data.drive;
  const backups = () => {
    const folder = google.folderAt(OWNER, google.idOf('99e Admin'), 'Sauvegardes');
    return folder ? google.listed(OWNER, folder) : [];
  };
  return { ...unit, google, link, drive, backups };
}

const open = (sealed, restored, key) =>
  execFileSync(process.execPath, ['--disable-warning=ExperimentalWarning', 'scripts/open-backup.js', sealed, restored], {
    env: { ...process.env, BACKUP_KEY: key.toString('base64') },
    encoding: 'utf8',
    stdio: 'pipe',
  });

describe('The backups of the database', () => {
  test('a copy goes to the linked Drive once a day in Belgium, and the Drive’s page says when', async () => {
    const { app, link, drive, backups } = await start();
    await app.backUp(new Date('2026-12-27T10:00:00Z'));
    await link();
    assert.deepEqual((await drive()).backup, { at: null });

    const first = new Date('2026-12-27T22:30:00Z');
    await app.backUp(first);
    await app.backUp(new Date('2026-12-27T22:59:00Z'));
    assert.deepEqual(backups(), ['admin-scouts-2026-12-27.db.gz.enc']);
    assert.deepEqual((await drive()).backup, { at: first.getTime() });

    await app.backUp(new Date('2026-12-27T23:05:00Z'));
    assert.deepEqual(backups(), ['admin-scouts-2026-12-27.db.gz.enc', 'admin-scouts-2026-12-28.db.gz.enc']);
  });

  test('a copy downloaded from the Drive opens with the key as the whole database, and with no other key', async () => {
    const { app, db, google, link } = await start();
    await link();
    await app.backUp(new Date('2026-12-27T10:00:00Z'));
    const { bytes } = google.files.get(google.idOf('admin-scouts-2026-12-27.db.gz.enc'));
    const sealed = path.join(dir, 'sealed');
    fs.writeFileSync(sealed, bytes);

    const wrong = path.join(dir, 'wrong.db');
    assert.throws(() => open(sealed, wrong, crypto.randomBytes(32)));
    assert.ok(!fs.existsSync(wrong));

    const restored = path.join(dir, 'restored.db');
    assert.match(open(sealed, restored, KEY), /integrity ok, 7 user\(s\)/);
    const copy = openDb(restored);
    const people = 'SELECT * FROM people ORDER BY id';
    assert.deepEqual(copy.prepare(people).all(), db.prepare(people).all());
    copy.close();
  });

  test('the copies of the last 30 days stay, then the first of each month for a year', async () => {
    const { app, link, backups } = await start();
    await link();
    for (let day = Date.parse('2025-11-10T10:00:00Z'); day <= Date.parse('2026-12-27T10:00:00Z'); day += 86_400_000) {
      await app.backUp(new Date(day));
    }
    const days = backups().map((name) => name.slice('admin-scouts-'.length, -'.db.gz.enc'.length));
    assert.deepEqual(days.slice(0, -30), [
      '2025-12-01', '2026-01-01', '2026-02-01', '2026-03-01', '2026-04-01', '2026-05-01', '2026-06-01',
      '2026-07-01', '2026-08-01', '2026-09-01', '2026-10-01', '2026-11-01',
    ]);
    assert.equal(days.at(-30), '2026-11-28');
    assert.equal(days.at(-1), '2026-12-27');
  });

  test('a day Google does not answer, the copy is made at the next try', async () => {
    const { app, google, link, drive, backups } = await start();
    await link();
    google.down = true;
    await assert.rejects(app.backUp(new Date('2026-12-27T10:00:00Z')));
    google.down = false;
    assert.deepEqual((await drive()).backup, { at: null });
    await app.backUp(new Date('2026-12-27T10:30:00Z'));
    assert.deepEqual(backups(), ['admin-scouts-2026-12-27.db.gz.enc']);
  });

  test('a server without a key, like qa, copies nothing', async () => {
    const { app, link, drive, backups } = await start({});
    await link();
    await app.backUp();
    assert.deepEqual(backups(), []);
    assert.equal((await drive()).backup, null);
  });
});
