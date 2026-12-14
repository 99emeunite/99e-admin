import { HttpError } from './http.js';

const SCOPE = 'https://www.googleapis.com/auth/drive.file';
const FILES = 'https://www.googleapis.com/drive/v3/files';
const FOLDER_TYPE = 'application/vnd.google-apps.folder';
const FOLDER_NAME = '99e Admin';

/** [google] is null on a server that cannot exchange a code (no client secret): no Drive is linked there. */
export function addDriveRoutes(r, db, { google, fetchDrive }) {
  const admin = { auth: 'admin' };
  const linked = () => db.prepare('SELECT email, refresh_token, folder_id, linked_at FROM drive').get();
  const driveJson = (d) => (d ? { email: d.email, folderId: d.folder_id, linkedAt: d.linked_at } : null);

  // Drive refuses (403) every call of a Google Cloud project where its API is not enabled.
  async function files(accessToken, path, init = {}) {
    let res;
    try {
      res = await fetchDrive(FILES + path, {
        ...init,
        headers: { ...init.headers, Authorization: `Bearer ${accessToken}` },
        signal: AbortSignal.timeout(20_000),
      });
    } catch {
      throw new HttpError(503, 'drive_unavailable');
    }
    if (res.status === 404) return null;
    if (!res.ok) {
      console.error(`Google Drive answered ${res.status}: ${await res.text().catch(() => '')}`);
      throw new HttpError(503, 'drive_unavailable');
    }
    return res.json();
  }
  const folderStands = async (accessToken, id) => {
    const folder = await files(accessToken, `/${encodeURIComponent(id)}?fields=id,trashed`);
    return !!folder && !folder.trashed;
  };
  const createFolder = async (accessToken) =>
    (
      await files(accessToken, '?fields=id', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ name: FOLDER_NAME, mimeType: FOLDER_TYPE }),
      })
    ).id;

  r.add('GET', '/api/admin/drive', () => ({ drive: driveJson(linked()) }), admin);

  // The same account linked again keeps its folder, unless it is gone from its Drive. Google gives
  // a lasting grant with the account's first consent only: without one, the grant kept from then
  // still stands.
  r.add(
    'POST',
    '/api/admin/drive',
    async (ctx) => {
      if (!google) throw new HttpError(404, 'not_found');
      const granted = await google.exchangeCode(ctx.body.code);
      if (!granted) throw new HttpError(400, 'invalid_google_token');
      // A session ends on a 401: this one is the administrator's, whatever Google's token is worth.
      const account = await google.verify(granted.id_token).catch((err) => {
        throw err.status === 401 ? new HttpError(400, err.code) : err;
      });
      if (!String(granted.scope).split(' ').includes(SCOPE)) throw new HttpError(400, 'drive_not_granted');
      const before = linked();
      const same = before?.email === account.email;
      const refreshToken = granted.refresh_token ?? (same ? before.refresh_token : null);
      if (!refreshToken) throw new HttpError(409, 'drive_grant_missing');
      const folderId =
        same && (await folderStands(granted.access_token, before.folder_id)) ? before.folder_id : await createFolder(granted.access_token);
      if (before && !same) await google.revoke(before.refresh_token);
      db.prepare('INSERT OR REPLACE INTO drive (id, email, refresh_token, folder_id, linked_at) VALUES (1, ?, ?, ?, ?)').run(
        account.email,
        refreshToken,
        folderId,
        Date.now(),
      );
      return { drive: driveJson(linked()) };
    },
    admin,
  );

  r.add(
    'DELETE',
    '/api/admin/drive',
    async () => {
      const before = linked();
      if (before) {
        if (google) await google.revoke(before.refresh_token);
        db.exec('DELETE FROM drive');
      }
      return { ok: true };
    },
    admin,
  );
}
