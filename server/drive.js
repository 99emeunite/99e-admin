import crypto from 'node:crypto';
import { HttpError } from './http.js';
import { createGoogleAccount, json, revokeUnused } from './google-account.js';

const SCOPE = 'https://www.googleapis.com/auth/drive.file';
const FILES = 'https://www.googleapis.com/drive/v3/files';
const UPLOAD = 'https://www.googleapis.com/upload/drive/v3/files';
const FOLDER_TYPE = 'application/vnd.google-apps.folder';

// A slash would read as a folder in what is downloaded from the Drive.
export const inFileName = (s) => s.replace(/[/\\\u0000-\u001f]/g, ' ');

/**
 * The Google Drive an administrator linked. [google] is null on a server that cannot exchange a
 * code (no client secret): no Drive is linked there. [folderName] names the app's folder in it: qa
 * and prod may be linked to the same account.
 */
export function createDrive(db, { google, fetchDrive, folderName }) {
  const linked = () => db.prepare('SELECT email, refresh_token, folder_id, folder_name, linked_at, backed_up_at FROM drive').get();

  const { call, accept, accessToken, accessLost } = createGoogleAccount({ google, fetchApi: fetchDrive, api: 'drive', scopes: [SCOPE], linked });
  const fileUrl = (id, params = {}) => `${FILES}/${encodeURIComponent(id)}?${new URLSearchParams(params)}`;
  // Null once it is gone from the Drive, or in its bin.
  const standing = async (accessToken, id, fields) => {
    const file = await (await call(accessToken, fileUrl(id, { fields: `trashed,${fields}` })))?.json();
    return file && !file.trashed ? file : null;
  };
  // Null in a parent the Drive no longer holds.
  const createFolder = async (accessToken, folder) =>
    (await (await call(accessToken, `${FILES}?fields=id`, json('POST', { ...folder, mimeType: FOLDER_TYPE })))?.json())?.id ?? null;

  // The same account linked again keeps its folder, unless it is gone from its Drive.
  async function link(code) {
    const account = await accept(code);
    const before = linked();
    // Their files are in the Drive linked: another account's would not show them.
    if (before && !account.same && db.prepare('SELECT 1 FROM receipts UNION ALL SELECT 1 FROM attestations WHERE drive_file_id IS NOT NULL UNION ALL SELECT 1 FROM article_images UNION ALL SELECT 1 FROM cu_documents').get()) throw new HttpError(409, 'drive_in_use');
    const kept = account.same ? await standing(account.accessToken, before.folder_id, 'name') : null;
    const folder = kept ? { id: before.folder_id, name: kept.name } : { id: await createFolder(account.accessToken, { name: folderName }), name: folderName };
    db.prepare('INSERT OR REPLACE INTO drive (id, email, refresh_token, folder_id, folder_name, linked_at) VALUES (1, ?, ?, ?, ?, ?)').run(
      account.email,
      account.refreshToken,
      folder.id,
      folder.name,
      Date.now(),
    );
    if (before && !account.same) await revokeUnused(db, google, before);
  }

  async function unlink() {
    const before = linked();
    if (!before) return;
    db.exec('DELETE FROM drive');
    if (google) await revokeUnused(db, google, before);
  }

  const gone = () => new HttpError(409, 'drive_folder_gone');

  /**
   * Makes [folderId], a folder an administrator picked in Google's window, the one the files
   * go in, and moves there what the app put in the one before. The picker opens the folder to the app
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
  async function findFolder(token, parent, key, value) {
    const q = `'${parent}' in parents and appProperties has { key='${key}' and value='${value}' } and trashed = false`;
    const found = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id)' })}`);
    return found ? (await found.json()).files[0]?.id : undefined;
  }
  async function folderIn(token, parent, key, value, name) {
    const id = (await findFolder(token, parent, key, value)) ?? (await createFolder(token, { name, parents: [parent], appProperties: { [key]: value } }));
    if (!id) throw gone();
    return id;
  }
  // The years' folders were first made beside where « Compta » is now.
  async function bringYears(token, compta) {
    const root = linked().folder_id;
    const q = `'${root}' in parents and trashed = false`;
    const inside = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id,appProperties)', pageSize: '1000' })}`);
    if (!inside) throw gone();
    for (const { id, appProperties } of (await inside.json()).files) {
      if (appProperties?.year) await call(token, fileUrl(id, { addParents: compta, removeParents: root }), json('PATCH', {}));
    }
  }
  // In « Compta », the scout year's folder (« 2026-2027 », or « Sans date » for [startYear] null),
  // then the section's in it.
  async function receiptFolder(token, section, startYear) {
    const compta = await folderIn(token, linked().folder_id, 'module', 'compta', 'Compta');
    const value = String(startYear ?? 'none');
    // Before any year is made there, so that none is ever in both places, even after a move cut short.
    if (!(await findFolder(token, compta, 'year', value))) await bringYears(token, compta);
    const year = await folderIn(token, compta, 'year', value, startYear === null ? 'Sans date' : `${startYear}-${startYear + 1}`);
    return folderIn(token, year, 'section', String(section.id), section.name);
  }

  /**
   * Puts [file] ({ name, type, bytes }) in the folder of [section] ({ id, name }) for the scout year
   * starting in [startYear] (null: no date); its id in the Drive.
   */
  async function putReceipt(section, startYear, file) {
    const token = await accessToken();
    return upload(token, await receiptFolder(token, section, startYear), file);
  }
  /** Puts [file], as putReceipt() does, in the folder of the attestations of [year]; its id in the Drive. */
  async function putAttestation(year, file) {
    const token = await accessToken();
    const attestations = await folderIn(token, linked().folder_id, 'module', 'attestations', 'Attestations');
    return upload(token, await folderIn(token, attestations, 'year', String(year), String(year)), file);
  }
  /** Puts [file], as putReceipt() does, in the folder of the articles of [section] ({ id, name }); its id in the Drive. */
  async function putArticleImage(section, file) {
    const token = await accessToken();
    const articles = await folderIn(token, linked().folder_id, 'module', 'articles', 'articles');
    return upload(token, await folderIn(token, articles, 'section', String(section.id), section.name), file);
  }
  // In « CU », the folder of the scout year starting in [startYear] (« 2026-2027 »).
  async function cuFolder(token, startYear) {
    const cu = await folderIn(token, linked().folder_id, 'module', 'cu', 'CU');
    return folderIn(token, cu, 'year', String(startYear), `${startYear}-${startYear + 1}`);
  }
  /** Puts [file], as putReceipt() does, in the folder of the councils of the scout year starting in [startYear]; its id in the Drive. */
  async function putCuDocument(startYear, file) {
    const token = await accessToken();
    return upload(token, await cuFolder(token, startYear), file);
  }
  // Their folder rather than each file: a hundred calls or more would outlast the app's wait.
  async function trashAttestations(year) {
    const attestations = await findFolder(await accessToken(), linked().folder_id, 'module', 'attestations');
    const folder = attestations && (await findFolder(await accessToken(), attestations, 'year', String(year)));
    if (folder) await trash(folder);
  }
  const backupFolder = (token) => folderIn(token, linked().folder_id, 'module', 'backups', 'Sauvegardes');
  /** Puts [file], as putReceipt() does, in the folder of the database's backups; its id in the Drive. */
  async function putBackup(file) {
    const token = await accessToken();
    return upload(token, await backupFolder(token), file);
  }
  /** The backups in the Drive: { id, name }. */
  async function backups() {
    const token = await accessToken();
    const q = `'${await backupFolder(token)}' in parents and trashed = false`;
    const inside = await call(token, `${FILES}?${new URLSearchParams({ q, fields: 'files(id,name)', pageSize: '1000' })}`);
    if (!inside) throw gone();
    return (await inside.json()).files;
  }
  async function upload(token, parent, file) {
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

  // Names the file [name] and moves it into the folder [folderOf] gives, from wherever it is; a file
  // someone removed from the Drive has neither name nor folder to change.
  async function moveTo(id, name, folderOf) {
    const token = await accessToken();
    const file = await standing(token, id, 'parents');
    if (!file) return;
    const parent = await folderOf(token);
    const moves = file.parents.length === 1 && file.parents[0] === parent ? {} : { addParents: parent, removeParents: file.parents.join(',') };
    await call(token, fileUrl(id, moves), json('PATCH', { name }));
  }
  /** Names the file [name] and moves it where putReceipt() would put it now. */
  const place = (id, section, startYear, name) => moveTo(id, name, (token) => receiptFolder(token, section, startYear));
  /** Names the file [name] and moves it where putCuDocument() would put it now. */
  const placeCuDocument = (id, startYear, name) => moveTo(id, name, (token) => cuFolder(token, startYear));
  // One someone removed has no name to change.
  const rename = async (id, name) => {
    await call(await accessToken(), fileUrl(id), json('PATCH', { name }));
  };
  // One someone removed is in no need of the bin.
  const trash = async (id) => {
    await call(await accessToken(), fileUrl(id), json('PATCH', { trashed: true }));
  };

  /** The file's bytes, null when the Drive no longer holds it. */
  async function read(id) {
    const file = await call(await accessToken(), fileUrl(id, { alt: 'media' }));
    return file && Buffer.from(await file.arrayBuffer());
  }

  return { linked, accessLost, link, unlink, choose, putReceipt, putAttestation, putArticleImage, putCuDocument, putBackup, backups, place, placeCuDocument, rename, trash, trashAttestations, read };
}

/** [backsUp]: whether this server copies its database to the Drive. */
export function addDriveRoutes(r, drive, { backsUp }) {
  const admin = { auth: 'admin' };
  // [accessLost] is asked of Google by the page alone: an account just linked, or written to, gives access.
  const driveJson = (accessLost = false) => {
    const d = drive.linked();
    return d
      ? {
          email: d.email,
          folderId: d.folder_id,
          folderName: d.folder_name,
          linkedAt: d.linked_at,
          backup: backsUp ? { at: d.backed_up_at } : null,
          accessLost,
        }
      : null;
  };

  r.add('GET', '/api/admin/drive', async () => ({ drive: driveJson(await drive.accessLost()) }), admin);
  r.add(
    'POST',
    '/api/admin/drive',
    async (ctx) => {
      await drive.link(ctx.body.code);
      return { drive: driveJson() };
    },
    admin,
  );
  r.add(
    'PATCH',
    '/api/admin/drive',
    async (ctx) => {
      await drive.choose(ctx.body.folderId);
      return { drive: driveJson() };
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
