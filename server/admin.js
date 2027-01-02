import { HttpError, int, str } from './http.js';
import { hashPassword, readableCode, setPassword, SIGNS_IN } from './auth.js';
import { tx } from './db.js';
import { IN_ROUTE, LED, cubTotems, currentYearId } from './desk.js';
import { emailTemplates } from './email-template.js';
import { INVITE_EMAIL, inviteEmail } from './invite-email.js';
import { UNIT_STAFF } from './letter.js';
import { upcomingBookings } from './rooms.js';
import { turnsToCome } from './tasks.js';

const DAY = 86_400_000;
const INVITE_DAYS = 14;
// By age, youngest first: the order the sections are listed in.
export const BRANCHES = ['baladins', 'louveteaux', 'eclaireurs', 'pionniers', 'route', 'iama', 'staff'];

/** [deskCode] is null for a section made here and not found in Desk; [deskName] too, and for the
 * unit staff, which Desk lists without a section. */
export const scoutYearJson = (y) => ({ id: y.id, startYear: y.start_year, current: !!y.is_current });

/** Activities whose sections were all deleted. */
const deleteLoneActivities = (db) =>
  db.exec('DELETE FROM activities WHERE NOT EXISTS (SELECT 1 FROM activity_sections a WHERE a.activity_id = activities.id)');

/** The accounts of the administrators. */
export const adminsOf = (db) => db.prepare('SELECT id FROM users WHERE is_admin').all().map((u) => u.id);

export const sectionJson = (s) => ({
  id: s.id,
  name: s.name,
  branch: s.branch,
  deskCode: s.desk_code,
  deskName: s.desk_name,
});

/**
 * The animateur [personId], who may be invited: leading this year, and signing in to no account.
 * Their user_id is that of the account an administrator opened for them, if any.
 */
export const invitee = (db, personId) => {
  const person = db
    .prepare(`SELECT p.user_id, p.first_name, p.last_name, p.email, ${SIGNS_IN} AS signs_in FROM people p LEFT JOIN users u ON u.id = p.user_id WHERE p.id = ?`)
    .get(personId);
  if (!person) throw new HttpError(404, 'not_found');
  if (person.signs_in) throw new HttpError(409, 'person_has_account');
  if (!db.prepare('SELECT 1 FROM memberships WHERE person_id = ? AND function <> ? AND scout_year_id = ?').get(personId, LED, currentYearId(db))) {
    throw new HttpError(400, 'invite_not_a_leader');
  }
  return person;
};

