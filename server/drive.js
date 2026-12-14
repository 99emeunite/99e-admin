import crypto from 'node:crypto';
import { HttpError } from './http.js';

const SCOPE = 'https://www.googleapis.com/auth/drive.file';
const FILES = 'https://www.googleapis.com/drive/v3/files';
const UPLOAD = 'https://www.googleapis.com/upload/drive/v3/files';
const FOLDER_TYPE = 'application/vnd.google-apps.folder';
const FOLDER_NAME = '99e Admin';

/**
 * The Google Drive an administrator linked. [google] is null on a server that cannot exchange a
 * code (no client secret): no Drive is linked there.
 */
export function createDrive(db, { google, fetchDrive }) {
  const linked = () => db.prepare('SELECT email, refresh_token, folder_id, linked_at FROM drive').get();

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
      console.error(`Google Drive answered ${res.status}: ${await res.text().catch(() => '')}`);
      throw new HttpError(503, 'drive_unavailable');
    }
    return res;
  }
  const folderStands = async (accessToken, id) => {
    const folder = await (await call(accessToken, `${FILES}/${encodeURIComponent(id)}?fields=id,trashed`))?.json();
    return !!folder && !folder.trashed;
  };
  const json = (method, body) => ({ method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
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
    const folderId =
      same && (await folderStands(granted.access_token, before.folder_id)) ? before.folder_id : await createFolder(granted.access_token, { name: FOLDER_NAME });
    if (before && !same) await google.revoke(before.refresh_token);
    db.prepare('INSERT OR REPLACE INTO drive (id, email, refresh_token, folder_id, linked_at) VALUES (1, ?, ?, ?, ?)').run(
      account.email,
      refreshToken,
      folderId,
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
  // A section's folder is found by a property the app gives it: the section, or the folder in the
  // Drive, may be renamed.
  async function sectionFolder(token, section) {
    const root = linked().folder_id;
    const q = `'${root}' in parents and appProperties has { key='section' and value='${section.id}' } and trashed = false`;
    const found = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id)' })}`);
    if (!found) throw gone();
    const [folder] = (await found.json()).files;
    if (folder) return folder.id;
    const made = await createFolder(token, { name: section.name, parents: [root], appProperties: { section: String(section.id) } });
    if (!made) throw gone();
    return made;
  }

  /** Puts [file] ({ name, type, bytes }) in the folder of [section] ({ id, name }); its id in the Drive. */
  async function put(section, file) {
    const token = await accessToken();
    const parent = await sectionFolder(token, section);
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

  // A file someone removed from the Drive has no name to change, and is in no need of the bin.
  const patch = async (id, changes) => {
    await call(await accessToken(), `${FILES}/${encodeURIComponent(id)}`, json('PATCH', changes));
  };
  const rename = (id, name) => patch(id, { name });
  const trash = (id) => patch(id, { trashed: true });

  /** The file's bytes, null when the Drive no longer holds it. */
  async function read(id) {
    const file = await call(await accessToken(), `${FILES}/${encodeURIComponent(id)}?alt=media`);
    return file && Buffer.from(await file.arrayBuffer());
  }

  return { linked, link, unlink, put, rename, trash, read };
}

export function addDriveRoutes(r, drive) {
  const admin = { auth: 'admin' };
  const driveJson = (d) => (d ? { email: d.email, folderId: d.folder_id, linkedAt: d.linked_at } : null);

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
    'DELETE',
    '/api/admin/drive',
    async () => {
      await drive.unlink();
      return { ok: true };
    },
    admin,
  );
}
