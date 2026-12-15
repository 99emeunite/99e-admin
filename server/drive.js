import crypto from 'node:crypto';
import { HttpError } from './http.js';

const SCOPE = 'https://www.googleapis.com/auth/drive.file';
const FILES = 'https://www.googleapis.com/drive/v3/files';
const UPLOAD = 'https://www.googleapis.com/upload/drive/v3/files';
const FOLDER_TYPE = 'application/vnd.google-apps.folder';

/**
 * The Google Drive an administrator linked. [google] is null on a server that cannot exchange a
 * code (no client secret): no Drive is linked there. [folderName] names the app's folder in it: qa
 * and prod may be linked to the same account.
 */
export function createDrive(db, { google, fetchDrive, folderName }) {
  const linked = () => db.prepare('SELECT email, refresh_token, folder_id, folder_name, linked_at FROM drive').get();

  // Null for what the Drive does not hold (any more). Drive refuses (403) every call of a Google
  // Cloud project where its API is not enabled.
  async function call(accessToken, url, init = {}) {
    let res;
    try {
      res = await fetchDrive(url, {
        ...init,
        headers: { ...init.headers, Authorization: `Bearer ${accessToken}` },
        signal: AbortSignal.timeout(20_000),
      });
    } catch {
      throw new HttpError(503, 'drive_unavailable');
    }
    if (res.status === 404) return null;
    if (!res.ok) {
      const answer = await res.text().catch(() => '');
      console.error(`Google Drive answered ${res.status}: ${answer}`);
      // Google's reasons for an API the project has not enabled, old and new.
      if (res.status === 403 && /"(SERVICE_DISABLED|accessNotConfigured)"/.test(answer)) throw new HttpError(503, 'drive_api_disabled');
      throw new HttpError(503, 'drive_unavailable');
    }
    return res;
  }
  const json = (method, body) => ({ method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const fileUrl = (id, params = {}) => `${FILES}/${encodeURIComponent(id)}?${new URLSearchParams(params)}`;
  // Null once it is gone from the Drive, or in its bin.
  const standing = async (accessToken, id, fields) => {
    const file = await (await call(accessToken, fileUrl(id, { fields: `trashed,${fields}` })))?.json();
    return file && !file.trashed ? file : null;
  };
  // Null in a parent the Drive no longer holds.
  const createFolder = async (accessToken, folder) =>
    (await (await call(accessToken, `${FILES}?fields=id`, json('POST', { ...folder, mimeType: FOLDER_TYPE })))?.json())?.id ?? null;

  // The same account linked again keeps its folder, unless it is gone from its Drive. Google gives
  // a lasting grant with the account's first consent only: without one, the grant kept from then
  // still stands.
  async function link(code) {
    if (!google) throw new HttpError(404, 'not_found');
    const granted = await google.exchangeCode(code);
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
    // Their files are in the Drive linked: another account's would not show them.
    if (before && !same && db.prepare('SELECT 1 FROM receipts').get()) throw new HttpError(409, 'drive_in_use');
    const kept = same ? await standing(granted.access_token, before.folder_id, 'name') : null;
    const folder = kept ? { id: before.folder_id, name: kept.name } : { id: await createFolder(granted.access_token, { name: folderName }), name: folderName };
    if (before && !same) await google.revoke(before.refresh_token);
    db.prepare('INSERT OR REPLACE INTO drive (id, email, refresh_token, folder_id, folder_name, linked_at) VALUES (1, ?, ?, ?, ?, ?)').run(
      account.email,
      refreshToken,
      folder.id,
      folder.name,
      Date.now(),
    );
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    if (google) await google.revoke(before.refresh_token);
    db.exec('DELETE FROM drive');
  }

  let access = null;
  async function accessToken() {
    const drive = linked();
    if (!drive || !google) throw new HttpError(409, 'drive_not_linked');
    if (access?.grant === drive.refresh_token && Date.now() < access.until) return access.token;
    const granted = await google.refresh(drive.refresh_token);
    if (!granted) throw new HttpError(409, 'drive_access_lost');
    // A minute short of its life, for the call that starts with it to end with it.
    access = { grant: drive.refresh_token, token: granted.access_token, until: Date.now() + (granted.expires_in - 60) * 1000 };
    return access.token;
  }

  const gone = () => new HttpError(409, 'drive_folder_gone');

  /**
   * Makes [folderId], a folder an administrator picked in Google's window, the one the receipts go
   * in, and moves there what the app put in the one before. The picker opens the folder to the app
   * for the account it was picked with: the Drive does not show it to another.
   */
  async function choose(folderId) {
    const token = await accessToken();
    const folder = typeof folderId === 'string' && folderId !== '' ? await standing(token, folderId, 'name,mimeType,appProperties') : null;
    if (!folder || folder.mimeType !== FOLDER_TYPE) throw new HttpError(400, 'drive_folder_unreachable');
    // A year's or a section's folder would be moved into itself.
    if (folder.appProperties) throw new HttpError(400, 'drive_folder_inside');
    const before = linked().folder_id;
    if (folderId !== before) {
      const q = `'${before}' in parents and trashed = false`;
      const inside = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id)', pageSize: '1000' })}`);
      for (const { id } of inside ? (await inside.json()).files : []) {
        await call(token, fileUrl(id, { addParents: folderId, removeParents: before }), json('PATCH', {}));
      }
    }
    db.prepare('UPDATE drive SET folder_id = ?, folder_name = ?').run(folderId, folder.name);
  }
  // Found in [parent] by a property the app gives it, [key] = [value]: the folder in the Drive, or
  // what it stands for, may be renamed.
  async function folderIn(token, parent, key, value, name) {
    const q = `'${parent}' in parents and appProperties has { key='${key}' and value='${value}' } and trashed = false`;
    const found = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id)' })}`);
    if (!found) throw gone();
    const [folder] = (await found.json()).files;
    if (folder) return folder.id;
    const made = await createFolder(token, { name, parents: [parent], appProperties: { [key]: value } });
    if (!made) throw gone();
    return made;
  }
  // The scout year's folder (« 2026-2027 », or « Sans date » for [startYear] null), then the
  // section's in it.
  async function receiptFolder(token, section, startYear) {
    const year = await folderIn(
      token,
      linked().folder_id,
      'year',
      String(startYear ?? 'none'),
      startYear === null ? 'Sans date' : `${startYear}-${startYear + 1}`,
    );
    return folderIn(token, year, 'section', String(section.id), section.name);
  }

  /**
   * Puts [file] ({ name, type, bytes }) in the folder of [section] ({ id, name }) for the scout year
   * starting in [startYear] (null: no date); its id in the Drive.
   */
  async function put(section, startYear, file) {
    const token = await accessToken();
    const parent = await receiptFolder(token, section, startYear);
    const boundary = `file-${crypto.randomUUID()}`;
    const made = await call(token, `${UPLOAD}?uploadType=multipart&fields=id`, {
      method: 'POST',
      headers: { 'Content-Type': `multipart/related; boundary=${boundary}` },
      body: Buffer.concat([
        Buffer.from(
          `--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${JSON.stringify({ name: file.name, parents: [parent] })}\r\n` +
            `--${boundary}\r\nContent-Type: ${file.type}\r\n\r\n`,
        ),
        file.bytes,
        Buffer.from(`\r\n--${boundary}--`),
      ]),
    });
    if (!made) throw gone();
    return (await made.json()).id;
  }

  /**
   * Names the file [name] and moves it where put() would put it now, from wherever it is; a file
   * someone removed from the Drive has neither name nor folder to change.
   */
  async function place(id, section, startYear, name) {
    const token = await accessToken();
    const file = await standing(token, id, 'parents');
    if (!file) return;
    const parent = await receiptFolder(token, section, startYear);
    const moves = file.parents.length === 1 && file.parents[0] === parent ? {} : { addParents: parent, removeParents: file.parents.join(',') };
    await call(token, fileUrl(id, moves), json('PATCH', { name }));
  }
  // One someone removed is in no need of the bin.
  const trash = async (id) => {
    await call(await accessToken(), fileUrl(id), json('PATCH', { trashed: true }));
  };

  /** The file's bytes, null when the Drive no longer holds it. */
  async function read(id) {
    const file = await call(await accessToken(), fileUrl(id, { alt: 'media' }));
    return file && Buffer.from(await file.arrayBuffer());
  }

  return { linked, link, unlink, choose, put, place, trash, read };
}

export function addDriveRoutes(r, drive) {
  const admin = { auth: 'admin' };
  const driveJson = (d) => (d ? { email: d.email, folderId: d.folder_id, folderName: d.folder_name, linkedAt: d.linked_at } : null);

  r.add('GET', '/api/admin/drive', () => ({ drive: driveJson(drive.linked()) }), admin);
  r.add(
    'POST',
    '/api/admin/drive',
    async (ctx) => {
      await drive.link(ctx.body.code);
      return { drive: driveJson(drive.linked()) };
    },
    admin,
  );
  r.add(
    'PATCH',
    '/api/admin/drive',
    async (ctx) => {
      await drive.choose(ctx.body.folderId);
      return { drive: driveJson(drive.linked()) };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/drive',
    async () => {
      await drive.unlink();
      return { ok: true };
    },
    admin,
  );
}
