import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { line, csv, contact, mowgli } from './desk-file.js';
import { UNIT, startUnit } from './unit.js';
import { fakeSmtp } from './fake-smtp.js';
import { qrPng } from '../server/qr.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

/**
 * The meute's books, kept by Baloo: Mowgli, whose father Desk lists with an address and whose mother
 * without one, owes it two incomes of the camp, and has paid a third.
 */
async function start({ smtp = true, config = {}, account = true } = {}) {
  const server = smtp ? await fakeSmtp() : null;
  if (server) servers.push(server);
  const s = await startUnit(servers, {
    ...(server ? { smtpHost: '127.0.0.1', smtpPort: server.port, mailFrom: '99e unité <compta@99e.example>' } : {}),
    ...config,
  });
  await s.importDesk(
    csv(
      ...UNIT,
      line(mowgli, 'meute', 'Scout', contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be' })),
      line(mowgli, 'meute', 'Scout', contact('Mère', 'Louve', 'Raksha')),
    ),
  );
  await s.designate('louveteaux', 'Baloo');
  await s.designate('staff', 'Hathi');
  const meute = s.sections.louveteaux;
  const { year } = s;
  const camp = (await s.call(`/api/compta/sections/${meute}/activities`, { method: 'POST', token: s.tokens.Baloo, body: { yearId: year.id, name: 'Camp' } })).data;
  if (account) {
    await s.call(`/api/compta/sections/${meute}/bank-accounts`, {
      method: 'POST',
      token: s.tokens.Hathi,
      body: { name: 'Compte courant', holder: 'Meute Fleur Rouge', iban: 'BE68 5390 0754 7034', openingBalance: 0 },
    });
  }
  const mowgliId = (await s.people('louveteaux')).find((p) => p.firstName === 'Mowgli').id;
  // As the app sends it.
  const charge = async (date, amount, description) =>
    (
      await s.call(`/api/compta/sections/${meute}/member-incomes`, {
        method: 'POST',
        token: s.tokens.Baloo,
        body: { date, amount, activityId: camp.id, categories: [{ categoryId: null, amount }], description, counterpartyId: null, repaidOn: null, bankAccountId: null, personIds: [mowgliId] },
      })
    ).data.entries[0];
  const camping = await charge('2027-07-01', 120000, 'Participation au camp');
  await charge('2026-11-02', 3500, 'Camp');
  const paid = await charge('2026-10-05', 1000, 'Acompte');
  await s.call(`/api/compta/entries/${paid.id}/repaid`, { method: 'PATCH', token: s.tokens.Baloo, body: { repaidOn: '2026-10-20' } });
  const path = (debtor = camping.counterpartyId, section = meute) => `/api/compta/sections/${section}/years/${year.id}/counterparties/${debtor}/reminder`;
  return {
    ...s,
    smtp: server,
    year,
    camping,
    path,
    reminder: (who = 'Baloo') => s.call(path(), { token: s.tokens[who] }),
    send: (to, who = 'Baloo') => s.call(path(), { method: 'POST', token: s.tokens[who], body: { to } }),
  };
}

const TEXT = `Bonjour,

Sauf erreur de notre part, il reste à régler au nom de Mowgli Jungle (MEUTE FLEUR ROUGE, année scoute 2026-2027) :

- 02/11/2026 · Camp : 35,00 €
- 01/07/2027 · Camp · Participation au camp : 1 200,00 €

Total : 1 235,00 €

Vous pouvez verser ce montant sur le compte BE68 5390 0754 7034, au nom de « Meute Fleur Rouge », avec « Mowgli Jungle » en communication.

Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail.

Bien à vous,
Baloo
`;

// The payment QR code of the whole amount, to the meute's account, as a banking app reads it.
const QR = ['BCD', '002', '1', 'SCT', '', 'Meute Fleur Rouge', 'BE68539007547034', 'EUR1235.00', '', '', 'Mowgli Jungle'].join('\n');

const HTML = `<!DOCTYPE html>
<html lang="fr">
<body style="font-family: Arial, Helvetica, sans-serif; font-size: 15px; line-height: 1.5; color: #011831;">
<p>Bonjour,</p>
<p>Sauf erreur de notre part, il reste à régler au nom de Mowgli Jungle (MEUTE FLEUR ROUGE, année scoute 2026-2027) :</p>
<ul><li>02/11/2026 · Camp : 35,00\u00a0€</li><li>01/07/2027 · Camp · Participation au camp : 1\u00a0200,00\u00a0€</li></ul>
<p><strong>Total : 1\u00a0235,00\u00a0€</strong></p>
<p>Vous pouvez verser ce montant sur le compte BE68 5390 0754 7034, au nom de « Meute Fleur Rouge », avec « Mowgli Jungle » en communication.</p>
<p>Ou scannez ce QR code avec l’application de votre banque : le virement est prérempli.</p>
<p><img src="cid:qr@paiement" width="240" height="240" alt="QR code de paiement"></p>
<p>Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail.</p>
<p>Bien à vous,<br>Baloo</p>
</body>
</html>
`;

describe('Compta: a reminder to a debtor', () => {
  test('a treasurer reads the e-mail before sending it: what the debtor still owes, the oldest first, the section’s account with its payment QR code, and whom it may go to', async () => {
    const { reminder } = await start();
    const { status, data } = await reminder();
    assert.equal(status, 200);
    assert.deepEqual(data, {
      mail: true,
      recipients: [
        { kind: null, name: 'Mowgli Jungle', email: 'mowgli@example.be' },
        { kind: 'Père', name: 'Shere Jungle', email: 'shere@example.be' },
      ],
      preview: { subject: 'Rappel de paiement : Mowgli Jungle (MEUTE FLEUR ROUGE)', text: TEXT, qr: QR },
      sent: [],
    });
  });

  test('the reminder goes to the addresses the treasurer chose, its answers to the server’s own address, and the debtor’s page says when it was sent', async () => {
    const { smtp, reminder, send } = await start();
    const sent = await send(['mowgli@example.be', 'shere@example.be']);
    assert.equal(sent.status, 201);
    assert.deepEqual(
      smtp.messages.map((m) => [m.to, m.headers.From, m.headers['Reply-To'], m.subject, m.text]),
      [
        [
          ['mowgli@example.be', 'shere@example.be'],
          '99e unité <compta@99e.example>',
          undefined,
          'Rappel de paiement : Mowgli Jungle (MEUTE FLEUR ROUGE)',
          TEXT.replaceAll('\n', '\r\n'),
        ],
      ],
    );
    const [{ html, images }] = smtp.messages;
    assert.equal(html, HTML.replaceAll('\n', '\r\n'));
    assert.deepEqual(
      images.map((i) => [i.cid, i.disposition]),
      [['<qr@paiement>', 'inline; filename="qr-paiement.png"']],
    );
    assert.ok(images[0].png.equals(qrPng(QR)), 'the QR code of the amount due, to the section’s account');
    const { sentAt, ...shown } = sent.data;
    assert.deepEqual(shown, { to: ['mowgli@example.be', 'shere@example.be'], sentBy: 'Baloo' });
    assert.deepEqual((await reminder()).data.sent, [sent.data]);

    await send(['shere@example.be']);
    assert.deepEqual((await reminder()).data.sent.map((s) => s.to), [['shere@example.be'], ['mowgli@example.be', 'shere@example.be']]);
  });

  test('without a bank account whose holder is known, the e-mail names none and has no QR code; a single income due has no total', async () => {
    const { smtp, call, tokens, camping, reminder, send } = await start({ account: false });
    await call(`/api/compta/entries/${camping.id}/repaid`, { method: 'PATCH', token: tokens.Baloo, body: { repaidOn: '2027-07-02' } });
    const { preview } = (await reminder()).data;
    assert.equal(preview.qr, null);
    await send(['mowgli@example.be']);
    const [{ text, html, images }] = smtp.messages;
    assert.equal(text, preview.text.replaceAll('\n', '\r\n'));
    assert.deepEqual(images, []);
    assert.equal(
      html.replaceAll('\r\n', '\n'),
      `<!DOCTYPE html>
<html lang="fr">
<body style="font-family: Arial, Helvetica, sans-serif; font-size: 15px; line-height: 1.5; color: #011831;">
<p>Bonjour,</p>
<p>Sauf erreur de notre part, il reste à régler au nom de Mowgli Jungle (MEUTE FLEUR ROUGE, année scoute 2026-2027) :</p>
<ul><li>02/11/2026 · Camp : 35,00\u00a0€</li></ul>
<p>Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail.</p>
<p>Bien à vous,<br>Baloo</p>
</body>
</html>
`,
    );
    assert.equal(
      preview.text,
      `Bonjour,

Sauf erreur de notre part, il reste à régler au nom de Mowgli Jungle (MEUTE FLEUR ROUGE, année scoute 2026-2027) :

- 02/11/2026 · Camp : 35,00 €

Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail.

Bien à vous,
Baloo
`,
    );
  });

  test('a creditor is told what the section still owes them, to be repaid into their account once the treasurer knows it', async () => {
    const { smtp, call, tokens, sections, camping, path } = await start();
    const raksha = (await call('/api/compta/counterparties', { method: 'POST', token: tokens.Baloo, body: { kind: 'expense', personId: null, name: 'Raksha Louve', email: 'raksha@example.be', iban: null } })).data;
    // As the app sends them.
    const advance = (date, amount, description) =>
      call(`/api/compta/sections/${sections.louveteaux}/entries`, {
        method: 'POST',
        token: tokens.Baloo,
        body: { kind: 'expense', date, amount, activityId: camping.activityId, categories: [{ categoryId: null, amount }], description, counterpartyId: raksha.id, repaidOn: null, bankAccountId: null },
      });
    await advance('2026-11-10', 4500, 'Bricolage');
    await advance('2026-10-01', 2000, 'Timbres');
    const repaid = (await advance('2026-09-15', 900, 'Craies')).data;
    await call(`/api/compta/entries/${repaid.id}/repaid`, { method: 'PATCH', token: tokens.Baloo, body: { repaidOn: '2026-09-20' } });

    const { data } = await call(path(raksha.id), { token: tokens.Baloo });
    assert.deepEqual(data.recipients, [{ kind: null, name: 'Raksha Louve', email: 'raksha@example.be' }]);
    assert.deepEqual(data.preview, {
      subject: 'Remboursement : Raksha Louve (MEUTE FLEUR ROUGE)',
      text: `Bonjour,

Sauf erreur de notre part, MEUTE FLEUR ROUGE doit encore rembourser ces dépenses, avancées par Raksha Louve (année scoute 2026-2027) :

- 01/10/2026 · Camp · Timbres : 20,00 €
- 10/11/2026 · Camp · Bricolage : 45,00 €

Total : 65,00 €

Pour recevoir ce remboursement, répondez à cet e-mail avec le numéro du compte où le verser.

Pour toute question, répondez à cet e-mail.

Bien à vous,
Baloo
`,
      qr: null,
    });

    await call(`/api/compta/counterparties/${raksha.id}`, { method: 'PATCH', token: tokens.Baloo, body: { name: 'Raksha Louve', email: 'raksha@example.be', iban: 'BE71 0961 2345 6769' } });
    assert.equal((await call(path(raksha.id), { method: 'POST', token: tokens.Baloo, body: { to: ['raksha@example.be'] } })).status, 201);
    const [{ subject, text, images }] = smtp.messages;
    assert.equal(subject, 'Remboursement : Raksha Louve (MEUTE FLEUR ROUGE)');
    assert.match(text, /\r\n\r\nLe remboursement sera versé sur le compte BE71 0961 2345 6769\.\r\n\r\n/);
    assert.deepEqual(images, []);
  });

  test('an animateur, a member of the Route or of the unit staff reads « tu », whether they owe the section or are owed', async () => {
    const { smtp, call, tokens, sections, camping, admin, path, importDesk } = await start();
    const ikki = { 'ID Membre': '1000012', 'Membre : Nom': 'Milan', 'Membre : Prénom': 'Ikki', EMail: 'ikki@example.be' };
    await importDesk(csv(...UNIT, line(ikki, 'clan')));
    const { people } = (await call('/api/admin/people', { token: admin })).data;
    const post = (what, body) => call(what, { method: 'POST', token: tokens.Baloo, body });
    for (const name of ['Raksha', 'Ikki', 'Hathi']) {
      const personId = people.find((p) => p.firstName === name).id;
      const email = `${name.toLowerCase()}@example.be`;
      const enter = async (kind, amount) => {
        const { id } = (await post('/api/compta/counterparties', { kind, personId, name, email, iban: null })).data;
        const entry = { kind, date: '2026-12-01', amount, activityId: camping.activityId, categories: [{ categoryId: null, amount }], description: 'Bois', counterpartyId: id, repaidOn: null, bankAccountId: null };
        assert.equal((await post(`/api/compta/sections/${sections.louveteaux}/entries`, entry)).status, 201);
        return id;
      };
      const creditor = await enter('expense', 2000);
      const owed = (await call(path(creditor), { token: tokens.Baloo })).data.preview.text;
      assert.match(owed, /\n\nPour recevoir ce remboursement, réponds à cet e-mail avec le numéro du compte où le verser\.\n\nPour toute question, réponds à cet e-mail\.\n\nBien à toi,\nBaloo\n$/, name);

      await post(path(await enter('income', 5000)), { to: [email] });
      const { text, html } = smtp.messages.at(-1);
      assert.match(text, /\r\n\r\nTu peux verser ce montant sur le compte .*\r\n\r\nSi tu as payé entre-temps, ne tiens pas compte de ce message\. Pour toute question, réponds à cet e-mail\.\r\n\r\nBien à toi,\r\nBaloo\r\n$/, name);
      assert.match(html, /<p>Ou scanne ce QR code avec l’application de ta banque : le virement est prérempli\.<\/p>/);
    }
  });

  // Mowgli, who owes the meute 1 235 €, advanced it [amount]; his account is [iban].
  async function advancing(amount, iban = null) {
    const s = await start();
    const mowgliId = (await s.people('louveteaux')).find((p) => p.firstName === 'Mowgli').id;
    const creditor = (await s.call('/api/compta/counterparties', { method: 'POST', token: s.tokens.Baloo, body: { kind: 'expense', personId: mowgliId, name: 'Mowgli Jungle', email: null, iban } })).data;
    // As the app sends it.
    await s.call(`/api/compta/sections/${s.sections.louveteaux}/entries`, {
      method: 'POST',
      token: s.tokens.Baloo,
      body: { kind: 'expense', date: '2026-12-01', amount, activityId: s.camping.activityId, categories: [{ categoryId: null, amount }], description: 'Bois', counterpartyId: creditor.id, repaidOn: null, bankAccountId: null },
    });
    return { ...s, creditor };
  }
  const BOTH = (amount) => `

De son côté, MEUTE FLEUR ROUGE doit encore rembourser ces dépenses, avancées par Mowgli Jungle :

- 01/12/2026 · Camp · Bois : ${amount}`;

  test('a member who owes the section and advanced it an expense gets one e-mail with both, one making up for the other: its QR code is of the balance; it is listed whichever of their counterparties it was sent from', async () => {
    const { smtp, call, tokens, path, reminder, creditor } = await advancing(2000);
    const { data } = await reminder();
    assert.equal(data.preview.subject, 'Récapitulatif : Mowgli Jungle (MEUTE FLEUR ROUGE)');
    const net = QR.replace('EUR1235.00', 'EUR1215.00');
    assert.equal(data.preview.qr, net);
    assert.equal(
      data.preview.text,
      TEXT.replace(
        '\n\nVous pouvez verser ce montant',
        `${BOTH('20,00 €')}

L’un compensant l’autre, il reste à régler 1 215,00 € au nom de Mowgli Jungle.

Vous pouvez verser ce montant`,
      ),
    );
    assert.deepEqual(data.recipients.map((r) => r.email), ['mowgli@example.be', 'shere@example.be']);
    const fromCreditor = (await call(path(creditor.id), { token: tokens.Baloo })).data;
    assert.deepEqual(fromCreditor.preview, data.preview);

    const sent = await call(path(creditor.id), { method: 'POST', token: tokens.Baloo, body: { to: ['mowgli@example.be'] } });
    assert.equal(sent.status, 201);
    assert.ok(smtp.messages[0].images[0].png.equals(qrPng(net)), 'the QR code of what Mowgli owes less what he is owed');
    assert.match(
      smtp.messages[0].html,
      /<ul><li>01\/12\/2026 · Camp · Bois : 20,00 €<\/li><\/ul>\r\n<p>L’un compensant l’autre, il reste à régler 1 215,00 € au nom de Mowgli Jungle.<\/p>\r\n<p>Vous pouvez verser/,
    );
    assert.deepEqual((await reminder()).data.sent, [sent.data]);
  });

  test('a member owed more than they owe is told the balance the section will repay them, without a QR code', async () => {
    const { reminder } = await advancing(130000, 'BE71 0961 2345 6769');
    const { preview } = (await reminder()).data;
    assert.equal(preview.qr, null);
    assert.equal(
      preview.text,
      `Bonjour,

Sauf erreur de notre part, il reste à régler au nom de Mowgli Jungle (MEUTE FLEUR ROUGE, année scoute 2026-2027) :

- 02/11/2026 · Camp : 35,00 €
- 01/07/2027 · Camp · Participation au camp : 1 200,00 €

Total : 1 235,00 €${BOTH('1 300,00 €')}

L’un compensant l’autre, MEUTE FLEUR ROUGE doit encore 65,00 € à Mowgli Jungle.

Le remboursement sera versé sur le compte BE71 0961 2345 6769.

Pour toute question, répondez à cet e-mail.

Bien à vous,
Baloo
`,
    );
  });

  test('a member who owes as much as they are owed is told nothing is due either way', async () => {
    const { reminder } = await advancing(123500);
    const { preview } = (await reminder()).data;
    assert.equal(preview.qr, null);
    assert.match(
      preview.text,
      /\n\nL’un compensant l’autre, plus rien n’est dû de part et d’autre\.\n\nPour toute question, répondez à cet e-mail/,
    );
  });

  test('a debtor from outside the unit is written to at the address the treasurer gave them', async () => {
    const { call, tokens, sections, camping, path } = await start();
    const town = (
      await call('/api/compta/counterparties', {
        method: 'POST',
        token: tokens.Baloo,
        body: { kind: 'income', personId: null, name: 'Commune de Molenbeek', email: 'subsides@molenbeek.example', iban: null },
      })
    ).data;
    const { id, sectionId, kind, counterpartyName, partyId, batchId, receipts, ...fields } = camping;
    await call(`/api/compta/sections/${sections.louveteaux}/entries`, { method: 'POST', token: tokens.Baloo, body: { kind: 'income', ...fields, counterpartyId: town.id, description: 'Subside' } });
    const { data } = await call(path(town.id), { token: tokens.Baloo });
    assert.deepEqual(data.recipients, [{ kind: null, name: 'Commune de Molenbeek', email: 'subsides@molenbeek.example' }]);
    assert.match(data.preview.text, /au nom de Commune de Molenbeek \(MEUTE FLEUR ROUGE, année scoute 2026-2027\) :\n\n- 01\/07\/2027 · Camp · Subside : 1 200,00 €\n\nVous pouvez/);
  });

  test('a name with accents or signs is written as it is in the e-mail, and in the letters a bank takes in the QR code’s communication', async () => {
    const { smtp, call, tokens, sections, camping, path } = await start();
    const shop = (
      await call('/api/compta/counterparties', {
        method: 'POST',
        token: tokens.Baloo,
        body: { kind: 'income', personId: null, name: 'Hôtel <Éléphant> & Cie', email: 'hotel@example.be', iban: null },
      })
    ).data;
    const { id, sectionId, kind, counterpartyName, partyId, batchId, receipts, ...fields } = camping;
    await call(`/api/compta/sections/${sections.louveteaux}/entries`, { method: 'POST', token: tokens.Baloo, body: { kind: 'income', ...fields, counterpartyId: shop.id, description: 'Location <tentes>' } });
    const { preview } = (await call(path(shop.id), { token: tokens.Baloo })).data;
    assert.equal(preview.qr.split('\n').at(-1), 'Hotel Elephant Cie');
    assert.match(preview.text, /au nom de Hôtel <Éléphant> & Cie \(/);
    await call(path(shop.id), { method: 'POST', token: tokens.Baloo, body: { to: ['hotel@example.be'] } });
    const [{ html }] = smtp.messages;
    assert.match(html, /au nom de Hôtel &lt;Éléphant&gt; &amp; Cie \(/);
    assert.match(html, /<li>01\/07\/2027 · Camp · Location &lt;tentes&gt; : 1\u00a0200,00\u00a0€<\/li>/);
    assert.match(html, /avec « Hôtel &lt;Éléphant&gt; &amp; Cie » en communication/);
  });

  test('a reminder goes only to an address of the debtor or of their contacts, and to one at least', async () => {
    const { smtp, send } = await start();
    for (const to of [[], ['autre@example.be'], ['mowgli@example.be', 'autre@example.be'], ['mowgli@example.be', 'mowgli@example.be'], 'mowgli@example.be', undefined]) {
      const refused = await send(to);
      assert.deepEqual([refused.status, refused.data], [400, { error: 'invalid', field: 'to' }], JSON.stringify(to));
    }
    assert.deepEqual(smtp.messages, []);
  });

  test('once the debtor has paid everything there is no reminder to send, and those sent stay listed', async () => {
    const { call, tokens, year, camping, reminder, send } = await start();
    await send(['mowgli@example.be']);
    const { entries } = (await call(`/api/compta/sections/${camping.sectionId}/years/${year.id}/entries`, { token: tokens.Baloo })).data;
    for (const e of entries.filter((x) => x.repaidOn === null)) {
      await call(`/api/compta/entries/${e.id}/repaid`, { method: 'PATCH', token: tokens.Baloo, body: { repaidOn: '2027-07-02' } });
    }
    const { data } = await reminder();
    assert.equal(data.preview, null);
    assert.equal(data.sent.length, 1);
    const refused = await send(['mowgli@example.be']);
    assert.deepEqual([refused.status, refused.data], [409, { error: 'nothing_due' }]);
  });

  test('only a treasurer of the section reads or sends its reminders: not its other animateurs, nor the unit staff’s treasurer', async () => {
    const { smtp, reminder, send } = await start();
    for (const who of ['Raksha', 'Hathi', 'Mowgli']) {
      assert.equal((await reminder(who)).status, 403, who);
      assert.equal((await send(['mowgli@example.be'], who)).status, 403, who);
    }
    assert.deepEqual(smtp.messages, []);
  });

  test('a counterparty or a year the server does not know has no reminder', async () => {
    const { call, tokens, sections, year, camping, path } = await start();
    assert.equal((await call(path(9999), { token: tokens.Baloo })).status, 404);
    const otherYear = `/api/compta/sections/${sections.louveteaux}/years/${year.id + 50}/counterparties/${camping.counterpartyId}/reminder`;
    assert.equal((await call(otherYear, { token: tokens.Baloo })).status, 404);
  });

  test('a server that sends no e-mail still shows the reminder, says it cannot send it, and sends none', async () => {
    const { reminder, send } = await start({ smtp: false });
    const { data } = await reminder();
    assert.equal(data.mail, false);
    assert.equal(data.preview.subject, 'Rappel de paiement : Mowgli Jungle (MEUTE FLEUR ROUGE)');
    const refused = await send(['mowgli@example.be']);
    assert.deepEqual([refused.status, refused.data], [409, { error: 'mail_off' }]);
    assert.deepEqual((await reminder()).data.sent, []);
  });

  test('on a server for tests, a reminder to a member’s real address is refused and none leaves; one the SMTP server refuses is not listed as sent', async () => {
    const tests = await start({ config: { mailOnlyTo: ['shere@example.be'] } });
    const refused = await tests.send(['mowgli@example.be', 'shere@example.be']);
    assert.deepEqual([refused.status, refused.data], [409, { error: 'mail_tests_only', emails: ['mowgli@example.be'] }]);
    assert.deepEqual(tests.smtp.messages, []);
    assert.equal((await tests.send(['shere@example.be'])).status, 201);

    const down = await start();
    await new Promise((r) => down.smtp.close(r));
    assert.equal((await down.send(['mowgli@example.be'])).status, 503);
    assert.deepEqual((await down.reminder()).data.sent, []);
  });
});
