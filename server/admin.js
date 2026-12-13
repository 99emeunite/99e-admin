import { HttpError, int } from './http.js';
import { hashPassword, readableCode } from './auth.js';
import { tx } from './db.js';

const DAY = 86_400_000;
const INVITE_DAYS = 14;

export function addAdminRoutes(r, db) {
  const admin = { auth: 'admin' };
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');

  r.add(
    'GET',
    '/api/admin/users',
    () => ({
      users: db
        .prepare(
          `SELECT u.id, u.email, u.name, u.is_admin, u.created_at, u.password_hash <> '' AS has_password,
                  g.email AS google_email
           FROM users u LEFT JOIN google_identities g ON g.user_id = u.id
           ORDER BY u.name COLLATE NOCASE, u.id`,
        )
        .all()
        .map((u) => ({
          id: u.id,
          email: u.email,
          name: u.name,
          isAdmin: !!u.is_admin,
          hasPassword: !!u.has_password,
          googleEmail: u.google_email,
          createdAt: u.created_at,
        })),
    }),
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
      tx(db, () => {
        db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(hash, id);
        db.prepare('DELETE FROM sessions WHERE user_id = ?').run(id);
      });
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
          `SELECT i.code, i.created_at, i.expires_at, i.used_at, u.name AS used_by_name
           FROM invites i LEFT JOIN users u ON u.id = i.used_by
           ORDER BY i.created_at DESC LIMIT 50`,
        )
        .all()
        .map((i) => ({ code: i.code, createdAt: i.created_at, expiresAt: i.expires_at, usedAt: i.used_at, usedBy: i.used_by_name })),
    }),
    admin,
  );
  r.add(
    'POST',
    '/api/admin/invites',
    (ctx) => {
      const now = Date.now();
      const code = readableCode(10);
      const expiresAt = now + INVITE_DAYS * DAY;
      db.prepare('INSERT INTO invites (code, created_by, created_at, expires_at) VALUES (?, ?, ?, ?)').run(code, ctx.user.id, now, expiresAt);
      return { status: 201, body: { code, expiresAt } };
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
}
