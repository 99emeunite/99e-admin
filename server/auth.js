import crypto from 'node:crypto';
import { promisify } from 'node:util';
import { HttpError } from './http.js';

const scrypt = promisify(crypto.scrypt);
const PARAMS = { N: 16384, r: 8, p: 1 };
const KEYLEN = 64;

export async function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const key = await scrypt(password.normalize('NFKC'), salt, KEYLEN, { ...PARAMS, maxmem: 64 * 1024 * 1024 });
  return `scrypt$${PARAMS.N}$${PARAMS.r}$${PARAMS.p}$${salt.toString('base64')}$${key.toString('base64')}`;
}

export async function verifyPassword(password, stored) {
  const parts = String(stored).split('$');
  if (parts.length !== 6 || parts[0] !== 'scrypt') return false;
  const [, N, r, p, saltB64, keyB64] = parts;
  const expected = Buffer.from(keyB64, 'base64');
  const key = await scrypt(password.normalize('NFKC'), Buffer.from(saltB64, 'base64'), expected.length, {
    N: +N,
    r: +r,
    p: +p,
    maxmem: 64 * 1024 * 1024,
  });
  return crypto.timingSafeEqual(key, expected);
}

/** Call inside a transaction. Signs the account out everywhere, but for the session [kept], and voids the links e-mailed to reset its password. */
export function setPassword(db, userId, hash, kept = '') {
  db.prepare('UPDATE users SET password_hash = ? WHERE id = ?').run(hash, userId);
  db.prepare('DELETE FROM sessions WHERE user_id = ? AND token_hash <> ?').run(userId, kept);
  db.prepare('DELETE FROM password_resets WHERE user_id = ?').run(userId);
}

/** For what stays the account owner's alone when an administrator is signed in as them. */
export function refuseImpersonated(user) {
  if (user.opened_from !== null) throw new HttpError(403, 'impersonated');
}

/**
 * SQL, of an account u: whether someone can sign in to it. The one an administrator opened for a
 * member who had none has neither a password nor a Google, until that member's invite hands it over.
 */
export const SIGNS_IN = `(u.password_hash <> '' OR EXISTS (SELECT 1 FROM google_identities WHERE user_id = u.id))`;

// Used to spend the same time when the e-mail is unknown.
let dummyHash = null;
export async function dummyVerify(password) {
  dummyHash ??= await hashPassword('dummy-password-for-timing');
  await verifyPassword(password, dummyHash);
  return false;
}

export const newToken = () => crypto.randomBytes(32).toString('base64url');
export const hashToken = (token) => crypto.createHash('sha256').update(token).digest('hex');

const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O/1/I
export function readableCode(length = 10) {
  const bytes = crypto.randomBytes(length);
  let out = '';
  for (const b of bytes) out += ALPHABET[b % ALPHABET.length];
  return out;
}

/** Fixed-window rate limiter kept in memory. */
export class RateLimiter {
  constructor({ max, windowMs }) {
    this.max = max;
    this.windowMs = windowMs;
    this.hits = new Map();
  }
  hit(key, now = Date.now()) {
    const entry = this.hits.get(key);
    if (!entry || now - entry.start > this.windowMs) {
      this.hits.set(key, { start: now, count: 1 });
      if (this.hits.size > 10_000) this.prune(now);
      return true;
    }
    entry.count += 1;
    return entry.count <= this.max;
  }
  reset(key) {
    this.hits.delete(key);
  }
  prune(now = Date.now()) {
    for (const [k, v] of this.hits) if (now - v.start > this.windowMs) this.hits.delete(k);
  }
}

// The numbers of Keycloak's brute force detection (failure factor 10, wait increment 60 s, max wait
// 900 s, failure reset time 12 h): never locked for longer than 15 minutes.
const TRIES_PER_STEP = 10;
const STEP_MS = 60_000;
const MAX_WAIT_MS = 15 * 60_000;
const FORGET_MS = 12 * 3600_000;

/** Password tries on one account, from any address: every 10th makes it wait one more minute. */
export class AccountThrottle {
  tries = new Map();
  // Counts the try before the password is checked, so that tries sent together cannot all pass
  // while the first is being hashed; the right password then resets the count.
  hit(key, now = Date.now()) {
    let entry = this.tries.get(key);
    if (entry && now < entry.until) return false;
    if (!entry || now - entry.last >= FORGET_MS) {
      entry = { count: 0, last: now, until: 0 };
      this.tries.set(key, entry);
      if (this.tries.size > 10_000) this.prune(now);
    }
    entry.count += 1;
    entry.last = now;
    if (entry.count % TRIES_PER_STEP === 0) {
      entry.until = now + Math.min(MAX_WAIT_MS, (entry.count / TRIES_PER_STEP) * STEP_MS);
    }
    return true;
  }
  reset(key) {
    this.tries.delete(key);
  }
  prune(now = Date.now()) {
    for (const [k, v] of this.tries) if (now - v.last >= FORGET_MS) this.tries.delete(k);
  }
}
