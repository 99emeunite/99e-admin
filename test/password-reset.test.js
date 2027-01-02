import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { fakeSmtp } from './fake-smtp.js';
import { startUnit, UNIT } from './unit.js';
import { line, csv } from './desk-file.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const APP_URL = 'https://admin.example.be';

/** The unit, on a server that sends its e-mails through an SMTP server that refuses those to [refused]. */
async function start({ refused = [], ...config } = {}) {
  const smtp = await fakeSmtp({ refused });
  servers.push(smtp);
  const unit = await startUnit(servers, {
    smtpHost: '127.0.0.1',
    smtpPort: smtp.port,
    mailFrom: '99e Admin <compta@99e.example>',
    appUrl: APP_URL,
    ...config,
  });
  const post = (path, body, token) => unit.call(path, { method: 'POST', body, token });
  const ask = (email) => post('/api/auth/password-reset', { email });
  const confirm = (token, password = 'another horse') => post('/api/auth/password-reset/confirm', { token, password });
  const login = (password, email = 'baloo@example.be') => post('/api/auth/login', { email, password });
  const mails = async () => (await unit.call('/api/admin/mail', { token: unit.admin })).data.emails;
  // The e-mail leaves after the answer.
  const arrived = async (count, read) => {
    for (let i = 0; i < 200; i++) {
      const emails = await read();
      if (emails.length >= count) return emails;
      await new Promise((r) => setTimeout(r, 10));
    }
    throw new Error(`fewer than ${count} e-mails after 2 seconds`);
  };
  const listed = (count) => arrived(count, mails);
  const tokenOf = (mail) => /\/reset-password\?token=([\w-]+)/.exec(mail.text)[1];
  const link = async (email = 'baloo@example.be') => {
    const count = smtp.messages.length + 1;
    assert.equal((await ask(email)).status, 200);
    await arrived(count, () => smtp.messages);
    return tokenOf(smtp.messages[count - 1]);
  };
  return { ...unit, smtp, post, ask, confirm, login, listed, link };
}

describe('A lost password', () => {
  test('a member receives a link at their address, chooses a new password with it, and is signed in, their other devices signed out', async () => {
    const { call, smtp, link, confirm, login, tokens } = await start();
    const token = await link('Baloo@Example.be');
    const [mail] = smtp.messages;
    assert.deepEqual([mail.to, mail.subject], [['baloo@example.be'], 'Ton nouveau mot de passe pour 99e Admin']);
    assert.equal(
      mail.text.replaceAll('\r\n', '\n'),
      `Bonjour Baloo,

Pour choisir un nouveau mot de passe, ouvre ce lien :
${APP_URL}/reset-password?token=${token}

Il sert une fois, pendant une heure : ne le transmets à personne.

Si tu n’as rien demandé, ignore cet e-mail : ton mot de passe reste le même.

Le staff d’unité de la 99ème

99ème Unité Mettewie Molenbeek
Rue du Bon Pasteur, 50 – 1080 Bruxelles
www.99eme.be – admin@99eme.be
`,
    );
    assert.ok(mail.html.includes(`<a href="${APP_URL}/reset-password?token=${token}">`));

    const done = await confirm(token);
    assert.deepEqual([done.status, done.data.user.email], [200, 'baloo@example.be']);
    assert.equal((await call('/api/me', { token: done.data.token })).status, 200);
    assert.equal((await call('/api/me', { token: tokens.Baloo })).status, 401);
    assert.equal((await call('/api/me', { token: tokens.Kaa })).status, 200);
    assert.equal((await login('correct horse')).status, 401);
    assert.equal((await login('another horse')).status, 200);
  });

  test('a link serves once, and voids the others the member was sent', async () => {
    const { link, confirm } = await start();
    const first = await link();
    const second = await link();
    assert.equal((await confirm(first)).status, 200);
    for (const token of [first, second, 'A'.repeat(43)]) {
      const res = await confirm(token, 'a third horse');
      assert.deepEqual([res.status, res.data.error], [400, 'invalid_reset']);
    }
  });

  test('two uses of a link at the same time change the password once', async () => {
    const { link, confirm } = await start();
    const token = await link();
    const both = await Promise.all([confirm(token, 'another horse'), confirm(token, 'a third horse')]);
    assert.deepEqual(both.map((r) => r.status).sort(), [200, 400]);
  });

  test('a link is no longer valid after an hour', async (t) => {
    const { link, confirm } = await start();
    const token = await link();
    t.mock.timers.enable({ apis: ['Date'], now: Date.now() + 3600_000 });
    assert.equal((await confirm(token)).data.error, 'invalid_reset');
  });

  test('a password changed meanwhile voids the link', async () => {
    const { post, link, confirm, tokens } = await start();
    const token = await link();
    await post('/api/me/password', { current: 'correct horse', next: 'a third horse' }, tokens.Baloo);
    assert.equal((await confirm(token)).data.error, 'invalid_reset');
  });

  test('a password refused as too common leaves the link valid', async () => {
    const { link, confirm } = await start();
    const token = await link();
    assert.equal((await confirm(token, 'azertyui')).data.error, 'common_password');
    assert.equal((await confirm(token)).status, 200);
  });

  test('an address without an account, or whose e-mail does not leave, gets the same answer as any other', async () => {
    const { smtp, ask, link, listed } = await start({ refused: ['kaa@example.be'] });
    const answers = [await ask('shere@example.be'), await ask('kaa@example.be'), await ask('baloo@example.be')];
    for (const { status, data } of answers) assert.deepEqual([status, data], [200, { ok: true }]);
    const emails = await listed(2);
    assert.deepEqual(emails.map((e) => [e.to[0], e.error !== null]).sort(), [['baloo@example.be', false], ['kaa@example.be', true]]);
    await link('hathi@example.be');
    assert.deepEqual(smtp.messages.map((m) => m.to[0]), ['baloo@example.be', 'hathi@example.be']);
  });

  test('no link leaves for the account an administrator opened for an animateur, which they have yet to sign up for', async () => {
    const { call, admin, importDesk, people, smtp, ask, link } = await start();
    await importDesk(csv(...UNIT, line({ 'ID Membre': '1000099', 'Membre : Nom': 'Vautour', 'Membre : Prénom': 'Chil' }, 'meute', 'Animateur')));
    const chil = (await people('louveteaux')).find((p) => p.firstName === 'Chil').id;
    assert.equal((await call(`/api/admin/people/${chil}/impersonate`, { method: 'POST', token: admin })).data.user.email, 'chil@example.be');
    assert.deepEqual((await ask('chil@example.be')).data, { ok: true });
    await link('hathi@example.be');
    assert.deepEqual(smtp.messages.map((m) => m.to[0]), ['hathi@example.be']);
  });

  test('a fourth request for one address in 15 minutes is refused, whether it has an account or not', async () => {
    const { ask } = await start();
    for (const email of ['baloo@example.be', 'shere@example.be']) {
      const statuses = [];
      for (let i = 0; i < 4; i++) statuses.push((await ask(email)).status);
      assert.deepEqual(statuses, [200, 200, 200, 429]);
    }
  });

  test('it is offered only by a server that sends e-mails and knows its own address', async () => {
    const offered = async (unit) => [(await unit.call('/api/auth/status')).data.passwordReset, (await unit.ask('baloo@example.be')).status];
    assert.deepEqual(await offered(await start()), [true, 200]);
    assert.deepEqual(await offered(await start({ appUrl: null })), [false, 409]);
    assert.deepEqual(await offered(await start({ smtpHost: null })), [false, 409]);
  });
});
