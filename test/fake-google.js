// Google as the server reaches it: its token endpoint, its Drive and its Calendar, for the tests.
import crypto from 'node:crypto';
import { belgianTime } from '../server/calendar.js';

// ID tokens signed as in test/google.test.js.
const b64 = (v) => Buffer.from(typeof v === 'string' ? v : JSON.stringify(v)).toString('base64url');
const pair = crypto.generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk = { ...pair.publicKey.export({ format: 'jwk' }), kid: 'k1', alg: 'RS256' };
function idToken(email) {
  const payload = { iss: 'https://accounts.google.com', aud: 'client-1', sub: `sub-${email}`, email, email_verified: true, exp: Math.floor(Date.now() / 1000) + 3600 };
  const head = `${b64({ alg: 'RS256', kid: 'k1', typ: 'JWT' })}.${b64(payload)}`;
  return `${head}.${crypto.sign('RSA-SHA256', Buffer.from(head), pair.privateKey).toString('base64url')}`;
}

const DRIVE_FILE = 'https://www.googleapis.com/auth/drive.file';
const FOLDER_TYPE = 'application/vnd.google-apps.folder';
const json = (body, status = 200) => new Response(JSON.stringify(body), { status });
// Google answers an hour with its offset, whichever way it was given.
const dated = (when) =>
  when.dateTime && when.timeZone ? { ...when, dateTime: ['+01:00', '+02:00'].map((offset) => when.dateTime + offset).find((at) => belgianTime(new Date(at)) === when.dateTime.slice(0, 16)) } : when;
const answered = ([id, e]) => ({ id, ...e, start: dated(e.start), end: dated(e.end) });
// As Google's PATCH: what is given replaces what was there, field by field, and null takes a field away.
const patched = (before, given) =>
  Object.fromEntries(
    Object.entries({ ...before, ...given })
      .filter(([, v]) => v !== null)
      .map(([k, v]) => [k, typeof v === 'object' && typeof before?.[k] === 'object' && given[k] !== undefined ? patched(before[k], given[k]) : v]),
  );

/**
 * [codes]: what the popup's code stands for, by code: { email, scope, refreshToken }.
 * [files] is what the accounts' Drives hold, by id: { email, name, mimeType, parents, appProperties,
 * trashed, bytes }; an account reads its own only. [enabled] false: the Drive API refuses every call, as
 * in a project where it is not enabled; [down]: it fails every call, and so does the Calendar.
 * [calendars] is what the accounts' Calendars hold, by id: { email, summary, timeZone, events, byApp };
 * the lists come two items a page. The app opens only those it made, [byApp], but reads and writes the
 * events of all, and moves one from a calendar to another, unless it is a birthday.
 */
