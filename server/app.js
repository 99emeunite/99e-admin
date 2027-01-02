import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { Router, HttpError, readJson, sendJson, serveStatic, securityHeaders, int, str, EMAIL_RE } from './http.js';
import { hashPassword, setPassword, verifyPassword, dummyVerify, refuseImpersonated, newToken, hashToken, RateLimiter, AccountThrottle, SIGNS_IN } from './auth.js';
import { tx } from './db.js';
import { addAdminRoutes, adminsOf, invitee } from './admin.js';
import { accountBranch, addDeskRoutes } from './desk.js';
import { addBankLineRoutes } from './bank-lines.js';
import { addComptaRoutes, comptaRights } from './compta.js';
import { createDrive, addDriveRoutes } from './drive.js';
import { createBackups } from './backup.js';
import { addReceiptRoutes } from './receipts.js';
import { addSalesRoutes } from './sales.js';
import { belgianNow, createCalendar } from './calendar.js';
import { addMeetingRoutes, createMeetings } from './meetings.js';
import { addCuRoutes, councilEvents, createCuReminders, cuNews } from './cu.js';
import { addCampRoutes } from './camps.js';
import { arcEnCielDaysOf, createArcEnCielLookup } from './arc-en-ciel.js';
import { addScheduleRoutes, campDaysOf, createScheduleSync, passageDaysOf, scheduleEvents } from './schedule.js';
import { addTrainingRoutes } from './trainings.js';
import { addExploRoutes, exploNews } from './explos.js';
import { addRoomRoutes, bookingEvents, createRoomReminders, roomNews, roomRequests } from './rooms.js';
import { addFixedTaskRoutes } from './fixed-tasks.js';
import { addTaskRoutes, createTaskReminders, taskEvents, taskNews, taskRequests } from './tasks.js';
import { addDebtRoutes, createDebtReminders, debtNews, debtRequests } from './debts.js';
import { createInvoiceReminders, createSalesReminders, treasurerRequests } from './treasurer-reminders.js';
import { createUpkeepReminders, upkeepRequests } from './upkeep.js';
import { addPushRoutes, createPush } from './push.js';
import { addNotificationRoutes, createNotifications } from './notifications.js';
import { addDuesRoutes } from './dues.js';
import { addAttestationRoutes } from './attestations.js';
import { createMailer, addMailRoutes } from './mail.js';
import { resetEmail } from './reset-email.js';
import { UNIT_STAFF } from './letter.js';
import { createGoogleVerifier, fetchGoogleKeys } from './google.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DAY = 86_400_000;
const RESET_MS = 3600_000;

// Lower-cased, from 8 characters, the shorter ones being refused anyway: see README.md, « Mots de passe courants ».
const COMMON_PASSWORDS = new Set(fs.readFileSync(path.join(ROOT, 'server', 'common-passwords.txt'), 'utf8').split('\n'));

function password(v, field = 'password') {
  if (typeof v !== 'string' || v.length < 8 || v.length > 200) throw new HttpError(400, 'password_too_short', { field });
  // Normalised as hashPassword does: a form the sign-in matches is refused like the plain one.
  if (COMMON_PASSWORDS.has(v.normalize('NFKC').toLowerCase())) throw new HttpError(400, 'common_password', { field });
  return v;
}

export const publicUser = (u, db) => {
  const person = db.prepare('SELECT totem, birth_date FROM people WHERE user_id = ?').get(u.id);
  return {
    id: u.id,
    email: u.email,
    name: u.name,
    isAdmin: !!u.is_admin,
    unitStaff: comptaRights(db, u.id).unitStaff,
    branch: accountBranch(db, u.id),
    totem: person?.totem ?? null,
    // The month and the day alone: the home page dresses for the birthday, it does not tell the age.
    birthday: person?.birth_date?.slice(5) || null,
    campDays: campDaysOf(db, u.id),
    passageDays: passageDaysOf(db),
    arcEnCielDays: arcEnCielDaysOf(db),
    hasPassword: u.password_hash !== '',
    googleEmail: db.prepare('SELECT email FROM google_identities WHERE user_id = ?').get(u.id)?.email ?? null,
  };
};

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Authorization, Content-Type, If-None-Match, Idempotency-Key',
  'Access-Control-Expose-Headers': 'ETag',
  'Access-Control-Max-Age': '86400',
};

// Constant-time comparison; hashing first gives equal lengths, so timingSafeEqual never throws.
function sameSecret(a, b) {
  const h = (x) => crypto.createHash('sha256').update(x).digest();
  return crypto.timingSafeEqual(h(a), h(b));
}

