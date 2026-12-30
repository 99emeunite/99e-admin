import { HttpError } from './http.js';

/**
 * What an administrator lets the app do on a Google account, through the API named [api] (« drive »,
 * « calendar »), which starts the codes of its errors: [scopes], and the lasting grant kept with the account.
 * [linked] gives that account ({ email, refresh_token }), if any; [google] is null on a server that
 * cannot exchange a code (no client secret).
 */
export function createGoogleAccount({ google, fetchApi, api, scopes, linked }) {
  // Null for what the account does not hold (any more), by the statuses [absent]: the Calendar answers
  // 410 for an event deleted already. Google refuses (403) every call of a Google Cloud project where
  // the API is not enabled.
  async function call(accessToken, url, init = {}, absent = [404, 410]) {
    let res;
    try {
      res = await fetchApi(url, {
        ...init,
        headers: { ...init.headers, Authorization: `Bearer ${accessToken}` },
        signal: AbortSignal.timeout(20_000),
      });
    } catch {
      throw new HttpError(503, `${api}_unavailable`);
    }
    if (absent.includes(res.status)) return null;
    if (!res.ok) {
      const answer = await res.text().catch(() => '');
      console.error(`Google's ${api} API answered ${res.status}: ${answer}`);
      // Google's reasons for an API the project has not enabled, old and new.
      if (res.status === 403 && /"(SERVICE_DISABLED|accessNotConfigured)"/.test(answer)) throw new HttpError(503, `${api}_api_disabled`);
      throw new HttpError(503, `${api}_unavailable`);
    }
    return res;
  }

  /** Every item of a list Google gives page by page; null as for [call]. */
  async function callAll(accessToken, url, params) {
    const items = [];
    let pageToken;
    do {
      const query = new URLSearchParams({ ...params, ...(pageToken ? { pageToken } : {}) });
      const res = await call(accessToken, `${url}?${query}`);
      if (!res) return null;
      const page = await res.json();
      items.push(...page.items);
      pageToken = page.nextPageToken;
    } while (pageToken);
    return items;
  }

  // Google gives a lasting grant with the account's first consent only: without one, the grant kept
  // from then still stands.
  async function accept(code) {
    if (!google) throw new HttpError(404, 'not_found');
    const granted = await google.exchangeCode(code);
    if (!granted) throw new HttpError(400, 'invalid_google_token');
    // A session ends on a 401: this one is the administrator's, whatever Google's token is worth.
    const account = await google.verify(granted.id_token).catch((err) => {
      throw err.status === 401 ? new HttpError(400, err.code) : err;
    });
    const given = String(granted.scope).split(' ');
    if (!scopes.every((scope) => given.includes(scope))) throw new HttpError(400, `${api}_not_granted`);
    const before = linked();
    const same = before?.email === account.email;
    const refreshToken = granted.refresh_token ?? (same ? before.refresh_token : null);
    if (!refreshToken) throw new HttpError(409, `${api}_grant_missing`);
    return { email: account.email, accessToken: granted.access_token, refreshToken, same };
  }

  let access = null;
  async function accessToken() {
    const account = linked();
    if (!account || !google) throw new HttpError(409, `${api}_not_linked`);
    if (access?.grant === account.refresh_token && Date.now() < access.until) return access.token;
    const granted = await google.refresh(account.refresh_token);
    if (!granted) throw new HttpError(409, `${api}_access_lost`);
    // A minute short of its life, for the call that starts with it to end with it.
    access = { grant: account.refresh_token, token: granted.access_token, until: Date.now() + (granted.expires_in - 60) * 1000 };
    return access.token;
  }

  /** Whether Google refuses the grant kept, and not only fails to answer. */
  const accessLost = () =>
    accessToken().then(
      () => false,
      (err) => err.code === `${api}_access_lost`,
    );

  return { call, callAll, accept, accessToken, accessLost };
}

/**
 * Takes back the grant of [account], a linked one its table no longer holds. Google forgets with it
 * whatever else the same account lets the app do: it stands while the Drive, the calendar or the
 * meetings are still linked to that account.
 */
export async function revokeUnused(db, google, account) {
  const others = 'SELECT email FROM drive UNION ALL SELECT email FROM calendar UNION ALL SELECT email FROM meetings_calendar';
  if (db.prepare(`SELECT 1 FROM (${others}) WHERE email = ?`).get(account.email)) return;
  await google.revoke(account.refresh_token);
}

export const json = (method, body) => ({ method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
