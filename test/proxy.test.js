import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';

let server;
after(() => server?.close());

// Behind Fly's proxy the client can send its own X-Forwarded-For; the proxy appends the real
// address. Rotating the first entry must not escape the login limit.
test('spoofed X-Forwarded-For entries do not bypass the login rate limit', async () => {
  server = http.createServer(createApp({ db: openDb(':memory:'), config: { webDir: '/nonexistent', trustProxy: true } }));
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const statuses = [];
  for (let i = 0; i < 12; i++) {
    const res = await fetch(`${base}/api/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': `10.0.0.${i}, 203.0.113.7` },
      body: JSON.stringify({ email: 'mum@example.be', password: 'guess-' + i }),
    });
    statuses.push(res.status);
  }
  assert.equal(statuses.at(-1), 429, `statuses: ${statuses.join(',')}`);
});
