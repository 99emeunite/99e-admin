import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { contact, csv, line, mowgli } from './desk-file.js';
import { fakeSmtp } from './fake-smtp.js';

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
 * Bagheera are the unit staff.
 */
async function withAttestations({ smtp = true } = {}) {
  const server = smtp ? await fakeSmtp() : null;
  if (server) servers.push(server);
  const s = await startUnit(servers, server ? { smtpHost: '127.0.0.1', smtpPort: server.port, mailFrom: '99e Admin <admin@99e.example>' } : {});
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
  return { ...s, smtp: server, upload, year, personId, token };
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
    assert.deepEqual(gris.person.sections, ['MEUTE FLEUR ROUGE']);
    assert.equal(gris.birthDate, '2016-07-08');
    assert.equal(gris.number, '2025087A');
    // Of two members of the name, without a birth date to tell them apart: neither.
    await upload({ name: 'Jungle Gris', number: '2025092A' });
    assert.equal((await year()).find((a) => a.number === '2025092A').person, null);

    const module = (await call('/api/attestations', { token: token('Hathi') })).data;
    assert.deepEqual(module, { unitStaff: true, linked: true, mail: true, years: [2025] });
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
    assert.equal(message.headers['Reply-To'], 'Staff d’unité de la 99ème <su@99eme.be>');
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

  test('imported again, an attestation of the same number replaces the one before, its member chosen by hand and its e-mails kept', async () => {
    const { upload, year, call, token, personId, base } = await withAttestations();
    const first = (await upload({ lastName: 'MILAN', firstName: 'CHIL', number: '2025090A', pdf: Buffer.from('%PDF-1.4 first').toString('base64') })).data;
    await call(`/api/attestations/${first.id}`, { method: 'PATCH', token: token('Hathi'), body: { personId: await personId('louveteaux', 'Mowgli') } });
    await call(`/api/attestations/${first.id}/email`, { method: 'POST', token: token('Hathi') });
    const again = await upload({ lastName: 'MILAN', firstName: 'CHIL', number: '2025090A', pdf: Buffer.from('%PDF-1.4 second').toString('base64') });
    assert.equal(again.data.id, first.id);
    const [kept] = await year();
    assert.deepEqual([forWhom(kept), kept.chosen, typeof kept.sentAt], [['Chil Milan', 'Mowgli Jungle'], true, 'number']);
    const res = await fetch(`${base}/api/attestations/${first.id}/pdf`, { headers: { Authorization: `Bearer ${token('Hathi')}` } });
    assert.equal(res.headers.get('content-type'), 'application/pdf');
    assert.equal(Buffer.from(await res.arrayBuffer()).toString(), '%PDF-1.4 second');
  });

  test('an attestation is deleted alone, or with all those of its year', async () => {
    const { upload, year, call, token } = await withAttestations();
    await upload({ name: 'Jungle Mowgli', number: '1' });
    await upload({ name: 'Jungle Gris', number: '2' });
    await upload({ name: 'Jungle Mowgli', number: '1', year: 2024 });
    const [, one] = await year();
    assert.equal((await call(`/api/attestations/${one.id}`, { method: 'DELETE', token: token('Hathi') })).status, 200);
    assert.deepEqual((await year()).map((a) => a.number), ['2']);
    await call('/api/attestations/years/2025', { method: 'DELETE', token: token('Hathi') });
    assert.deepEqual((await call('/api/attestations', { token: token('Hathi') })).data.years, [2024]);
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
