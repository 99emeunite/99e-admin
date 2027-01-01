import http from 'node:http';
import path from 'node:path';
import { openDb } from './db.js';
import { createApp } from './app.js';
import { backupKey } from './backup.js';

const env = process.env;
const dataDir = env.DATA_DIR ?? path.resolve('data');
const dbFile = env.DB_FILE ?? path.join(dataDir, 'admin-scouts.db');
const port = Number(env.PORT ?? 3000);
const host = env.HOST ?? '0.0.0.0';

const db = openDb(dbFile);
const handler = createApp({
  db,
  config: {
    trustProxy: env.TRUST_PROXY === 'true' || env.TRUST_PROXY === '1',
    clientIpHeader: env.CLIENT_IP_HEADER?.trim() || null,
    sessionDays: Number(env.SESSION_DAYS ?? 90),
    setupCode: env.SETUP_CODE?.trim() || null,
    googleClientId: env.GOOGLE_CLIENT_ID?.trim() || null,
    googleClientSecret: env.GOOGLE_CLIENT_SECRET?.trim() || null,
    googleApiKey: env.GOOGLE_API_KEY?.trim() || null,
    revision: env.REVISION?.trim() || null,
    smtpHost: env.SMTP_HOST?.trim() || null,
    ...(env.SMTP_PORT ? { smtpPort: Number(env.SMTP_PORT) } : {}),
    smtpUser: env.SMTP_USER?.trim() || null,
    smtpPassword: env.SMTP_PASSWORD || null,
    mailFrom: env.MAIL_FROM?.trim() || null,
    mailOnlyTo: (env.MAIL_ONLY_TO ?? '').split(',').map((a) => a.trim()).filter(Boolean),
    appUrl: env.APP_URL?.trim().replace(/\/+$/, '') || null,
    testIcons: env.TEST_ICONS === 'true' || env.TEST_ICONS === '1',
    firebaseAccount: env.FIREBASE_ACCOUNT?.trim() ? JSON.parse(env.FIREBASE_ACCOUNT) : null,
    ...(env.DRIVE_FOLDER?.trim() ? { driveFolder: env.DRIVE_FOLDER.trim() } : {}),
    backupKey: env.BACKUP_KEY?.trim() ? backupKey(env.BACKUP_KEY.trim()) : null,
    ...(env.ROOMS_CALENDAR?.trim() ? { roomsCalendar: env.ROOMS_CALENDAR.trim() } : {}),
    ...(env.WEB_DIR ? { webDir: path.resolve(env.WEB_DIR) } : {}),
  },
});

const server = http.createServer((req, res) => {
  handler(req, res).catch((err) => {
    console.error(err);
    if (!res.headersSent) res.writeHead(500);
    res.end();
  });
});

server.listen(port, host, () => {
  console.log(`Admin Scouts listening on http://${host}:${port} (db: ${dbFile})`);
});

// What Google Calendar did not receive when it changed, Google not answering or the server stopping.
handler.sendToCalendar();
setInterval(handler.sendToCalendar, 10 * 60_000).unref();

// What changed in the Google Calendar of the meetings, or what it did not receive: opening the schedule
// asks for it too.
handler.syncSchedule();
setInterval(handler.syncSchedule, 5 * 60_000).unref();

// The notifications due at an hour, within minutes of it, or of the server's start after it.
handler.remind();
setInterval(() => handler.remind(), 5 * 60_000).unref();

// Soon after midnight, or once Google answers again: a copy made that day is not made twice.
const backUp = () => handler.backUp().catch((err) => console.error(`The database was not backed up: ${err.message}`));
backUp();
setInterval(backUp, 30 * 60_000).unref();

// The weekend of the year's Opération Arc-en-Ciel, which the association's site is asked once a day.
const findArcEnCiel = () => handler.findArcEnCiel().catch((err) => console.error(`The weekend of the Opération Arc-en-Ciel was not found: ${err.message}`));
findArcEnCiel();
setInterval(findArcEnCiel, 6 * 60 * 60_000).unref();

function shutdown() {
  server.close(() => {
    db.close();
    process.exit(0);
  });
  setTimeout(() => process.exit(0), 5000).unref();
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
