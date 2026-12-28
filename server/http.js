import fs from 'node:fs';
import path from 'node:path';

export class HttpError extends Error {
  constructor(status, code, extra = {}) {
    super(code);
    this.status = status;
    this.code = code;
    this.extra = extra;
  }
}

export class Router {
  constructor() {
    this.routes = [];
  }
  /** [bodyLimit]: for a route whose body is larger than the others', in bytes. */
  add(method, pattern, handler, { auth = 'user', bodyLimit } = {}) {
    const keys = [];
    const re = new RegExp(
      '^' + pattern.replace(/:(\w+)/g, (_, k) => (keys.push(k), '([^/]+)')) + '/?$',
    );
    this.routes.push({ method, pattern, re, keys, handler, auth, bodyLimit });
    return this;
  }
  match(method, pathname) {
    let pathMatched = false;
    for (const r of this.routes) {
      const m = r.re.exec(pathname);
      if (!m) continue;
      pathMatched = true;
      if (r.method !== method) continue;
      try {
        return { route: r, params: Object.fromEntries(r.keys.map((k, i) => [k, decodeURIComponent(m[i + 1])])) };
      } catch {
        throw new HttpError(400, 'invalid'); // malformed percent-escape
      }
    }
    return pathMatched ? { methodNotAllowed: true } : null;
  }
}

export function readJson(req, limit = 2 * 1024 * 1024) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      // Past the limit nothing more is kept. The connection stays open for the 413 answer, which
      // closes it (see the request handler).
      if (size > limit) {
        chunks.length = 0;
        reject(new HttpError(413, 'too_large'));
      } else chunks.push(c);
    });
    req.on('end', () => {
      if (size > limit) return;
      if (!chunks.length) return resolve({});
      try {
        const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        resolve(body && typeof body === 'object' ? body : {});
      } catch {
        reject(new HttpError(400, 'invalid_json'));
      }
    });
    req.on('error', reject);
  });
}

export const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

export function str(v, { min = 0, max = 200, field }) {
  if (typeof v !== 'string') throw new HttpError(400, 'invalid', { field });
  const s = v.trim();
  if (s.length < min || s.length > max) throw new HttpError(400, 'invalid', { field });
  return s;
}
/** The file a body carries in base64; empty for anything else. */
export const fileBytes = (v) => (typeof v === 'string' ? Buffer.from(v, 'base64') : Buffer.alloc(0));
export const JPEG_START = Buffer.from([0xff, 0xd8, 0xff]);
export const startsWith = (bytes, start) => bytes.subarray(0, start.length).equals(start);
export function int(v, min, max, field) {
  const n = Number(v);
  if (!Number.isInteger(n) || n < min || n > max) throw new HttpError(400, 'invalid', { field });
  return n;
}

// Flutter web needs WebAssembly (CanvasKit), blob workers, inline styles and a <base> tag. It downloads
// fallback fonts (glyphs missing from the app's own fonts) from Google Fonts when online.
// [hsts]: the site is reached over HTTPS only (behind a proxy that terminates it); browsers then
// refuse plain HTTP for a year. Never sent otherwise: a server on the home network may use plain HTTP.
// [picker]: Google's folder picker, which an administrator opens to choose the Drive folder.
export function securityHeaders({ google = false, picker = false, hsts = false } = {}) {
  // Google Identity Services (sign-in button and popup) needs its script, iframe, styles and XHR endpoint.
  const gsi = 'https://accounts.google.com/gsi/';
  // The picker's loader and its scripts, then the picker itself in a frame.
  const pickerScripts = picker ? ' https://apis.google.com' : '';
  const pickerFrame = picker ? ' https://docs.google.com' : '';
  const csp = [
    "default-src 'self'",
    'img-src \'self\' data: blob:',
    `style-src 'self' 'unsafe-inline'${google ? ` ${gsi}` : ''}`,
    `script-src 'self' 'wasm-unsafe-eval'${google ? ` ${gsi}client` : ''}${pickerScripts}`,
    'font-src \'self\' data: https://fonts.gstatic.com',
    `connect-src 'self' https://fonts.gstatic.com${google ? ` ${gsi}` : ''}`,
    ...(google ? [`frame-src ${gsi}${pickerFrame}`] : []),
    "worker-src 'self' blob:",
    "base-uri 'self'",
    "form-action 'self'",
    "frame-ancestors 'none'",
  ].join('; ');
  return {
    'Content-Security-Policy': csp,
    'X-Content-Type-Options': 'nosniff',
    // Google Identity Services checks the page's origin from the Referer it receives.
    'Referrer-Policy': google ? 'strict-origin-when-cross-origin' : 'same-origin',
    'X-Frame-Options': 'DENY',
    // The Google sign-in popup must keep a reference to its opener.
    'Cross-Origin-Opener-Policy': google ? 'same-origin-allow-popups' : 'same-origin',
    ...(hsts ? { 'Strict-Transport-Security': 'max-age=31536000' } : {}),
  };
}

