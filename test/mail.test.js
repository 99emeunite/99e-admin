import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { openDb } from '../server/db.js';
import { createApp } from '../server/app.js';
import { fakeSmtp } from './fake-smtp.js';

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
          'Bonjour Akela,\r\n\r\nVous avez demandé cet e-mail d’essai depuis le mode admin de 99e Admin : le serveur envoie bien ses e-mails.\r\n',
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
