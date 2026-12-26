import { HttpError } from './http.js';

/**
 * What an administrator lets the app do on a Google account, through the API named [api] (« drive »),
 * which starts the codes of its errors: [scope], and the lasting grant kept with the account.
 * [linked] gives that account ({ email, refresh_token }), if any; [google] is null on a server that
 * cannot exchange a code (no client secret).
 */
export function createGoogleAccount({ google, fetchApi, api, scope, linked }) {
  // Null for what the account does not hold (any more). Google refuses (403) every call of a Google
  // Cloud project where the API is not enabled.
  async function call(accessToken, url, init = {}) {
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
    if (res.status === 404) return null;
    if (!res.ok) {
      const answer = await res.text().catch(() => '');
      console.error(`Google's ${api} API answered ${res.status}: ${answer}`);
      // Google's reasons for an API the project has not enabled, old and new.
      if (res.status === 403 && /"(SERVICE_DISABLED|accessNotConfigured)"/.test(answer)) throw new HttpError(503, `${api}_api_disabled`);
      throw new HttpError(503, `${api}_unavailable`);
    }
    return res;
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
    if (!String(granted.scope).split(' ').includes(scope)) throw new HttpError(400, `${api}_not_granted`);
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

  return { call, accept, accessToken };
}

export const json = (method, body) => ({ method, headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
