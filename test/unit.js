// The unit the Compta's tests keep the books of, on a server of its own.
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { line, csv, mowgli, baloo, kaa, raksha, hathi } from './desk-file.js';

const bagheera = { 'ID Membre': '1000006', 'Membre : Nom': 'Panthère', 'Membre : Prénom': 'Bagheera' };

// The meute: Baloo leads it, Raksha is one of its animateurs, Mowgli a cub. Kaa leads the troupe.
// Hathi and Bagheera are the unit staff.
export const UNIT = [
  line(mowgli, 'meute'),
  line(baloo, 'meute', 'Animateur responsable'),
  line(raksha, 'meute', 'Animateur'),
  line(kaa, 'troupe', 'Animateur responsable'),
  line(hathi, 'unit', "Animateur d'unité"),
  line(bagheera, 'unit', "Equipier d'unité"),
];

/** The unit on a server of its own, added to [servers] for the caller to close; [config] over the server's. */
export async function startUnit(servers, config = {}) {
  const db = openDb(':memory:');
  const app = createApp({ db, config: { webDir: '/nonexistent', ...config } });
  const server = http.createServer(app);
  servers.push(server);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = async (path, { method = 'GET', body, token, key } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: {
        ...(body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(key ? { 'Idempotency-Key': key } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    return { status: res.status, data: await res.json() };
  };
  const register = (body) => call('/api/auth/register', { method: 'POST', body: { password: 'correct horse', ...body } });
  const admin = (await register({ email: 'akela@example.be', name: 'Akela' })).data.token;
  const year = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2026 } })).data;
  const importDesk = (file, yearId = year.id) =>
    call('/api/members/desk-import', { method: 'POST', token: admin, body: { file: Buffer.from(file).toString('base64'), yearId, apply: true } });
  await importDesk(csv(...UNIT));

  const sections = Object.fromEntries(
    (await call('/api/members', { token: admin })).data.sections.map((s) => [s.branch, s.id]),
  );
  const people = async (branch) => (await call(`/api/members/sections/${sections[branch]}`, { token: admin })).data.people;
  const personId = async (branch, firstName) => (await people(branch)).find((p) => p.firstName === firstName).id;

  // Each member signs up with an invite, and an administrator links the account to them.
  const tokens = {};
  for (const [branch, firstName] of [['louveteaux', 'Mowgli'], ['louveteaux', 'Baloo'], ['louveteaux', 'Raksha'], ['eclaireurs', 'Kaa'], ['staff', 'Hathi'], ['staff', 'Bagheera']]) {
    const inviteCode = (await call('/api/admin/invites', { method: 'POST', token: admin })).data.code;
    const made = await register({ email: `${firstName.toLowerCase()}@example.be`, name: firstName, inviteCode });
    tokens[firstName] = made.data.token;
    await call(`/api/admin/people/${await personId(branch, firstName)}`, {
      method: 'PATCH',
      token: admin,
      body: { userId: made.data.user.id },
    });
  }
  const designate = async (branch, firstName, treasurer = true) =>
    call(`/api/admin/sections/${sections[branch]}/people/${await personId(branch, firstName)}`, {
      method: 'PATCH',
      token: admin,
      body: { treasurer },
    });
  const compta = async (firstName) => (await call('/api/compta', { token: tokens[firstName] })).data;
  return { db, app, base, call, admin, year, importDesk, sections, people, designate, compta, tokens };
}