/** [https]: whether the application is reached over HTTPS, by the proxy in front of the server. */
export function addAdminRoutes(r, db, { mailer, https }) {
  const admin = { auth: 'admin' };
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');

  r.add(
    'GET',
    '/api/admin/users',
    () => {
      const yearId = currentYearId(db);
      const inMeute = cubTotems(db, yearId);
      return {
        users: db
          .prepare(
            `SELECT u.id, u.email, u.name, u.is_admin, u.created_at, u.password_hash <> '' AS has_password,
                    g.email AS google_email, p.id AS person_id, p.first_name || ' ' || p.last_name AS person_name, p.totem,
                    json_group_array(DISTINCT s.name) FILTER (WHERE s.name IS NOT NULL) AS sections,
                    COALESCE(MAX(m.function <> ? OR ${IN_ROUTE}), 0) AS active
             FROM users u LEFT JOIN google_identities g ON g.user_id = u.id
             LEFT JOIN people p ON p.user_id = u.id
             LEFT JOIN memberships m ON m.person_id = p.id AND m.scout_year_id = ? LEFT JOIN sections s ON s.id = m.section_id
             GROUP BY u.id ORDER BY u.name COLLATE NOCASE, u.id`,
          )
          .all(LED, yearId)
          .map((u) => ({
            id: u.id,
            email: u.email,
            name: u.name,
            isAdmin: !!u.is_admin,
            hasPassword: !!u.has_password,
            googleEmail: u.google_email,
            createdAt: u.created_at,
            personId: u.person_id,
            personName: u.person_name,
            totem: u.totem,
            cubTotem: inMeute.get(u.person_id) ?? null,
            sections: JSON.parse(u.sections),
            active: !!u.active,
          })),
        deskImportedAt: db.prepare('SELECT MAX(imported_at) AS at FROM desk_imports WHERE scout_year_id = ?').get(yearId).at,
      };
    },
    admin,
  );
  r.add(
    'PATCH',
    '/api/admin/users/:id',
    (ctx) => {
      const id = readId(ctx);
      const { isAdmin } = ctx.body ?? {};
      // An administrator cannot lock themselves out: another one takes their rights away.
      if (id === ctx.user.id) throw new HttpError(400, 'cannot_change_self');
      if (typeof isAdmin !== 'boolean') throw new HttpError(400, 'invalid', { field: 'isAdmin' });
      if (!db.prepare('UPDATE users SET is_admin = ? WHERE id = ?').run(isAdmin ? 1 : 0, id).changes) {
        throw new HttpError(404, 'not_found');
      }
      return { ok: true };
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/users/:id/reset-password',
    async (ctx) => {
      const id = readId(ctx);
      if (!db.prepare('SELECT 1 FROM users WHERE id = ?').get(id)) throw new HttpError(404, 'not_found');
      const temp = readableCode(12);
      const hash = await hashPassword(temp);
      tx(db, () => setPassword(db, id, hash));
      return { password: temp };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/users/:id',
    (ctx) => {
      const id = readId(ctx);
      if (id === ctx.user.id) throw new HttpError(400, 'cannot_change_self');
      if (!db.prepare('DELETE FROM users WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
      return { ok: true };
    },
    admin,
  );

  r.add(
    'GET',
    '/api/admin/invites',
    () => ({
      invites: db
        .prepare(
          `SELECT i.code, i.created_at, i.expires_at, i.emailed_at, p.email IS NOT NULL AND NOT EXISTS (SELECT 1 FROM users u WHERE u.id = p.user_id AND ${SIGNS_IN}) AS sendable,
                  p.first_name || ' ' || p.last_name AS person_name
           FROM invites i LEFT JOIN people p ON p.id = i.person_id
           WHERE i.used_at IS NULL ORDER BY i.created_at DESC`,
        )
        .all()
        .map((i) => ({
          code: i.code,
          createdAt: i.created_at,
          expiresAt: i.expires_at,
          personName: i.person_name,
          emailedAt: i.emailed_at,
          sendable: !!mailer.setup && !!i.sendable,
        })),
    }),
    admin,
  );
  const templates = emailTemplates(db, { invite: INVITE_EMAIL });
  r.add('GET', '/api/admin/invites/template', () => templates.json('invite'), admin);
  r.add('PATCH', '/api/admin/invites/template', (ctx) => templates.write('invite', ctx.body), admin);

  const mailInvite = async (ctx, person, { code, expiresAt }) => {
    const link = `${https ? 'https' : 'http'}://${ctx.req.headers.host}/sign-in?invite=${code}`;
    const { sentAt } = await mailer.send({
      kind: 'invite',
      to: [person.email],
      fromName: UNIT_STAFF.name,
      ...inviteEmail(templates.read('invite'), { firstName: person.first_name, lastName: person.last_name, code, expiresAt, link }),
      sentBy: ctx.user.id,
    });
    db.prepare('UPDATE invites SET emailed_at = ? WHERE code = ?').run(sentAt, code);
  };
  // An e-mail that does not leave is told, not thrown: the administrator passes the code on themself.
  const sendInvite = async (ctx, person, invite) => {
    if (!mailer.setup || !person?.email) return null;
    try {
      await mailInvite(ctx, person, invite);
      return { to: person.email, error: null };
    } catch (err) {
      if (!(err instanceof HttpError)) throw err;
      return { to: person.email, error: { error: err.code, ...err.extra } };
    }
  };
  r.add(
    'POST',
    '/api/admin/invites',
    async (ctx) => {
      const now = Date.now();
      const { personId = null } = ctx.body;
      let person = null;
      if (personId !== null) {
        if (!Number.isInteger(personId)) throw new HttpError(400, 'invalid', { field: 'personId' });
        person = invitee(db, personId);
        // Invited again, they are sent the code they may already have.
        const pending = db
          .prepare('SELECT code, expires_at FROM invites WHERE person_id = ? AND used_at IS NULL AND expires_at >= ?')
          .get(personId, now);
        if (pending) {
          const invite = { code: pending.code, expiresAt: pending.expires_at };
          return { ...invite, email: await sendInvite(ctx, person, invite) };
        }
        // An expired one, sent again or extended, would be a second code for them.
        db.prepare('DELETE FROM invites WHERE person_id = ? AND used_at IS NULL').run(personId);
      }
      const code = readableCode(10);
      const expiresAt = now + INVITE_DAYS * DAY;
      db.prepare('INSERT INTO invites (code, created_by, created_at, expires_at, person_id) VALUES (?, ?, ?, ?, ?)').run(
        code,
        ctx.user.id,
        now,
        expiresAt,
        personId,
      );
      return { status: 201, body: { code, expiresAt, email: await sendInvite(ctx, person, { code, expiresAt }) } };
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/invites/:code/send',
    async (ctx) => {
      const { code } = ctx.params;
      const invite = db.prepare('SELECT person_id FROM invites WHERE code = ? AND person_id IS NOT NULL AND used_at IS NULL').get(code);
      if (!invite) throw new HttpError(404, 'not_found');
      const person = invitee(db, invite.person_id);
      if (!person.email) throw new HttpError(409, 'invite_no_address');
      // An invite extended further keeps its date.
      const { expires_at: expiresAt } = db
        .prepare('UPDATE invites SET expires_at = MAX(expires_at, ?) WHERE code = ? RETURNING expires_at')
        .get(Date.now() + INVITE_DAYS * DAY, code);
      await mailInvite(ctx, person, { code, expiresAt });
      return { to: person.email, expiresAt };
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/invites/:code/extend',
    (ctx) => {
      // From its expiry or from now, whichever is later: an expired code gets the full delay again.
      const row = db
        .prepare('UPDATE invites SET expires_at = MAX(expires_at, ?) + ? WHERE code = ? AND used_at IS NULL RETURNING expires_at')
        .get(Date.now(), INVITE_DAYS * DAY, ctx.params.code);
      if (!row) throw new HttpError(404, 'not_found');
      return { expiresAt: row.expires_at };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/invites/:code',
    (ctx) => {
      db.prepare('DELETE FROM invites WHERE code = ? AND used_by IS NULL').run(ctx.params.code);
      return { ok: true };
    },
    admin,
  );

  r.add(
    'GET',
    '/api/admin/years',
    () => ({
      years: db
        .prepare(
          `SELECT y.id, y.start_year, y.is_current, COUNT(a.id) AS activities,
                  (SELECT COUNT(*) FROM registrations r WHERE r.scout_year_id = y.id) AS members
           FROM scout_years y
           LEFT JOIN activities a ON a.scout_year_id = y.id GROUP BY y.id ORDER BY y.start_year DESC`,
        )
        .all()
        .map((y) => ({ ...scoutYearJson(y), activities: y.activities, members: y.members })),
    }),
    admin,
  );
  r.add(
    'POST',
    '/api/admin/years',
    (ctx) => {
      const startYear = int(ctx.body?.startYear, 2000, 2100, 'startYear');
      if (db.prepare('SELECT 1 FROM scout_years WHERE start_year = ?').get(startYear)) throw new HttpError(409, 'scout_year_taken');
      // The first year is the current one.
      const row = db
        .prepare(
          `INSERT INTO scout_years (start_year, is_current, created_at) VALUES (?, NOT EXISTS (SELECT 1 FROM scout_years WHERE is_current), ?)
           RETURNING id, start_year, is_current`,
        )
        .get(startYear, Date.now());
      return { status: 201, body: scoutYearJson(row) };
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/years/:id/current',
    (ctx) => {
      const id = readId(ctx);
      if (!db.prepare('SELECT 1 FROM scout_years WHERE id = ?').get(id)) throw new HttpError(404, 'not_found');
      // Every right comes from the current year's members: without them, only the administrators would keep any.
      const registered = db.prepare('SELECT 1 FROM registrations WHERE scout_year_id = ?');
      if (registered.get(currentYearId(db)) && !registered.get(id)) throw new HttpError(409, 'scout_year_without_members');
      tx(db, () => {
        db.prepare('UPDATE scout_years SET is_current = 0 WHERE is_current').run();
        db.prepare('UPDATE scout_years SET is_current = 1 WHERE id = ?').run(id);
      });
      return { ok: true };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/years/:id',
    (ctx) => {
      const id = readId(ctx);
      if (db.prepare('SELECT 1 FROM activities WHERE scout_year_id = ? UNION ALL SELECT 1 FROM registrations WHERE scout_year_id = ?').get(id, id)) throw new HttpError(409, 'scout_year_in_use');
      if (db.prepare('SELECT 1 FROM scout_years WHERE id = ? AND is_current').get(id)) throw new HttpError(409, 'scout_year_current');
      if (!db.prepare('DELETE FROM scout_years WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
      return { ok: true };
    },
    admin,
  );

  const readSection = (body) => {
    const { name, branch } = body ?? {};
    if (!BRANCHES.includes(branch)) throw new HttpError(400, 'invalid', { field: 'branch' });
    return { name: str(name, { min: 1, max: 80, field: 'name' }), branch };
  };
  const nameTaken = (name, id = 0) => {
    if (db.prepare('SELECT 1 FROM sections WHERE name = ? AND id <> ?').get(name, id)) {
      throw new HttpError(409, 'section_name_taken');
    }
  };
  r.add(
    'POST',
    '/api/admin/sections',
    (ctx) => {
      const { name, branch } = readSection(ctx.body);
      nameTaken(name);
      const { id } = db
        .prepare('INSERT INTO sections (name, branch, created_at) VALUES (?, ?, ?) RETURNING id')
        .get(name, branch, Date.now());
      return { status: 201, body: { id, name, branch } };
    },
    admin,
  );
  r.add(
    'PATCH',
    '/api/admin/sections/:id',
    (ctx) => {
      const id = readId(ctx);
      const { name, branch } = readSection(ctx.body);
      nameTaken(name, id);
      if (!db.prepare('UPDATE sections SET name = ?, branch = ? WHERE id = ?').run(name, branch, id).changes) {
        throw new HttpError(404, 'not_found');
      }
      return { id, name, branch };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/sections/:id',
    (ctx) => {
      const id = readId(ctx);
      if (db.prepare('SELECT 1 FROM entries WHERE section_id = ? UNION ALL SELECT 1 FROM transfers WHERE section_id = ?').get(id, id)) {
        throw new HttpError(409, 'section_has_entries');
      }
      if (db.prepare('SELECT 1 FROM receipts WHERE section_id = ?').get(id)) throw new HttpError(409, 'section_has_receipts');
      if (db.prepare('SELECT 1 FROM sales WHERE section_id = ?').get(id)) throw new HttpError(409, 'section_has_sales');
      if (upcomingBookings(db, 'b.section_id = ?', id).length) throw new HttpError(409, 'section_has_bookings');
      if (turnsToCome(db, 't.section_id = ?', id).length) throw new HttpError(409, 'section_has_tasks');
      tx(db, () => {
        if (!db.prepare('DELETE FROM sections WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
        deleteLoneActivities(db);
      });
      return { ok: true };
    },
    admin,
  );
}
