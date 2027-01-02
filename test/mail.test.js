import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { fakeSmtp } from './fake-smtp.js';
import { startUnit } from './unit.js';
import { csv, kaa, line } from './desk-file.js';

const DAY = 86_400_000;
const servers = [];
after(() => servers.forEach((s) => s.close()));

/** A server that sends through [smtp], or none when null, and its administrator Akela. */
async function start(smtp, config = {}) {
  if (smtp) servers.push(smtp);
  const app = createApp({
    db: openDb(':memory:'),
    config: {
      webDir: '/nonexistent',
      ...(smtp ? { smtpHost: '127.0.0.1', smtpPort: smtp.port, mailFrom: '99e Admin <compta@99e.example>' } : {}),
      ...config,
    },
  });
  const server = http.createServer(app);
  servers.push(server);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const call = async (path, { method = 'GET', token } = {}) => {
    const res = await fetch(base + path, { method, headers: { Authorization: `Bearer ${token}` } });
    return { status: res.status, data: await res.json() };
  };
  const registered = await fetch(`${base}/api/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'akela@example.be', name: 'Akela', password: 'correct horse' }),
  });
  const admin = (await registered.json()).token;
  return {
    mail: async () => (await call('/api/admin/mail', { token: admin })).data,
    sendTest: () => call('/api/admin/mail/test', { method: 'POST', token: admin }),
  };
}

describe('The e-mails of the server', () => {
  test('an administrator sends themself a test e-mail: it arrives in the server’s name, and the page lists it', async () => {
    const smtp = await fakeSmtp();
    const { mail, sendTest } = await start(smtp);
    assert.deepEqual(await mail(), {
      mail: { host: '127.0.0.1', port: smtp.port, user: null, from: '99e Admin <compta@99e.example>', onlyTo: [] },
      emails: [],
    });

    const sent = await sendTest();
    assert.equal(sent.status, 201);
    assert.deepEqual(
      smtp.messages.map((m) => [m.from, m.to, m.headers.From, m.subject, m.text]),
      [
        [
          'compta@99e.example',
          ['akela@example.be'],
          '"99e Admin" <compta@99e.example>',
          'E-mail d’essai de 99e Admin',
          'Bonjour Akela,\r\n\r\nTu as demandé cet e-mail d’essai depuis le mode admin de 99e Admin : le serveur envoie bien ses e-mails.\r\n',
        ],
      ],
    );
    const { emails } = await mail();
    assert.deepEqual(sent.data, emails[0]);
    const [{ id, sentAt, ...listed }] = emails;
    assert.deepEqual(listed, { kind: 'test', to: ['akela@example.be'], subject: 'E-mail d’essai de 99e Admin', sentBy: 'Akela', error: null });
    assert.ok(Date.now() - sentAt < 60_000);
  });

  test('a server given no SMTP server sends no e-mail, and says so', async () => {
    const { mail, sendTest } = await start(null);
    assert.deepEqual(await mail(), { mail: null, emails: [] });
    const sent = await sendTest();
    assert.deepEqual([sent.status, sent.data], [409, { error: 'mail_off' }]);
  });

  test('a server for tests writes to its test addresses only: an e-mail to anyone else is refused, and none leaves', async () => {
    const smtp = await fakeSmtp();
    const { mail, sendTest } = await start(smtp, { mailOnlyTo: ['hathi@example.be', '@tests.example'] });
    assert.deepEqual((await mail()).mail.onlyTo, ['hathi@example.be', '@tests.example']);
    const sent = await sendTest();
    assert.deepEqual([sent.status, sent.data], [409, { error: 'mail_tests_only', emails: ['akela@example.be'] }]);
    assert.deepEqual(smtp.messages, []);
    assert.deepEqual(smtp.commands, []);
    assert.deepEqual((await mail()).emails, []);
  });

  test('a test address receives its e-mail, however its capitals are written, and so does any address of a test domain', async () => {
    for (const mailOnlyTo of [['Akela@Example.BE'], ['@example.be']]) {
      const smtp = await fakeSmtp();
      const { sendTest } = await start(smtp, { mailOnlyTo });
      assert.equal((await sendTest()).status, 201);
      assert.deepEqual(smtp.messages.map((m) => m.to), [['akela@example.be']]);
    }
  });

  test('an e-mail the SMTP server refuses is not sent, and is listed with the server’s answer', async () => {
    const smtp = await fakeSmtp({ refused: ['akela@example.be'] });
    const { mail, sendTest } = await start(smtp);
    const sent = await sendTest();
    assert.deepEqual([sent.status, sent.data], [503, { error: 'mail_unavailable' }]);
    assert.deepEqual(
      (await mail()).emails.map((e) => [e.to, e.error]),
      [[['akela@example.be'], 'SMTP: « 550 5.1.1 No such user here » to RCPT TO:<akela@example.be>']],
    );
  });

  test('with its SMTP server down, the e-mail is listed as not sent', async () => {
    const smtp = await fakeSmtp();
    const { mail, sendTest } = await start(smtp);
    await new Promise((r) => smtp.close(r));
    assert.equal((await sendTest()).status, 503);
    assert.match((await mail()).emails[0].error, /ECONNREFUSED/);
  });

  test('a server given an SMTP server and no address to send from does not start', () => {
    const config = { webDir: '/nonexistent', smtpHost: '127.0.0.1' };
    assert.throws(() => createApp({ db: openDb(':memory:'), config }), /MAIL_FROM/);
    assert.throws(() => createApp({ db: openDb(':memory:'), config: { ...config, mailFrom: '99e Admin' } }), /MAIL_FROM/);
  });
});

describe('An invite by e-mail', () => {
  const setup = (smtp) => ({ smtpHost: '127.0.0.1', smtpPort: smtp.port, mailFrom: '99e Admin <compta@99e.example>' });

  /** The unit, and the invite of an animateur who has no account yet, Chil, whose address in Desk is [email]. */
  async function startWithChil(config, email = 'chil@example.be') {
    const unit = await startUnit(servers, config);
    const chil = { ...kaa, 'ID Membre': '1000099', 'Membre : Nom': 'Vautour', 'Membre : Prénom': 'Chil', EMail: email };
    await unit.importDesk(csv(line(chil, 'meute', 'Animateur')));
    const id = (await unit.people('louveteaux')).find((p) => p.firstName === 'Chil').id;
    const invite = (body = { personId: id }) => unit.call('/api/admin/invites', { method: 'POST', token: unit.admin, body });
    return { ...unit, invite };
  }

  test('an animateur invited receives a link that holds their code, from the unit staff, the administrator not named; invited again, they receive the same code', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { base, call, invite } = await startWithChil(setup(smtp));
    const { status, data } = await invite();
    assert.equal(status, 201);
    assert.deepEqual(data.email, { to: 'chil@example.be', error: null });
    const until = new Date(data.expiresAt).toLocaleDateString('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' });
    const [mail] = smtp.messages;
    assert.deepEqual([mail.to, mail.subject], [['chil@example.be'], 'Ton invitation à rejoindre 99e Admin']);
    assert.deepEqual([mail.headers.From, mail.headers['Reply-To']], ['Staff d’unité de la 99ème <compta@99e.example>', undefined]);
    const code = `${data.code.slice(0, 5)} ${data.code.slice(5)}`;
    assert.equal(
      mail.text.replaceAll('\r\n', '\n'),
      `Bonjour Chil,

Le staff d’unité t’invite à rejoindre 99e Admin, l’application d’administration de la 99e unité scoute.

Pour créer ton compte, ouvre ce lien :
${base}/sign-in?invite=${data.code}

Ton code d’invitation y est déjà rempli. Si l’application te le demande : ${code}

Cette invitation sert une fois, jusqu’au ${until}, et relie ton compte à ta fiche de membre : ne la transmets à personne.

Pour toute question, réponds à cet e-mail.

Le staff d’unité de la 99ème

99ème Unité Mettewie Molenbeek
Rue du Bon Pasteur, 50 – 1080 Bruxelles
www.99eme.be – admin@99eme.be
`,
    );
    assert.ok(mail.html.includes(`<strong>${code}</strong>`));
    assert.ok(mail.html.includes(`<a href="${base}/sign-in?invite=${data.code}">`));
    assert.doesNotMatch(JSON.stringify([mail.headers, mail.text, mail.html]), /akela/i);

    const again = await invite();
    assert.deepEqual([again.status, again.data], [200, data]);
    assert.equal(smtp.messages.length, 2);
    assert.ok(smtp.messages[1].text.includes(code));

    const opened = await call('/api/auth/register', { method: 'POST', body: { email: 'chil@example.be', name: 'Chil', password: 'correct horse', inviteCode: code } });
    assert.equal(opened.status, 201);
  });

  test('the e-mail of an invite not answered yet is sent again with the same code, valid 14 days from then even once expired, or longer if it was', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { call, admin, invite } = await startWithChil(setup(smtp));
    const { code } = (await invite()).data;
    const post = (action) => call(`/api/admin/invites/${code}/${action}`, { method: 'POST', token: admin });
    const listed = async () => (await call('/api/admin/invites', { token: admin })).data.invites.find((i) => i.code === code);
    assert.deepEqual([(await listed()).emailedAt, (await listed()).sendable], [Date.now(), true]);

    t.mock.timers.tick(20 * DAY);
    const sent = await post('send');
    const expiresAt = Date.now() + 14 * DAY;
    assert.deepEqual([sent.status, sent.data], [200, { to: 'chil@example.be', expiresAt }]);
    assert.deepEqual([(await listed()).emailedAt, (await listed()).expiresAt], [Date.now(), expiresAt]);
    assert.equal(smtp.messages.length, 2);
    assert.ok(smtp.messages[1].text.includes(`/sign-in?invite=${code}`));
    assert.ok(smtp.messages[1].text.includes(new Date(expiresAt).toLocaleDateString('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' })));

    await post('extend');
    assert.equal((await post('send')).data.expiresAt, expiresAt + 14 * DAY);

    await call('/api/auth/register', { method: 'POST', body: { email: 'chil@example.be', name: 'Chil', password: 'correct horse', inviteCode: code } });
    assert.equal((await post('send')).status, 404);
    assert.equal(await listed(), undefined);
    assert.equal(smtp.messages.length, 3);
  });

  test('an animateur whose account an administrator opened before them is still sent their invite', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { call, admin, people, invite } = await startWithChil(setup(smtp));
    const chil = (await people('louveteaux')).find((p) => p.firstName === 'Chil').id;
    assert.equal((await call(`/api/admin/people/${chil}/impersonate`, { method: 'POST', token: admin })).status, 201);
    const { code, email } = (await invite()).data;
    assert.deepEqual(email, { to: 'chil@example.be', error: null });
    assert.equal((await call('/api/admin/invites', { token: admin })).data.invites.find((i) => i.code === code).sendable, true);
    assert.equal((await call(`/api/admin/invites/${code}/send`, { method: 'POST', token: admin })).status, 200);
    assert.equal(smtp.messages.length, 2);
  });

  test('no e-mail is sent again to an animateur without an address, for an invite in no one’s name, nor from a server that sends none', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const answers = async ({ call, admin, invite }, body) => {
      const { code } = (await invite(body)).data;
      const [{ sendable, emailedAt }] = (await call('/api/admin/invites', { token: admin })).data.invites;
      const { status, data } = await call(`/api/admin/invites/${code}/send`, { method: 'POST', token: admin });
      return [sendable, emailedAt, status, data.error];
    };
    const unreachable = await startWithChil(setup(smtp), '');
    assert.deepEqual(await answers(unreachable), [false, null, 409, 'invite_no_address']);
    assert.deepEqual(await answers(unreachable, {}), [false, null, 404, 'not_found']);
    assert.deepEqual(await answers(await startWithChil({})), [false, null, 409, 'mail_off']);
    assert.deepEqual(smtp.messages, []);
  });

  test('an animateur invited anew once their invite has expired holds one code, the new one', async (t) => {
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() });
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { call, admin, invite } = await startWithChil(setup(smtp));
    const first = (await invite()).data.code;
    t.mock.timers.tick(15 * DAY);
    const second = (await invite()).data.code;
    const codes = (await call('/api/admin/invites', { token: admin })).data.invites.map((i) => i.code);
    assert.ok(codes.includes(second));
    assert.ok(!codes.includes(first));
  });

  test('an administrator changes the text of the e-mail, which keeps its link and only fields that exist, the code never in the subject', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { base, call, admin, tokens, invite } = await startWithChil(setup(smtp));
    const PATH = '/api/admin/invites/template';
    const write = (body, token = admin) => call(PATH, { method: 'PATCH', token, body });
    const original = (await call(PATH, { token: admin })).data;
    assert.deepEqual({ subject: original.subject, body: original.body }, original.default);

    const saved = await write({ subject: 'Salut {prénom} !', body: 'Chil & **{nom}**, clique avant le {date limite} :\n\n{lien}' });
    assert.equal(saved.status, 200);
    assert.deepEqual((await call(PATH, { token: admin })).data, saved.data);
    assert.deepEqual(saved.data.default, original.default);
    const { data } = await invite();
    const [{ subject, text, html }] = smtp.messages;
    const link = `${base}/sign-in?invite=${data.code}`;
    assert.equal(subject, 'Salut Chil !');
    assert.match(text.replaceAll('\r\n', '\n'), /^Chil & Vautour, clique avant le \d\d\/\d\d\/\d{4} :\n\n/);
    assert.ok(text.includes(link));
    assert.ok(html.includes('<p>Chil &amp; <strong>Vautour</strong>, clique avant le '));
    assert.ok(html.includes(`<p><a href="${link}">${link}</a></p>`));

    const unknown = await write({ subject: 'Code {code}', body: '{lien} {totem}' });
    assert.deepEqual([unknown.status, unknown.data], [400, { error: 'invite_template_fields', fields: ['code', 'totem'] }]);
    assert.deepEqual((await write({ subject: 'Bienvenue', body: '{code}' })).data, { error: 'invite_template_link' });
    assert.equal((await write(original.default, tokens.Hathi)).status, 403);
  });

  test('behind its HTTPS proxy, the server gives the HTTPS address of the application', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { base, invite } = await startWithChil({ ...setup(smtp), trustProxy: true });
    await invite();
    assert.ok(smtp.messages[0].text.includes(`${base.replace('http:', 'https:')}/sign-in?invite=`));
  });

  test('an invite whose e-mail does not leave is made all the same, and says why', async () => {
    const refusing = await fakeSmtp({ refused: ['chil@example.be'] });
    servers.push(refusing);
    const refused = await (await startWithChil(setup(refusing))).invite();
    assert.equal(refused.status, 201);
    assert.match(refused.data.code, /^[A-Z2-9]{10}$/);
    assert.deepEqual(refused.data.email, { to: 'chil@example.be', error: { error: 'mail_unavailable' } });

    const smtp = await fakeSmtp();
    servers.push(smtp);
    const tests = await (await startWithChil({ ...setup(smtp), mailOnlyTo: ['@tests.example'] })).invite();
    assert.deepEqual(tests.data.email, { to: 'chil@example.be', error: { error: 'mail_tests_only', emails: ['chil@example.be'] } });
    assert.deepEqual(smtp.messages, []);
  });

  test('no e-mail leaves for an animateur without an address, for an invite in no one’s name, nor from a server that sends none', async () => {
    const smtp = await fakeSmtp();
    servers.push(smtp);
    const { invite } = await startWithChil(setup(smtp), '');
    assert.equal((await invite()).data.email, null);
    assert.equal((await invite({})).data.email, null);
    assert.deepEqual(smtp.messages, []);
    assert.equal((await (await startWithChil({})).invite()).data.email, null);
  });
});
