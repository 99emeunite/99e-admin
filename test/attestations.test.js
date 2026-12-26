import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { contact, csv, line, mowgli } from './desk-file.js';
import { fakeSmtp } from './fake-smtp.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { migrate } from '../server/db.js';
import { DatabaseSync } from 'node:sqlite';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const person = (id, lastName, firstName, birth) => ({
  'ID Membre': id,
  'Membre : Nom': lastName,
  'Membre : Prénom': firstName,
  'Date de naissance': birth,
});
// Two cubs named alike, told apart by their birth dates; Élodie, whom the federation knows as Elodie.
const grisAine = person('1000010', 'Jungle', 'Gris', '2014-02-03');
const grisCadet = person('1000011', 'Jungle', 'Gris', '2016-07-08');
const elodie = person('1000012', 'Van den Bos', 'Élodie', '2015-06-03');

/**
 * The unit, with Mowgli's parents in Desk (and an uncle), Mowgli born on 4 March 2016; Hathi and
 * Bagheera are the unit staff. The unit's Drive is linked.
 */
async function withAttestations({ smtp = true, linked = true } = {}) {
  const server = smtp ? await fakeSmtp() : null;
  if (server) servers.push(server);
  const google = fakeGoogle({
    'code-1': { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
    'code-2': { email: 'tresorier@gmail.com', refreshToken: 'lasting-2' },
  });
  const s = await startUnit(servers, {
    ...googleConfig(google),
    ...(server ? { smtpHost: '127.0.0.1', smtpPort: server.port, mailFrom: '99e Admin <admin@99e.example>' } : {}),
  });
  const link = (code) => s.call('/api/admin/drive', { method: 'POST', token: s.admin, body: { code } });
  if (linked) await link('code-1');
  const root = (await s.call('/api/admin/drive', { token: s.admin })).data.drive?.folderId;
  // What the account's Drive shows in the folder at the end of [path], from the app's, by name.
  const drive = (...path) => google.listed('unite@gmail.com', google.folderAt('unite@gmail.com', root, ...path)).sort();
  await s.importDesk(
    csv(
      ...UNIT,
      line(mowgli, 'meute', 'Scout', contact('Père', 'Jungle', 'Shere', { EMail: 'shere@example.be' })),
      line(mowgli, 'meute', 'Scout', contact('Mère', 'Louve', 'Maman', { EMail: 'maman@example.be' })),
      line(mowgli, 'meute', 'Scout', contact('Autre', 'Ours', 'Tonton', { EMail: 'tonton@example.be' })),
      line(grisAine, 'troupe'),
      line(grisCadet, 'meute'),
      line(elodie, 'meute', 'Scout', { EMail: '' }),
    ),
  );
  const token = (who) => s.tokens[who];
  // As the app sends it: what it read in the attestation, and the attestation's own PDF.
  const upload = (fields, who = 'Hathi') =>
    s.call('/api/attestations', {
      method: 'POST',
      token: token(who),
      body: {
        year: 2025,
        number: null,
        name: '',
        lastName: null,
        firstName: null,
        birthDate: null,
        pdf: Buffer.from(`%PDF-1.7\n${fields.number ?? ''}`).toString('base64'),
        ...fields,
      },
    });
  const year = async (y = 2025, who = 'Hathi') => (await s.call(`/api/attestations/years/${y}`, { token: token(who) })).data.attestations;
  const personId = async (branch, firstName) => (await s.people(branch)).find((p) => p.firstName === firstName).id;
  const pdf = async (id) => {
    const res = await fetch(`${s.base}/api/attestations/${id}/pdf`, { headers: { Authorization: `Bearer ${token('Hathi')}` } });
    return { status: res.status, type: res.headers.get('content-type'), text: await res.text() };
  };
  return { ...s, google, link, drive, pdf, smtp: server, upload, year, personId, token };
}

const forWhom = (a) => [a.name, a.person && `${a.person.firstName} ${a.person.lastName}`];

describe('Attestations', () => {
  test('the unit staff imports each child’s attestation as the app reads it, and each goes to the member of its name born on its birth date, else of its name alone, else of its last name born that day', async () => {
    const { upload, year, call, token } = await withAttestations();
    const read = [
      { name: 'Jungle Mowgli', lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '2025086A' },
      { name: 'Jungle Gris', lastName: 'JUNGLE', firstName: 'GRIS', birthDate: '2016-07-08', number: '2025087A' },
      { name: 'VAN DEN BOS Elodie', lastName: 'VAN DEN BOS', firstName: 'ELODIE', birthDate: '2015-06-03', number: '2025088A' },
      // Hathi's last name, without its accent; another birth date than Desk's.
      { name: 'ELEPHANT Hathi', lastName: 'ELEPHANT', firstName: 'HATHI', birthDate: '2001-01-01', number: '2025089A' },
      // Not of the unit (any more).
      { name: 'Milan Chil', lastName: 'MILAN', firstName: 'CHIL', birthDate: '2013-12-12', number: '2025090A' },
      // Read from its letter alone.
      { name: 'Ours Baloo', number: '2025091A' },
    ];
    for (const fields of read) assert.equal((await upload(fields)).status, 201, fields.name);
    assert.deepEqual((await year()).map(forWhom), [
      ['Hathi Elephant', 'Hathi Éléphant'],
      ['Gris Jungle', 'Gris Jungle'],
      ['Mowgli Jungle', 'Mowgli Jungle'],
      ['Chil Milan', null],
      ['Ours Baloo', 'Baloo Ours'],
      ['Elodie Van Den Bos', 'Élodie Van den Bos'],
    ]);
    const gris = (await year()).find((a) => a.name === 'Gris Jungle');
    assert.deepEqual(gris.person.sections, [], 'not imported, 2024-2025 and 2025-2026 say nothing of anyone’s section');
    assert.equal(gris.birthDate, '2016-07-08');
    assert.equal(gris.number, '2025087A');
    // Of two members of the name, without a birth date to tell them apart: neither.
    await upload({ name: 'Jungle Gris', number: '2025092A' });
    assert.equal((await year()).find((a) => a.number === '2025092A').person, null);

    const module = (await call('/api/attestations', { token: token('Hathi') })).data;
    assert.deepEqual(module, { unitStaff: true, linked: true, mail: true, driveLinked: true, years: [2025] });
  });

  test('a member is listed with their sections of the year of expenses, which two scout years share; one who has left the unit since is still found', async () => {
    const { upload, year, call, admin, importDesk, token } = await withAttestations();
    const before = (await call('/api/admin/years', { method: 'POST', token: admin, body: { startYear: 2025 } })).data;
    const chil = { 'ID Membre': '1000099', 'Membre : Nom': 'Milan', 'Membre : Prénom': 'Chil' };
    await importDesk(csv(line(mowgli, 'troupe'), line(chil, 'meute')), before.id);
    await upload({ name: 'Jungle Mowgli', lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '1' });
    await upload({ name: 'Milan Chil', lastName: 'MILAN', firstName: 'CHIL', birthDate: '2016-03-04', number: '2' });
    await upload({ name: 'Jungle Mowgli', lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '1', year: 2026 });
    const listed = async (y) => (await year(y)).map((a) => [a.person.firstName, a.person.sections]);
    assert.deepEqual(await listed(2025), [['Mowgli', ['LA TROUPE RANGERS']], ['Chil', ['MEUTE FLEUR ROUGE']]]);
    assert.deepEqual(await listed(2026), [['Mowgli', ['LA TROUPE RANGERS', 'MEUTE FLEUR ROUGE']]]);
    const { people } = (await call('/api/attestations/people', { token: token('Hathi') })).data;
    assert.deepEqual(people.filter((p) => ['Chil', 'Mowgli'].includes(p.firstName)).map((p) => [p.firstName, p.sections]), [
      ['Mowgli', ['MEUTE FLEUR ROUGE']],
      ['Chil', ['MEUTE FLEUR ROUGE']],
    ]);
  });

  test('the e-mail goes to the parents Desk lists, or else to the child, from the unit staff, with the attestation attached under the child’s name; the page then says when and to whom it was sent', async () => {
    const { upload, year, call, token, smtp } = await withAttestations();
    await upload({ lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '2025086A' });
    await upload({ lastName: 'JUNGLE', firstName: 'GRIS', birthDate: '2014-02-03', number: '2025087A' });
    const [gris, mowgli] = await year();
    assert.deepEqual(mowgli.emailTo, ['shere@example.be', 'maman@example.be']);
    assert.deepEqual(gris.emailTo, ['gris@example.be']);
    assert.equal(mowgli.sentAt, null);

    const preview = (await call(`/api/attestations/${mowgli.id}/email`, { token: token('Bagheera') })).data;
    assert.deepEqual(preview.to, ['shere@example.be', 'maman@example.be']);
    assert.equal(preview.subject, 'Attestation fiscale 2025 : Mowgli Jungle');
    assert.equal(preview.attachment, 'Attestation fiscale 2025 Mowgli Jungle.pdf');
    assert.match(preview.text, /^Bonjour,\n\nVoici l’attestation fiscale de votre enfant, Mowgli Jungle, pour l’année 2025 chez les scouts/);

    // As the app sends it: without a body.
    const sent = await call(`/api/attestations/${mowgli.id}/email`, { method: 'POST', token: token('Bagheera') });
    assert.equal(sent.status, 201);
    const [message] = smtp.messages;
    assert.deepEqual(message.to, ['shere@example.be', 'maman@example.be']);
    assert.equal(message.headers.From, 'Staff d’unité de la 99ème <admin@99e.example>');
    assert.equal(message.headers['Reply-To'], undefined);
    assert.equal(message.subject, 'Attestation fiscale 2025 : Mowgli Jungle');
    assert.deepEqual(
      message.attachments.map((a) => [a.type, a.disposition, a.bytes.toString()]),
      [['application/pdf', 'attachment; filename="Attestation fiscale 2025 Mowgli Jungle.pdf"', '%PDF-1.7\n2025086A']],
    );
    const after = (await year()).find((a) => a.id === mowgli.id);
    assert.equal(typeof after.sentAt, 'number');
    assert.deepEqual(after.sentTo, ['shere@example.be', 'maman@example.be']);
  });

  test('an attestation goes nowhere without a member or an address: the unit staff chooses its member by hand, and null finds it again by its name', async () => {
    const { upload, year, call, token, personId } = await withAttestations();
    await upload({ lastName: 'MILAN', firstName: 'CHIL', birthDate: '2013-12-12', number: '1' });
    await upload({ lastName: 'VAN DEN BOS', firstName: 'ELODIE', birthDate: '2015-06-03', number: '2' });
    const [chil, elodie] = await year();
    const send = (a) => call(`/api/attestations/${a.id}/email`, { method: 'POST', token: token('Hathi') });
    assert.equal((await send(chil)).data.error, 'attestation_no_member');
    assert.deepEqual(elodie.emailTo, []);
    assert.equal((await send(elodie)).data.error, 'attestation_no_address');

    // As the app sends it.
    const choose = (a, id) => call(`/api/attestations/${a.id}`, { method: 'PATCH', token: token('Hathi'), body: { personId: id } });
    const chosen = (await choose(chil, await personId('louveteaux', 'Mowgli'))).data;
    assert.deepEqual([forWhom(chosen), chosen.chosen, chosen.emailTo], [['Chil Milan', 'Mowgli Jungle'], true, ['shere@example.be', 'maman@example.be']]);
    const again = (await choose(chil, null)).data;
    assert.deepEqual([again.person, again.chosen], [null, false]);
    assert.equal((await choose(chil, 999999)).data.field, 'personId');
  });

  test('for an attestation without a member, or whose member has no address, the unit staff types one or more addresses: it goes to them, until Desk gives one', async () => {
    const { upload, year, call, token, personId, smtp } = await withAttestations();
    const chilRead = { lastName: 'MILAN', firstName: 'CHIL', birthDate: '2013-12-12', number: '1' };
    await upload(chilRead);
    await upload({ lastName: 'VAN DEN BOS', firstName: 'ELODIE', birthDate: '2015-06-03', number: '2' });
    await upload({ name: '', number: '3' });
    const byNumber = async (n) => (await year()).find((a) => a.number === n);
    const patch = (a, body) => call(`/api/attestations/${a.id}`, { method: 'PATCH', token: token('Hathi'), body });
    const send = (a) => call(`/api/attestations/${a.id}/email`, { method: 'POST', token: token('Hathi') });
    const [chil, elodie, unread] = [await byNumber('1'), await byNumber('2'), await byNumber('3')];

    const typed = (await patch(chil, { emails: ['kaa@example.be', 'ikki@example.be', 'KAA@example.be'] })).data;
    assert.deepEqual([typed.person, typed.emailsTyped, typed.emailTo.map((e) => e.toLowerCase())], [null, true, ['kaa@example.be', 'ikki@example.be']]);
    await patch(elodie, { emails: ['mang@example.be'] });
    await patch(unread, { emails: ['rama@example.be'] });
    for (const a of [chil, elodie, unread]) assert.equal((await send(a)).status, 201);
    assert.deepEqual(
      smtp.messages.map((m) => [m.to.map((e) => e.toLowerCase()), m.subject]),
      [
        [['kaa@example.be', 'ikki@example.be'], 'Attestation fiscale 2025 : Chil Milan'],
        [['mang@example.be'], 'Attestation fiscale 2025 : Élodie Van den Bos'],
        [['rama@example.be'], 'Attestation fiscale 2025'],
      ],
    );
    const preview = (await call(`/api/attestations/${unread.id}/email`, { token: token('Hathi') })).data;
    assert.match(preview.text, /de votre enfant pour l’année 2025/);
    assert.equal(preview.attachment, 'Attestation fiscale 2025.pdf');

    // Imported again, it keeps them.
    assert.equal((await upload(chilRead)).data.emailsTyped, true);
    const chosen = (await patch(chil, { personId: await personId('louveteaux', 'Mowgli') })).data;
    assert.deepEqual([chosen.emailsTyped, chosen.emailTo], [false, ['shere@example.be', 'maman@example.be']]);

    const cleared = (await patch(elodie, { emails: [] })).data;
    assert.deepEqual([cleared.emailsTyped, cleared.emailTo], [false, []]);
    for (const wrong of ['mang', 'mang@example', 'mang@éxample.be', '']) {
      assert.deepEqual((await patch(elodie, { emails: ['ok@example.be', wrong] })).data, { error: 'invalid', field: 'emails', email: wrong });
    }
    assert.equal((await patch(elodie, { emails: Array(11).fill('mang@example.be') })).data.field, 'emails');
  });

  test('imported again, an attestation of the same number replaces the one before, its member chosen by hand and its e-mails kept; the PDF before goes to the Drive’s bin', async () => {
    const { upload, year, call, token, personId, pdf, drive } = await withAttestations();
    const first = (await upload({ lastName: 'MILAN', firstName: 'CHIL', number: '2025090A', pdf: Buffer.from('%PDF-1.4 first').toString('base64') })).data;
    await call(`/api/attestations/${first.id}`, { method: 'PATCH', token: token('Hathi'), body: { personId: await personId('louveteaux', 'Mowgli') } });
    await call(`/api/attestations/${first.id}/email`, { method: 'POST', token: token('Hathi') });
    const again = await upload({ lastName: 'MILAN', firstName: 'CHIL', number: '2025090A', pdf: Buffer.from('%PDF-1.4 second').toString('base64') });
    assert.equal(again.data.id, first.id);
    const [kept] = await year();
    assert.deepEqual([forWhom(kept), kept.chosen, typeof kept.sentAt], [['Chil Milan', 'Mowgli Jungle'], true, 'number']);
    assert.deepEqual(await pdf(first.id), { status: 200, type: 'application/pdf', text: '%PDF-1.4 second' });
    assert.deepEqual(drive('Attestations', '2025'), ['Milan Chil 2025090A.pdf']);
  });

  test('an attestation is deleted alone, or with all those of its year, and its PDF goes to the Drive’s bin', async () => {
    const { upload, year, call, token, drive } = await withAttestations();
    await upload({ name: 'Jungle Mowgli', number: '1' });
    await upload({ name: 'Jungle Gris', number: '2' });
    await upload({ name: 'Jungle Mowgli', number: '1', year: 2024 });
    const [, one] = await year();
    assert.equal((await call(`/api/attestations/${one.id}`, { method: 'DELETE', token: token('Hathi') })).status, 200);
    assert.deepEqual((await year()).map((a) => a.number), ['2']);
    assert.deepEqual(drive('Attestations', '2025'), ['Jungle Gris 2.pdf']);
    await call('/api/attestations/years/2025', { method: 'DELETE', token: token('Hathi') });
    assert.deepEqual((await call('/api/attestations', { token: token('Hathi') })).data.years, [2024]);
    assert.deepEqual(drive('Attestations'), ['2024/']);
  });

  test('the PDFs go to the Drive of the receipts, in « Attestations » beside « Compta », by year of expenses', async () => {
    const { upload, call, tokens, sections, designate, drive, pdf } = await withAttestations();
    await designate('louveteaux', 'Baloo');
    const receipt = { file: Buffer.from('%PDF-1.7 facture').toString('base64'), name: 'Colruyt', date: '2025-11-03', amount: null, toReview: false, otherAmounts: [] };
    const addReceipt = () => call(`/api/compta/sections/${sections.louveteaux}/receipts`, { method: 'POST', token: tokens.Baloo, body: receipt });
    const mowgli = (await upload({ lastName: 'JUNGLE', firstName: 'MOWGLI', number: '2025086A' })).data;
    await upload({ name: 'Ours / Baloo', number: null, year: 2024 });
    await upload({ name: '', number: '3', year: 2024 });
    assert.equal((await addReceipt()).status, 201);
    assert.deepEqual(drive(), ['Attestations/', 'Compta/']);
    assert.deepEqual(drive('Compta'), ['2025-2026/']);
    assert.deepEqual(drive('Attestations'), ['2024/', '2025/']);
    assert.deepEqual(drive('Attestations', '2025'), ['Jungle Mowgli 2025086A.pdf']);
    assert.deepEqual(drive('Attestations', '2024'), ['Nom illisible 3.pdf', 'Ours   Baloo.pdf']);
    assert.deepEqual(await pdf(mowgli.id), { status: 200, type: 'application/pdf', text: '%PDF-1.7\n2025086A' });
  });

  test('without a Drive linked, the module says so and nothing is imported; with attestations in it, no other account takes its place', async () => {
    const { upload, year, call, token, link } = await withAttestations({ linked: false });
    assert.equal((await call('/api/attestations', { token: token('Hathi') })).data.driveLinked, false);
    const refused = await upload({ name: 'Jungle Mowgli', number: '1' });
    assert.deepEqual([refused.status, refused.data.error], [409, 'drive_not_linked']);
    assert.deepEqual(await year(), []);

    await link('code-1');
    assert.equal((await upload({ name: 'Jungle Mowgli', number: '1' })).status, 201);
    const other = await link('code-2');
    assert.deepEqual([other.status, other.data.error], [409, 'drive_in_use']);
  });

  test('a PDF someone removed from the Drive is told gone, and is not sent; its attestation can still be deleted', async () => {
    const { upload, call, token, google, pdf, smtp } = await withAttestations();
    const a = (await upload({ lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '1' })).data;
    google.files.delete(google.idOf('Jungle Mowgli 1.pdf'));
    const shown = await pdf(a.id);
    assert.deepEqual([shown.status, JSON.parse(shown.text).error], [404, 'attestation_file_gone']);
    assert.equal((await call(`/api/attestations/${a.id}/email`, { method: 'POST', token: token('Hathi') })).data.error, 'attestation_file_gone');
    assert.equal(smtp.messages.length, 0);
    assert.equal((await call(`/api/attestations/${a.id}`, { method: 'DELETE', token: token('Hathi') })).status, 200);
  });

  test('a PDF imported before they went to the Drive is still read, without one linked, until imported again', async () => {
    const { db, upload, year, link, pdf, call, token } = await withAttestations({ linked: false });
    for (const number of ['1', '2']) {
      db.prepare(`INSERT INTO attestations (year, number, name, pdf, imported_at) VALUES (2025, ?, 'Jungle Mowgli', ?, 1)`).run(number, Buffer.from('%PDF-1.4 base'));
    }
    const [one, two] = await year();
    assert.equal((await pdf(one.id)).text, '%PDF-1.4 base');
    assert.equal((await call(`/api/attestations/${two.id}`, { method: 'DELETE', token: token('Hathi') })).status, 200);

    await link('code-1');
    assert.equal((await upload({ name: 'Jungle Mowgli', number: '1' })).data.id, one.id);
    assert.equal((await pdf(one.id)).text, '%PDF-1.7\n1');
    assert.equal(db.prepare('SELECT pdf FROM attestations').get().pdf, null);
  });

  test('what is sent must be a PDF', async () => {
    const { upload } = await withAttestations();
    assert.deepEqual((await upload({ name: 'Jungle Mowgli', pdf: Buffer.from('Nom;Prénom').toString('base64') })).data, { error: 'invalid', field: 'pdf' });
    assert.deepEqual((await upload({ name: 'Jungle Mowgli', birthDate: '14/02/2014' })).data, { error: 'invalid', field: 'birthDate' });
  });

  test('the attestations are the unit staff’s alone', async () => {
    const { upload, year, call, token } = await withAttestations();
    await upload({ name: 'Jungle Mowgli', number: '1' });
    const [a] = await year();
    assert.equal((await call('/api/attestations', { token: token('Baloo') })).data.unitStaff, false);
    for (const [method, path, body] of [
      ['GET', '/api/attestations/years/2025'],
      ['GET', '/api/attestations/people'],
      ['POST', '/api/attestations', { year: 2025, name: 'x', pdf: Buffer.from('%PDF-1.7').toString('base64') }],
      ['PATCH', `/api/attestations/${a.id}`, { personId: null }],
      ['PATCH', `/api/attestations/${a.id}`, { emails: ['kaa@example.be'] }],
      ['GET', `/api/attestations/${a.id}/pdf`],
      ['GET', `/api/attestations/${a.id}/email`],
      ['POST', `/api/attestations/${a.id}/email`],
      ['DELETE', `/api/attestations/${a.id}`],
      ['DELETE', '/api/attestations/years/2025'],
    ]) {
      assert.equal((await call(path, { method, token: token('Baloo'), body })).status, 403, `${method} ${path}`);
    }
    assert.equal((await year()).length, 1);
  });

  test('a server that sends no e-mail says so', async () => {
    const { upload, year, call, token } = await withAttestations({ smtp: false });
    await upload({ lastName: 'JUNGLE', firstName: 'MOWGLI', birthDate: '2016-03-04', number: '1' });
    const [a] = await year();
    assert.equal((await call('/api/attestations', { token: token('Hathi') })).data.mail, false);
    assert.equal((await call(`/api/attestations/${a.id}/email`, { method: 'POST', token: token('Hathi') })).data.error, 'mail_off');
  });
});

test('the attestations imported before the Drive keep their PDF and the e-mails they were sent in', () => {
  const db = new DatabaseSync(':memory:');
  db.exec('PRAGMA foreign_keys = ON');
  migrate(db, 52);
  db.exec(`INSERT INTO attestations (id, year, number, name, pdf, imported_at) VALUES (7, 2025, '1', 'Jungle Mowgli', x'25504446', 1)`);
  db.exec(`INSERT INTO emails (id, kind, recipients, subject, sent_at) VALUES (3, 'attestation', '[]', 's', 1)`);
  db.exec('INSERT INTO attestation_emails (email_id, attestation_id) VALUES (3, 7)');
  migrate(db);
  const kept = db.prepare('SELECT id, number, pdf, drive_file_id FROM attestations').get();
  assert.deepEqual([kept.id, kept.number, Buffer.from(kept.pdf).toString(), kept.drive_file_id], [7, '1', '%PDF', null]);
  assert.equal(db.prepare('SELECT attestation_id FROM attestation_emails').get().attestation_id, 7);
});