// Of an account told as linked to no member, which is read until it is.
const UNLINKED = 'unlinked_account';
/** Whether what the administrators were told of a new account still holds, for addNotificationRoutes. */
const accountNews = (db) => ({
  account_created: ([id], subject, toldAt) =>
    !!db
      .prepare('SELECT 1 FROM users u WHERE u.id = ? AND u.created_at <= ? AND (? OR NOT EXISTS (SELECT 1 FROM people p WHERE p.user_id = u.id))')
      .get(id, toldAt, subject.startsWith(UNLINKED) ? 0 : 1),
});

export function createApp({ db, config = {} }) {
  const cfg = {
    sessionDays: 90,
    trustProxy: false,
    setupCode: null,
    googleClientId: null,
    googleClientSecret: null,
    googleApiKey: null,
    clientIpHeader: null,
    revision: null,
    googleKeys: fetchGoogleKeys,
    googleToken: globalThis.fetch,
    googleDrive: globalThis.fetch,
    googleCalendar: globalThis.fetch,
    pushService: globalThis.fetch,
    firebaseAccount: null,
    firebase: globalThis.fetch,
    arcEnCiel: globalThis.fetch,
    driveFolder: '99e Admin',
    backupKey: null,
    roomsCalendar: '99e Admin – Locaux',
    smtpHost: null,
    smtpPort: 587,
    smtpUser: null,
    smtpPassword: null,
    mailFrom: null,
    mailOnlyTo: [],
    appUrl: null,
    testIcons: false,
    webDir: path.join(ROOT, 'app', 'build', 'web'),
    ...config,
  };
  // Sessions given under a longer lifetime end within this one.
  const longest = Date.now() + cfg.sessionDays * DAY;
  db.prepare('UPDATE sessions SET expires_at = ? WHERE expires_at > ?').run(longest, longest);
  const loginLimiter = new RateLimiter({ max: 10, windowMs: 15 * 60_000 });
  // Per address, whatever the e-mail: one client cannot try a password on every account, nor keep
  // the server busy hashing. Not reset by a successful login.
  const loginAddressLimiter = new RateLimiter({ max: 30, windowMs: 15 * 60_000 });
  const registerLimiter = new RateLimiter({ max: 20, windowMs: 60 * 60_000 });
  // Google signs the tokens: nothing to guess here, the limit only spares the server. A web sign-in
  // counts twice (its code, then its ID token).
  const googleLimiter = new RateLimiter({ max: 200, windowMs: 15 * 60_000 });
  const resetAddressLimiter = new RateLimiter({ max: 20, windowMs: 15 * 60_000 });
  // Per e-mail typed, an unknown one too: nobody fills a member's mailbox, and a refusal does not
  // tell which accounts exist.
  const resetEmailLimiter = new RateLimiter({ max: 3, windowMs: 15 * 60_000 });
  // Per account, whatever the address. Keyed by the e-mail typed, an unknown one too, so that a wait
  // does not tell which accounts exist.
  const passwordThrottle = new AccountThrottle();
  const google = cfg.googleClientId
    ? createGoogleVerifier({
        clientId: cfg.googleClientId,
        clientSecret: cfg.googleClientSecret,
        fetchKeys: cfg.googleKeys,
        fetchToken: cfg.googleToken,
      })
    : null;
  const mailer = createMailer(db, {
    smtp: cfg.smtpHost ? { host: cfg.smtpHost, port: cfg.smtpPort, user: cfg.smtpUser, password: cfg.smtpPassword } : null,
    from: cfg.mailFrom,
    onlyTo: cfg.mailOnlyTo,
  });
  const resetsPasswords = !!(mailer.setup && cfg.appUrl);
  const security = securityHeaders({ google: !!google, picker: !!(google && cfg.googleApiKey), hsts: cfg.trustProxy });
  const r = new Router();

  // The client's address, the key of the sign-in limits. Only headers written by the proxy count:
  // - clientIpHeader, when the proxy has a header of its own for it (Fly-Client-IP on Fly, where
  //   X-Forwarded-For ends with the app's address, the same for every client);
  // - else the last X-Forwarded-For entry, which a trusted proxy appends; earlier entries come
  //   from the client and can be forged, like any header when there is no proxy.
  const lastOf = (header) => String(header ?? '').split(',').at(-1).trim();
  const ipHeader = cfg.clientIpHeader ? String(cfg.clientIpHeader).toLowerCase() : null;
  const clientIp = (req) =>
    (ipHeader && lastOf(req.headers[ipHeader])) ||
    (cfg.trustProxy && lastOf(req.headers['x-forwarded-for'])) ||
    req.socket.remoteAddress ||
    '';

  // Bearer tokens, valid sessionDays after their last use: a summer without the app signs nobody
  // out, and a session left on a shared computer ends. An administrator's as a member, [openedFrom]
  // their own, lasts a day whatever its use.
  function issueToken(userId, openedFrom = null) {
    const token = newToken();
    const now = Date.now();
    db.prepare('INSERT INTO sessions (token_hash, user_id, created_at, expires_at, opened_from) VALUES (?, ?, ?, ?, ?)').run(
      hashToken(token),
      userId,
      now,
      now + (openedFrom === null ? cfg.sessionDays : 1) * DAY,
      openedFrom,
    );
    db.prepare('DELETE FROM sessions WHERE expires_at < ?').run(now);
    return token;
  }

  function currentUser(req) {
    const m = /^Bearer\s+([A-Za-z0-9_-]{20,})$/.exec(String(req.headers.authorization ?? ''));
    if (!m) return null;
    const now = Date.now();
    const hash = hashToken(m[1]);
    const row = db
      .prepare(
        `SELECT u.*, s.token_hash AS session_hash, s.expires_at AS session_expires, s.opened_from FROM sessions s
         JOIN users u ON u.id = s.user_id WHERE s.token_hash = ? AND s.expires_at > ?
         AND (s.opened_from IS NULL OR EXISTS (
           SELECT 1 FROM sessions own JOIN users a ON a.id = own.user_id WHERE own.token_hash = s.opened_from AND a.is_admin))`,
      )
      .get(hash, now);
    if (!row) return null;
    // Extended at most once a day, so that the sessions table is written once a day per device.
    if (row.opened_from === null && row.session_expires <= now + (cfg.sessionDays - 1) * DAY) {
      db.prepare('UPDATE sessions SET expires_at = ? WHERE token_hash = ?').run(now + cfg.sessionDays * DAY, hash);
    }
    return row;
  }

  const userCount = () => db.prepare('SELECT COUNT(*) AS n FROM users').get().n;
  const authResponse = (user, token, status = 200) => ({ status, body: { token, user: publicUser(user, db) } });

  // Call inside a transaction. What allows a new account: the setup code for the very first one
  // (if the server requires it), a valid unused invite for the others. Its account is the one an
  // administrator opened for the member invited, which nobody signs in to yet: theirs to take over.
  function signUpGrant(b, now, { missingInvite = 'invalid_invite' } = {}) {
    if (userCount() === 0) {
      if (cfg.setupCode != null && !sameSecret(String(b.setupCode ?? '').trim(), cfg.setupCode)) {
        throw new HttpError(400, 'invalid_setup_code');
      }
      return { first: true, invite: null, account: null };
    }
    const code = typeof b.inviteCode === 'string' ? b.inviteCode.trim().toUpperCase().replace(/[\s-]/g, '') : '';
    if (!code) throw new HttpError(400, missingInvite);
    const invite = db.prepare('SELECT * FROM invites WHERE code = ?').get(code);
    if (!invite || invite.used_at != null || invite.expires_at < now) throw new HttpError(400, 'invalid_invite');
    const opened = db.prepare(`SELECT u.id FROM people p JOIN users u ON u.id = p.user_id WHERE p.id = ? AND NOT ${SIGNS_IN}`).get(invite.person_id);
    return { first: false, invite, account: opened ? opened.id : null };
  }

  // Call inside a transaction, after signUpGrant. Consumes the invite; returns the id of the
  // account: a new one, unless the grant hands one over.
  function createUser({ email, name, hash, grant, now }) {
    const holder = db.prepare('SELECT id FROM users WHERE email = ?').get(email);
    if (holder && holder.id !== grant.account) throw new HttpError(409, 'email_taken');
    if (grant.account !== null) db.prepare('UPDATE users SET email = ?, name = ?, password_hash = ? WHERE id = ?').run(email, name, hash, grant.account);
    const uid =
      grant.account ??
      Number(
        db
          .prepare('INSERT INTO users (email, name, password_hash, is_admin, created_at) VALUES (?, ?, ?, ?, ?)')
          .run(email, name, hash, grant.first ? 1 : 0, now).lastInsertRowid,
      );
    if (grant.invite) {
      db.prepare('UPDATE invites SET used_by = ?, used_at = ? WHERE code = ?').run(uid, now, grant.invite.code);
      // Linked by an administrator meanwhile, the member keeps that account.
      db.prepare('UPDATE people SET user_id = ? WHERE id = ? AND user_id IS NULL').run(uid, grant.invite.person_id);
    }
    return uid;
  }

  /** The administrators know of the account someone they invited opened; call once its transaction is over. */
  const tellOfAccount = (id) => {
    const invited = db
      .prepare(`SELECT u.name, p.first_name || ' ' || p.last_name AS person FROM invites i JOIN users u ON u.id = i.used_by LEFT JOIN people p ON p.user_id = u.id WHERE u.id = ?`)
      .get(id);
    // The first account of the server is no one's guest.
    if (!invited) return;
    notifications.tell('account_created', adminsOf(db), {
      title: `Nouveau compte : ${invited.name}`,
      body: invited.person === null ? 'Ce compte n’est lié à aucun membre : lie-le depuis sa page.' : `Ce compte est lié à ${invited.person}.`,
      url: `/admin/users/${id}`,
      subject: `${invited.person === null ? UNLINKED : 'account'}:${id}`,
    });
  };

  const linkGoogle = (userId, g, now) =>
    db
      .prepare(
        `INSERT INTO google_identities (sub, user_id, email, linked_at) VALUES (?, ?, ?, ?)
         ON CONFLICT(user_id) DO UPDATE SET sub = excluded.sub, email = excluded.email, linked_at = excluded.linked_at`,
      )
      .run(g.sub, userId, g.email, now);

  r.add('GET', '/api/auth/status', () => {
    const needsSetup = userCount() === 0;
    return {
      needsSetup,
      passwordReset: resetsPasswords,
      setupCodeRequired: needsSetup && cfg.setupCode != null,
      googleClientId: cfg.googleClientId,
      // The web app signs in through a code that only a server with the client secret can exchange.
      googleCode: !!(google && cfg.googleClientSecret),
      // Google's folder picker, in the web app, needs a browser key: Google gives it to every page.
      googleApiKey: cfg.googleApiKey,
      app: 'admin-scouts',
      // The commit this server was built from (set in the image): the pipeline checks it after a deploy.
      revision: cfg.revision,
    };
  }, { auth: 'none' });

  r.add(
    'POST',
    '/api/auth/register',
    async (ctx) => {
      const b = ctx.body;
      if (!registerLimiter.hit(clientIp(ctx.req))) throw new HttpError(429, 'rate_limited');
      const email = str(b.email, { min: 3, max: 200, field: 'email' }).toLowerCase();
      if (!EMAIL_RE.test(email)) throw new HttpError(400, 'invalid', { field: 'email' });
      const name = str(b.name, { min: 1, max: 60, field: 'name' });
      const hash = await hashPassword(password(b.password));
      const now = Date.now();
      const id = tx(db, () => {
        return createUser({ email, name, hash, grant: signUpGrant(b, now), now });
      });
      // Tries made on the address before it had an account do not make its owner wait.
      passwordThrottle.reset(email);
      tellOfAccount(id);
      return authResponse(db.prepare('SELECT * FROM users WHERE id = ?').get(id), issueToken(id), 201);
    },
    { auth: 'none' },
  );

  r.add(
    'POST',
    '/api/auth/login',
    async (ctx) => {
      const typed = typeof ctx.body.email === 'string' ? ctx.body.email.trim() : '';
      const email = typed.toLowerCase();
      const pw = typeof ctx.body.password === 'string' ? ctx.body.password : '';
      const address = clientIp(ctx.req);
      if (!loginAddressLimiter.hit(address)) throw new HttpError(429, 'rate_limited');
      // No address is longer (RFC 5321), whatever lower-casing does to it: not kept as a key of the limits.
      if (typed.length > 254) throw new HttpError(401, 'bad_credentials');
      const key = `${address}|${email}`;
      if (!loginLimiter.hit(key) || !passwordThrottle.hit(email)) throw new HttpError(429, 'rate_limited');
      const user = db.prepare('SELECT * FROM users WHERE email = ?').get(email);
      // A Google-only account (empty hash) takes the same time as an unknown e-mail.
      const ok = user && user.password_hash ? await verifyPassword(pw, user.password_hash) : await dummyVerify(pw);
      if (!ok) throw new HttpError(401, 'bad_credentials');
      loginLimiter.reset(key);
      passwordThrottle.reset(email);
      return authResponse(user, issueToken(user.id));
    },
    { auth: 'none' },
  );

  r.add(
    'POST',
    '/api/auth/google',
    async (ctx) => {
      const b = ctx.body;
      if (!googleLimiter.hit(clientIp(ctx.req))) throw new HttpError(429, 'rate_limited');
      if (!google) throw new HttpError(404, 'not_found');
      const g = await google.verify(b.idToken);
      const now = Date.now();
      const { id, created } = tx(db, () => {
        const linked = db.prepare('SELECT user_id, email FROM google_identities WHERE sub = ?').get(g.sub);
        if (linked) {
          if (linked.email !== g.email) db.prepare('UPDATE google_identities SET email = ? WHERE sub = ?').run(g.email, g.sub);
          return { id: linked.user_id, created: false };
        }
        // An account has Google's verified e-mail (the column is COLLATE NOCASE). The Google account
        // may not be its owner's (an address mistyped at sign-up, an account made under someone
        // else's address): the owner signs in with the password and links Google from the account page.
        // An account nobody signs in to yet is left to createUser.
        const byEmail = db.prepare(`SELECT u.id FROM users u WHERE u.email = ? AND ${SIGNS_IN}`).get(g.email);
        if (byEmail) {
          const linkedElsewhere = db.prepare('SELECT 1 FROM google_identities WHERE user_id = ?').get(byEmail.id);
          throw new HttpError(409, linkedElsewhere ? 'email_taken' : 'google_link_required');
        }
        const grant = signUpGrant(b, now, { missingInvite: 'invite_required' });
        const name = (g.name ?? '').trim().slice(0, 60) || g.email.split('@')[0].slice(0, 60);
        const uid = createUser({ email: g.email, name, hash: '', grant, now });
        linkGoogle(uid, g, now);
        return { id: uid, created: true };
      });
      if (created) tellOfAccount(id);
      return authResponse(db.prepare('SELECT * FROM users WHERE id = ?').get(id), issueToken(id), created ? 201 : 200);
    },
    { auth: 'none' },
  );

  async function sendReset(email) {
    // The address Desk gives for a member is not a way into the account an administrator opened for them.
    const user = db.prepare(`SELECT u.id, u.name, u.email FROM users u WHERE u.email = ? AND ${SIGNS_IN}`).get(email);
    if (!user) return;
    const token = newToken();
    const now = Date.now();
    db.prepare('DELETE FROM password_resets WHERE expires_at < ?').run(now);
    db.prepare('INSERT INTO password_resets (token_hash, user_id, expires_at) VALUES (?, ?, ?)').run(hashToken(token), user.id, now + RESET_MS);
    await mailer.send({
      kind: 'password_reset',
      to: [user.email],
      fromName: UNIT_STAFF.name,
      // Not the request's Host, which whoever asks can forge: the link would take the member's token to them.
      ...resetEmail({ name: user.name, link: `${cfg.appUrl}/reset-password?token=${token}` }),
      sentBy: user.id,
    });
  }

  r.add(
    'POST',
    '/api/auth/password-reset',
    (ctx) => {
      if (!resetAddressLimiter.hit(clientIp(ctx.req))) throw new HttpError(429, 'rate_limited');
      if (!resetsPasswords) throw new HttpError(409, 'mail_off');
      const email = str(ctx.body.email, { min: 3, max: 200, field: 'email' }).toLowerCase();
      if (!EMAIL_RE.test(email)) throw new HttpError(400, 'invalid', { field: 'email' });
      if (!resetEmailLimiter.hit(email)) throw new HttpError(429, 'rate_limited');
      // After the answer, the same for every address: neither its delay nor a failure tells which accounts exist.
      setImmediate(() => sendReset(email).catch((err) => console.error(`Password reset not sent: ${err.message}`)));
      return { ok: true };
    },
    { auth: 'none' },
  );

  r.add(
    'POST',
    '/api/auth/password-reset/confirm',
    async (ctx) => {
      if (!resetAddressLimiter.hit(clientIp(ctx.req))) throw new HttpError(429, 'rate_limited');
      const tokenHash = hashToken(str(ctx.body.token, { field: 'token' }));
      const readUser = () => {
        const user = db
          .prepare('SELECT u.* FROM password_resets p JOIN users u ON u.id = p.user_id WHERE p.token_hash = ? AND p.expires_at > ?')
          .get(tokenHash, Date.now());
        if (!user) throw new HttpError(400, 'invalid_reset');
        return user;
      };
      readUser();
      const hash = await hashPassword(password(ctx.body.password));
      // Read again: the link may have served while the password was hashed.
      const id = tx(db, () => {
        const user = readUser();
        setPassword(db, user.id, hash);
        return user.id;
      });
      const user = db.prepare('SELECT * FROM users WHERE id = ?').get(id);
      passwordThrottle.reset(user.email.toLowerCase());
      return authResponse(user, issueToken(id));
    },
    { auth: 'none' },
  );

  // Returns the ID token rather than signing in: the code can be used once, and the app sends the
  // token again with the invite code after invite_required.
  r.add(
    'POST',
    '/api/auth/google/code',
    async (ctx) => {
      if (!googleLimiter.hit(clientIp(ctx.req))) throw new HttpError(429, 'rate_limited');
      if (!google || !cfg.googleClientSecret) throw new HttpError(404, 'not_found');
      const idToken = (await google.exchangeCode(ctx.body.code))?.id_token;
      await google.verify(idToken);
      return { idToken };
    },
    { auth: 'none' },
  );

  r.add('POST', '/api/auth/logout', (ctx) => {
    db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(ctx.user.session_hash);
    return { ok: true };
  });

  r.add(
    'POST',
    '/api/admin/users/:id/impersonate',
    (ctx) => {
      refuseImpersonated(ctx.user);
      const user = db.prepare('SELECT * FROM users WHERE id = ?').get(int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id'));
      if (!user) throw new HttpError(404, 'not_found');
      return authResponse(user, issueToken(user.id, ctx.user.session_hash), 201);
    },
    { auth: 'admin' },
  );

  r.add(
    'POST',
    '/api/admin/people/:id/impersonate',
    (ctx) => {
      refuseImpersonated(ctx.user);
      const personId = int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');
      const id = tx(db, () => {
        const person = invitee(db, personId);
        if (person.user_id !== null) return person.user_id;
        if (person.email === null) throw new HttpError(409, 'person_no_address');
        const uid = createUser({
          email: person.email.toLowerCase(),
          name: `${person.first_name} ${person.last_name}`.slice(0, 60),
          hash: '',
          grant: { first: false, invite: null, account: null },
          now: Date.now(),
        });
        db.prepare('UPDATE people SET user_id = ? WHERE id = ?').run(uid, personId);
        return uid;
      });
      return authResponse(db.prepare('SELECT * FROM users WHERE id = ?').get(id), issueToken(id, ctx.user.session_hash), 201);
    },
    { auth: 'admin' },
  );

  r.add('GET', '/api/me', (ctx) => ({ user: publicUser(ctx.user, db) }));

  r.add('POST', '/api/me/password', async (ctx) => {
    refuseImpersonated(ctx.user);
    // A Google-only account sets its first password without a current one.
    if (ctx.user.password_hash !== '') {
      const current = typeof ctx.body.current === 'string' ? ctx.body.current : '';
      // The same count as the sign-in's: a session left open does not give unlimited guesses.
      if (!passwordThrottle.hit(ctx.user.email.toLowerCase())) throw new HttpError(429, 'rate_limited');
      if (!(await verifyPassword(current, ctx.user.password_hash))) throw new HttpError(400, 'bad_password', { field: 'current' });
      passwordThrottle.reset(ctx.user.email.toLowerCase());
    }
    const hash = await hashPassword(password(ctx.body.next, 'next'));
    tx(db, () => setPassword(db, ctx.user.id, hash, ctx.user.session_hash));
    passwordThrottle.reset(ctx.user.email.toLowerCase());
    return { ok: true };
  });

  r.add('POST', '/api/me/google', async (ctx) => {
    refuseImpersonated(ctx.user);
    if (!google) throw new HttpError(404, 'not_found');
    const g = await google.verify(ctx.body.idToken);
    tx(db, () => {
      const owner = db.prepare('SELECT user_id FROM google_identities WHERE sub = ?').get(g.sub);
      if (owner && owner.user_id !== ctx.user.id) throw new HttpError(409, 'google_taken');
      // A Google whose e-mail is another account's address belongs to that account's owner (someone
      // on a shared device): linking it here would route their Google sign-ins to this account.
      const byEmail = db.prepare('SELECT id FROM users WHERE email = ?').get(g.email);
      if (byEmail && byEmail.id !== ctx.user.id) throw new HttpError(409, 'google_taken');
      linkGoogle(ctx.user.id, g, Date.now());
    });
    return { user: publicUser(ctx.user, db) };
  });

  r.add('DELETE', '/api/me/google', (ctx) => {
    refuseImpersonated(ctx.user);
    if (ctx.user.password_hash === '') throw new HttpError(400, 'last_login_method');
    db.prepare('DELETE FROM google_identities WHERE user_id = ?').run(ctx.user.id);
    return { user: publicUser(ctx.user, db) };
  });

  const push = createPush(db, {
    fetchPush: cfg.pushService,
    firebase: cfg.firebaseAccount && { account: cfg.firebaseAccount, fetchFirebase: cfg.firebase },
  });
  addPushRoutes(r, push);
  const notifications = createNotifications(db, push);

  addAdminRoutes(r, db, { mailer, https: cfg.trustProxy });
  addDeskRoutes(r, db);
  addComptaRoutes(r, db, mailer, notifications);
  addDebtRoutes(r, db);
  addBankLineRoutes(r, db, notifications);
  const drive = createDrive(db, { google: cfg.googleClientSecret ? google : null, fetchDrive: cfg.googleDrive, folderName: cfg.driveFolder });
  addDriveRoutes(r, drive, { backsUp: !!cfg.backupKey });
  addReceiptRoutes(r, db, drive);
  addSalesRoutes(r, db, drive);
  const calendar = createCalendar(db, {
    google: cfg.googleClientSecret ? google : null,
    fetchCalendar: cfg.googleCalendar,
    calendarName: cfg.roomsCalendar,
    shows: [bookingEvents(db), taskEvents(db)],
  });
  const meetings = createMeetings(db, { google: cfg.googleClientSecret ? google : null, fetchCalendar: cfg.googleCalendar, shows: [scheduleEvents(db), councilEvents(db)] });
  const syncSchedule = createScheduleSync(db, meetings);
  addMeetingRoutes(r, meetings, syncSchedule);
  addNotificationRoutes(
    r,
    db,
    { ...taskRequests(db), ...roomRequests(db), ...debtRequests(db), ...treasurerRequests(db), ...upkeepRequests({ drive, calendar, meetings }) },
    { ...taskNews(db), ...roomNews(db), ...cuNews(db), ...exploNews(db), ...debtNews(db), ...accountNews(db) },
  );
  addRoomRoutes(r, db, calendar, meetings, notifications);
  addTaskRoutes(r, db, calendar, meetings, notifications);
  addFixedTaskRoutes(r, db, calendar);
  addDuesRoutes(r, db, mailer);
  addAttestationRoutes(r, db, mailer, drive);
  addCuRoutes(r, db, { drive, meetings, notifications });
  addCampRoutes(r, db);
  addScheduleRoutes(r, db, meetings, syncSchedule);
  addTrainingRoutes(r, db);
  addExploRoutes(r, db, notifications);
  addMailRoutes(r, mailer);

  // Sign-in bodies are a few fields; the largest is a Google ID token (about 2 kB).
  const PUBLIC_BODY_LIMIT = 16 * 1024;
  const BODY_LIMIT = 1024 * 1024;

  // The app sends a write again when it cannot tell whether the first try arrived, its answer lost
  // with the connection: under the same Idempotency-Key, it is done once, and answered again what it
  // was answered then. The app tries again within minutes, or days for a phone left without a network.
  const ANSWERS_KEPT_MS = 30 * 24 * 60 * 60 * 1000;
  // A receipt's photo takes the Drive a few seconds; a write still without an answer after this long
  // was cut short by a restart, and is done anew.
  const WRITE_GIVEN_UP_MS = 2 * 60 * 1000;
  // Its key is taken before the write is done, with no answer yet (status 0): the same write, sent
  // again meanwhile, is told to come back (503) rather than done twice.
  const once = async (userId, key, write) => {
    const now = Date.now();
    db.prepare('DELETE FROM answered_writes WHERE created_at < ? OR (status = 0 AND created_at < ?)').run(now - ANSWERS_KEPT_MS, now - WRITE_GIVEN_UP_MS);
    const taken = db.prepare(`INSERT INTO answered_writes (user_id, key, status, body, created_at) VALUES (?, ?, 0, '', ?) ON CONFLICT DO NOTHING`).run(userId, key, now).changes;
    if (!taken) {
      const answered = db.prepare('SELECT status, body FROM answered_writes WHERE user_id = ? AND key = ?').get(userId, key);
      if (answered.status === 0) throw new HttpError(503, 'write_in_progress');
      return { status: answered.status, body: JSON.parse(answered.body) };
    }
    try {
      const out = await write();
      const answer = { status: out?.status ?? 200, body: out?.status ? out.body : (out ?? { ok: true }) };
      db.prepare('UPDATE answered_writes SET status = ?, body = ? WHERE user_id = ? AND key = ?').run(answer.status, JSON.stringify(answer.body), userId, key);
      return answer;
    } catch (err) {
      // Refused, it is tried anew when sent again.
      db.prepare('DELETE FROM answered_writes WHERE user_id = ? AND key = ?').run(userId, key);
      throw err;
    }
  };
  const writeKey = (req) => {
    const key = req.headers['idempotency-key'];
    if (key === undefined || req.method === 'GET' || req.method === 'HEAD') return null;
    if (!/^[A-Za-z0-9_-]{16,64}$/.test(key)) throw new HttpError(400, 'invalid', { field: 'Idempotency-Key' });
    return key;
  };

  async function handle(req, res) {
    const url = new URL(req.url, 'http://localhost');
    const pathname = url.pathname;
    const ctx = { req, res, query: url.searchParams, params: {}, body: {}, user: null, route: null };

    if (!pathname.startsWith('/api/')) {
      if (req.method !== 'GET' && req.method !== 'HEAD') return sendJson(res, 405, { error: 'method_not_allowed' }, security);
      if (cfg.testIcons && serveStatic(path.join(cfg.webDir, 'test'), req, res, pathname, security)) return;
      if (fs.existsSync(cfg.webDir) && serveStatic(cfg.webDir, req, res, pathname, security)) return;
      return sendJson(res, 404, { error: 'not_found' }, security);
    }

    if (req.method === 'OPTIONS') {
      res.writeHead(204, CORS_HEADERS);
      return res.end();
    }
    const send = (status, body, headers = {}) => sendJson(res, status, body, { ...security, ...CORS_HEADERS, ...headers });

    try {
      const m = r.match(req.method, pathname);
      if (!m) throw new HttpError(404, 'not_found');
      if (m.methodNotAllowed) throw new HttpError(405, 'method_not_allowed');
      ctx.params = m.params;
      ctx.route = m.route;

      // Before the body: nothing is read or parsed for a caller who may not use the route.
      if (m.route.auth !== 'none') {
        ctx.user = currentUser(req);
        if (!ctx.user) throw new HttpError(401, 'unauthenticated');
        if (m.route.auth === 'admin' && !ctx.user.is_admin) throw new HttpError(403, 'forbidden');
      }

      if (req.method !== 'GET' && req.method !== 'HEAD') {
        const hasBody = Number(req.headers['content-length'] ?? 0) > 0 || !!req.headers['transfer-encoding'];
        if (hasBody) {
          if (!String(req.headers['content-type'] ?? '').startsWith('application/json')) throw new HttpError(415, 'json_required');
          ctx.body = await readJson(req, m.route.bodyLimit ?? (m.route.auth === 'none' ? PUBLIC_BODY_LIMIT : BODY_LIMIT));
        }
      }

      const key = ctx.user ? writeKey(req) : null;
      const out = key ? await once(ctx.user.id, key, () => m.route.handler(ctx)) : await m.route.handler(ctx);
      // A file, to its reader alone: the browser may keep it, a proxy may not.
      if (out?.bytes) {
        res.writeHead(200, {
          ...security,
          ...CORS_HEADERS,
          'Content-Type': out.type,
          'Content-Length': out.bytes.length,
          'Cache-Control': 'private, max-age=3600',
        });
        return res.end(out.bytes);
      }
      if (out && out.status) return send(out.status, out.body);
      return send(200, out ?? { ok: true });
    } catch (err) {
      // After a refused body the rest of the upload is not read: the connection ends with the answer.
      if (err instanceof HttpError) {
        return send(err.status, { error: err.code, ...err.extra }, err.status === 413 ? { Connection: 'close' } : {});
      }
      console.error(err);
      return send(500, { error: 'server_error' });
    }
  }
  /** Every API route with who may call it ('none', 'user' or 'admin'): read by the security tests. */
  handle.routes = r.routes.map(({ method, pattern, auth }) => ({ method, pattern, auth }));
  handle.sendToCalendar = calendar.sendLater;
  handle.syncSchedule = syncSchedule;
  const reminders = [
    ...[createTaskReminders, createRoomReminders, createDebtReminders, createInvoiceReminders, createSalesReminders, createCuReminders].map((create) => create(db, notifications)),
    createUpkeepReminders(db, notifications, { drive, calendar, meetings, backsUp: !!cfg.backupKey }),
  ];
  /** Tells what is due at [now] (« 2027-01-16T18:00 », in Belgium) and was not told yet. */
  handle.remind = async (now = belgianNow()) => {
    notifications.forget();
    for (const remind of reminders) await remind(now).catch((err) => console.error(`Some notifications were not sent: ${err.message}`));
  };
  handle.backUp = createBackups(db, { key: cfg.backupKey, drive });
  handle.findArcEnCiel = createArcEnCielLookup(db, cfg.arcEnCiel);
  return handle;
}