export const SECURITY_HEADERS = securityHeaders();

export function sendJson(res, status, body, headers = {}) {
  const data = JSON.stringify(body);
  res.writeHead(status, {
    ...SECURITY_HEADERS,
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    ...headers,
  });
  res.end(data);
}

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.otf': 'font/otf',
  '.woff2': 'font/woff2',
  '.ttf': 'font/ttf',
  '.wasm': 'application/wasm',
  '.mjs': 'text/javascript; charset=utf-8',
  '.map': 'application/json; charset=utf-8',
  '.bin': 'application/octet-stream',
  '.txt': 'text/plain; charset=utf-8',
};

/** Serve a file from root; unknown paths fall back to index.html (single-page app). */
export function serveStatic(root, req, res, pathname, headers = {}) {
  if (serveFile(root, req, res, pathname, headers)) return true;
  return path.extname(pathname) === '' && serveFile(root, req, res, '/', headers);
}

function serveFile(root, req, res, pathname, headers) {
  let rel;
  try {
    rel = decodeURIComponent(pathname);
  } catch {
    rel = '/';
  }
  if (rel.endsWith('/')) rel += 'index.html';
  const file = path.resolve(root, '.' + path.posix.normalize(rel));
  if (!file.startsWith(path.resolve(root) + path.sep)) return false;
  let stat;
  try {
    stat = fs.statSync(file);
  } catch {
    return false;
  }
  if (!stat.isFile()) return false;
  // Without a validator a browser downloads the whole app (5.5 MB compressed) at every opening.
  // Weak, as the proxy compresses the body; a deploy rebuilds every file, so their dates change.
  const etag = `W/"${stat.size.toString(16)}-${Math.floor(stat.mtimeMs).toString(16)}"`;
  const lastModified = stat.mtime.toUTCString();
  const validators = { 'Cache-Control': 'no-cache', ETag: etag, 'Last-Modified': lastModified };
  if (notModified(req, etag, stat.mtimeMs)) {
    res.writeHead(304, { ...SECURITY_HEADERS, ...validators, ...headers });
    res.end();
    return true;
  }
  const ext = path.extname(file).toLowerCase();
  res.writeHead(200, {
    ...SECURITY_HEADERS,
    'Content-Type': MIME[ext] ?? 'application/octet-stream',
    'Content-Length': stat.size,
    ...validators,
    ...headers,
  });
  if (req.method === 'HEAD') res.end();
  else fs.createReadStream(file).pipe(res);
  return true;
}

// RFC 9110 §13.1: If-None-Match, when sent, decides alone; its comparison is weak.
function notModified(req, etag, mtimeMs) {
  const noneMatch = req.headers['if-none-match'];
  if (noneMatch !== undefined) {
    const tag = etag.replace(/^W\//, '');
    return noneMatch.split(',').some((t) => t.trim() === '*' || t.trim().replace(/^W\//, '') === tag);
  }
  // The same date only, not an earlier one: a rollback serves files older than the browser's.
  return Date.parse(req.headers['if-modified-since'] ?? '') === Math.floor(mtimeMs / 1000) * 1000;
}
