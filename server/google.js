import crypto from 'node:crypto';
import { HttpError } from './http.js';

const JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
const TOKEN_URL = 'https://oauth2.googleapis.com/token';
const REVOKE_URL = 'https://oauth2.googleapis.com/revoke';
const ISSUERS = new Set(['https://accounts.google.com', 'accounts.google.com']);
const LEEWAY_S = 60;
const REFETCH_MIN_INTERVAL_MS = 60_000;

export async function fetchGoogleKeys() {
  const res = await fetch(JWKS_URL, { signal: AbortSignal.timeout(5000) });
  if (!res.ok) throw new Error(`JWKS request failed: ${res.status}`);
  const { keys } = await res.json();
  const match = /max-age=(\d+)/.exec(res.headers.get('cache-control') ?? '');
  return { keys: Array.isArray(keys) ? keys : [], maxAgeMs: match ? Number(match[1]) * 1000 : 0 };
}

const invalid = () => new HttpError(401, 'invalid_google_token');

export function createGoogleVerifier({
  clientId,
  clientSecret = null,
  fetchKeys = fetchGoogleKeys,
  fetchToken = globalThis.fetch,
  now = Date.now,
}) {
  let keys = [];
  let expiresAt = -Infinity;
  let lastRefetchAt = -Infinity;

  async function load() {
    let result;
    try {
      result = await fetchKeys();
    } catch {
      throw new HttpError(503, 'google_unavailable');
    }
    keys = result.keys ?? [];
    expiresAt = now() + (result.maxAgeMs ?? 0);
  }

  async function findKey(kid) {
    if (now() >= expiresAt) await load();
    let jwk = keys.find((k) => k.kid === kid);
    if (!jwk && now() - lastRefetchAt >= REFETCH_MIN_INTERVAL_MS) {
      lastRefetchAt = now();
      await load();
      jwk = keys.find((k) => k.kid === kid);
    }
    return jwk;
  }

  async function verify(idToken) {
    let header, claims, signature, signed;
    try {
      const parts = String(idToken).split('.');
      if (parts.length !== 3) throw new Error('parts');
      header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
      claims = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
      signature = Buffer.from(parts[2], 'base64url');
      signed = Buffer.from(`${parts[0]}.${parts[1]}`);
      if (!header || !claims || typeof header !== 'object' || typeof claims !== 'object') throw new Error('shape');
    } catch {
      throw invalid();
    }
    if (header.alg !== 'RS256' || typeof header.kid !== 'string') throw invalid();

    const jwk = await findKey(header.kid);
    if (!jwk) throw invalid();
    let ok = false;
    try {
      ok = crypto.verify('RSA-SHA256', signed, crypto.createPublicKey({ key: jwk, format: 'jwk' }), signature);
    } catch {
      ok = false;
    }
    if (!ok) throw invalid();

    if (!ISSUERS.has(claims.iss)) throw invalid();
    if (claims.aud !== clientId) throw invalid();
    if (typeof claims.exp !== 'number' || claims.exp + LEEWAY_S < now() / 1000) throw invalid();
    if (claims.email_verified !== true) throw invalid();
    if (typeof claims.sub !== 'string' || !claims.sub) throw invalid();
    if (typeof claims.email !== 'string' || !claims.email.trim()) throw invalid();

    return {
      sub: claims.sub,
      email: claims.email.trim().toLowerCase(),
      name: typeof claims.name === 'string' && claims.name ? claims.name : null,
    };
  }

  // Google answers 400 for a used, expired or forged code, and for an access taken back; anything
  // else is on its side.
  async function tokens(grant) {
    let res;
    try {
      res = await fetchToken(TOKEN_URL, {
        method: 'POST',
        body: new URLSearchParams({ client_id: clientId, client_secret: clientSecret, ...grant }),
        signal: AbortSignal.timeout(5000),
      });
    } catch {
      throw new HttpError(503, 'google_unavailable');
    }
    if (res.status >= 400 && res.status < 500) return null;
    if (!res.ok) throw new HttpError(503, 'google_unavailable');
    return res.json().catch(() => null);
  }

  // A code from the web app's Google popup (GIS code client), exchanged for what the account
  // granted: its ID token, and the tokens of the other scopes asked for. Null for a code Google refuses.
  async function exchangeCode(code) {
    if (typeof code !== 'string' || !code) return null;
    // 'postmessage': what GIS's popup mode stands for in place of a redirect URI.
    return tokens({ code, redirect_uri: 'postmessage', grant_type: 'authorization_code' });
  }

  // A new access token from an account's lasting grant; null once the account took the grant back.
  const refresh = (refreshToken) => tokens({ refresh_token: refreshToken, grant_type: 'refresh_token' });

  // Takes back what an account granted, whichever of its tokens is given. Google may have forgotten
  // it already, or not answer: the account's owner can still remove the access from their side.
  async function revoke(token) {
    await fetchToken(REVOKE_URL, { method: 'POST', body: new URLSearchParams({ token }), signal: AbortSignal.timeout(5000) }).catch(() => {});
  }

  return { verify, exchangeCode, refresh, revoke };
}