export function fakeGoogle(codes) {
  const google = { files: new Map(), calendars: new Map(), revoked: [], refreshed: 0, enabled: true };
  const grants = new Map(Object.values(codes).filter((c) => c.refreshToken).map((c) => [c.refreshToken, c.email]));

  google.token = async (url, init) => {
    const form = new URLSearchParams(init.body);
    if (url.endsWith('/revoke')) {
      google.revoked.push(form.get('token'));
      return json({});
    }
    if (form.get('grant_type') === 'refresh_token') {
      const email = grants.get(form.get('refresh_token'));
      if (!email || google.revoked.includes(form.get('refresh_token'))) return json({ error: 'invalid_grant' }, 400);
      google.refreshed++;
      return json({ access_token: `access-${email}`, expires_in: 3600 });
    }
    const grant = codes[form.get('code')];
    if (!grant) return json({ error: 'invalid_grant' }, 400);
    return json({
      id_token: idToken(grant.email),
      access_token: `access-${grant.email}`,
      scope: grant.scope ?? `openid email ${DRIVE_FILE}`,
      ...(grant.refreshToken ? { refresh_token: grant.refreshToken } : {}),
    });
  };

  const add = (file) => {
    const id = `file-${google.files.size + 1}`;
    google.files.set(id, { trashed: false, ...file });
    return id;
  };
  google.drive = async (url, init = {}) => {
    if (!google.enabled) {
      return json(
        {
          error: {
            code: 403,
            message: 'Google Drive API has not been used in project 1 before or it is disabled.',
            errors: [{ domain: 'usageLimits', reason: 'accessNotConfigured' }],
            status: 'PERMISSION_DENIED',
            details: [{ '@type': 'type.googleapis.com/google.rpc.ErrorInfo', reason: 'SERVICE_DISABLED', domain: 'googleapis.com' }],
          },
        },
        403,
      );
    }
    if (google.down) return json({ error: { code: 500, status: 'INTERNAL' } }, 500);
    const email = init.headers.Authorization.replace('Bearer access-', '');
    const { pathname, searchParams } = new URL(url);
    const own = (id) => (google.files.get(id)?.email === email ? google.files.get(id) : null);
    if (pathname === '/upload/drive/v3/files') {
      const boundary = /boundary=(.+)$/.exec(init.headers['Content-Type'])[1];
      const [, meta, media] = init.body.toString('latin1').split(`--${boundary}`);
      const { name, parents } = JSON.parse(Buffer.from(meta.split('\r\n\r\n')[1], 'latin1').toString('utf8'));
      if (!own(parents[0])) return json({}, 404);
      const [headers, ...content] = media.split('\r\n\r\n');
      return json({ id: add({ email, name, parents, mimeType: /Content-Type: (.+)/.exec(headers)[1], bytes: Buffer.from(content.join('\r\n\r\n').slice(0, -2), 'latin1') }) });
    }
    if (pathname === '/drive/v3/files' && init.method === 'POST') {
      const folder = JSON.parse(init.body);
      if (folder.parents && !own(folder.parents[0])) return json({}, 404);
      return json({ id: add({ email, ...folder }) });
    }
    if (pathname === '/drive/v3/files') {
      const [, parent, , key, value] = /^'(.+)' in parents( and appProperties has \{ key='(.+)' and value='(.+)' \})? and trashed = false$/.exec(searchParams.get('q'));
      if (!own(parent)) return json({}, 404);
      const found = [...google.files].filter(
        ([, f]) => f.email === email && f.parents?.[0] === parent && (!key || f.appProperties?.[key] === value) && !f.trashed,
      );
      return json({ files: found.map(([id, { name, appProperties }]) => ({ id, name, appProperties })) });
    }
    const id = pathname.split('/').at(-1);
    const file = own(id);
    if (!file) return json({}, 404);
    if (init.method === 'PATCH') {
      Object.assign(file, JSON.parse(init.body));
      if (searchParams.has('addParents')) {
        const leaving = searchParams.get('removeParents').split(',');
        file.parents = [...file.parents.filter((p) => !leaving.includes(p)), searchParams.get('addParents')];
      }
      return json({ id });
    }
    if (searchParams.get('alt') === 'media') return new Response(file.bytes);
    return json(Object.fromEntries(searchParams.get('fields').split(',').map((field) => [field, file[field]])));
  };

  google.calendar = async (url, init = {}) => {
    if (google.down) return json({ error: { code: 500, status: 'INTERNAL' } }, 500);
    const email = init.headers.Authorization.replace('Bearer access-', '');
    const { pathname, searchParams } = new URL(url);
    const page = (items) => {
      const from = Number(searchParams.get('pageToken') ?? 0);
      return json({ items: items.slice(from, from + 2), ...(items.length > from + 2 ? { nextPageToken: String(from + 2) } : {}) });
    };
    if (pathname === '/calendar/v3/users/me/calendarList') {
      return page([...google.calendars].filter(([, c]) => c.email === email).map(([id, { summary, summaryOverride }]) => ({ id, summary, summaryOverride })));
    }
    const [, , , , id, list, eventId, action] = pathname.split('/').map(decodeURIComponent);
    if (!id) {
      const made = `calendar-${google.calendars.size + 1}@group.calendar.google.com`;
      google.calendars.set(made, { email, ...JSON.parse(init.body), events: new Map(), byApp: true });
      return json({ id: made });
    }
    const calendar = google.calendars.get(id);
    if (calendar?.email !== email) return json({}, 404);
    if (!init.method && !list && !calendar.byApp) return json({ error: { code: 403, status: 'PERMISSION_DENIED' } }, 403);
    if (!init.method && eventId) return calendar.events.has(eventId) ? json(answered([eventId, calendar.events.get(eventId)])) : json({}, 404);
    if (!init.method && list === 'events') {
      const at = (when) => Date.parse(when.dateTime ?? `${when.date}T00:00:00Z`);
      const [min, max] = ['timeMin', 'timeMax'].map((bound) => searchParams.has(bound) && Date.parse(searchParams.get(bound)));
      return page(
        [...calendar.events]
          .map(answered)
          .filter((e) => (min === false || at(e.end) > min) && (max === false || at(e.start) < max))
          .sort((a, b) => at(a.start) - at(b.start)),
      );
    }
    if (action === 'move') {
      const event = calendar.events.get(eventId);
      const to = google.calendars.get(searchParams.get('destination'));
      if (!event || to?.email !== email) return json({}, 404);
      if (event.eventType === 'birthday') return json({ error: { code: 400, errors: [{ reason: 'eventTypeRestriction' }] } }, 400);
      calendar.events.delete(eventId);
      to.events.set(eventId, event);
    } else if (init.method === 'POST') {
      const event = JSON.parse(init.body);
      if (!/^[a-v0-9]{5,1024}$/.test(event.id)) return json({}, 400);
      if (calendar.events.has(event.id)) return json({}, 409);
      calendar.events.set(event.id, event);
    } else if (init.method) {
      if (!calendar.events.has(eventId)) return json({}, 404);
      if (init.method === 'PUT') calendar.events.set(eventId, JSON.parse(init.body));
      else if (init.method === 'PATCH') calendar.events.set(eventId, patched(calendar.events.get(eventId), JSON.parse(init.body)));
      else calendar.events.delete(eventId);
    }
    return init.method === 'DELETE' ? new Response(null, { status: 204 }) : json({ id: eventId ?? id });
  };

  /** The Drive of [email] as its owner browses it: the names under [parent], folders with a slash. */
  google.listed = (email, parent) =>
    [...google.files]
      .filter(([, f]) => f.email === email && f.parents?.[0] === parent && !f.trashed)
      .map(([, f]) => (f.mimeType === FOLDER_TYPE ? `${f.name}/` : f.name));
  /** The id of the folder at the end of [path], folder names from [parent] down. */
  google.folderAt = (email, parent, ...path) =>
    path.reduce((id, name) => [...google.files].find(([, f]) => f.email === email && f.parents?.[0] === id && f.name === name && !f.trashed)?.[0], parent);
  google.idOf = (name) => [...google.files].find(([, f]) => f.name === name)?.[0];
  /** A file [email] made in their Drive, not the app: its id. */
  google.made = (email, file) => add({ email, ...file });

  return google;
}

/** What createApp needs to reach [google] instead of Google. */
export const googleConfig = (google) => ({
  googleClientId: 'client-1',
  googleClientSecret: 'shh',
  googleKeys: async () => ({ keys: [jwk], maxAgeMs: 3_600_000 }),
  googleToken: google.token,
  googleDrive: google.drive,
  googleCalendar: google.calendar,
});
