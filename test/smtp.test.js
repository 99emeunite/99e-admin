import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import fs from 'node:fs';
import net from 'node:net';
import os from 'node:os';
import path from 'node:path';
import { smtpSender } from '../server/smtp.js';
import { fakeSmtp } from './fake-smtp.js';

// A certificate for « localhost », signed by itself: the tests' server shows it, and their client trusts it alone.
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'smtp-test-'));
execFileSync('openssl', ['req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=localhost', '-keyout', path.join(dir, 'key.pem'), '-out', path.join(dir, 'cert.pem')], { stdio: 'ignore' });
const keys = { key: fs.readFileSync(path.join(dir, 'key.pem')), cert: fs.readFileSync(path.join(dir, 'cert.pem')) };
const trust = { ca: keys.cert };
after(() => fs.rmSync(dir, { recursive: true }));

const servers = [];
after(() => servers.forEach((s) => s.close()));
async function server(options) {
  const smtp = await fakeSmtp(options);
  servers.push(smtp);
  return smtp;
}

const from = { name: '99e Admin', address: 'compta@99e.example' };
const mail = { from, to: ['akela@example.be'], subject: 'Rappel', text: 'Bonjour' };
const sent = (smtp) => smtp.commands.map((c) => c.line.split(' ')[0]);

describe('The SMTP client', () => {
  test('a message arrives as written: its accents, its long lines, a line of one dot, to each recipient', async () => {
    const smtp = await server();
    const text = `Bonjour Raksha,\n\nIl vous reste 12,50 € à payer pour le camp d’été.\n.\n..\n${'Une longue ligne. '.repeat(80)}\n`;
    await smtpSender({ host: '127.0.0.1', port: smtp.port })({
      from: { name: 'Unité « 99e »', address: 'compta@99e.example' },
      to: ['raksha@example.be', 'pere@example.be'],
      subject: 'Rappel : ce qu’il vous reste à payer pour le camp d’été des louveteaux, à Sainte-Cécile',
      text,
    });
    const [message] = smtp.messages;
    assert.equal(message.from, 'compta@99e.example');
    assert.deepEqual(message.to, ['raksha@example.be', 'pere@example.be']);
    assert.equal(message.headers.From, 'Unité « 99e » <compta@99e.example>');
    assert.equal(message.headers.To, 'raksha@example.be, pere@example.be');
    assert.equal(message.subject, 'Rappel : ce qu’il vous reste à payer pour le camp d’été des louveteaux, à Sainte-Cécile');
    assert.equal(message.text, text.replaceAll('\n', '\r\n'));
    assert.match(message.headers.Date, /^\w{3}, \d{2} \w{3} \d{4} \d{2}:\d{2}:\d{2} \+0000$/);
    assert.match(message.headers['Message-ID'], /^<[0-9a-f-]{36}@99e\.example>$/);
  });

  test('a file comes with the message under its name, accents included, and its bytes as they are', async () => {
    const smtp = await server();
    const pdf = Buffer.from('%PDF-1.7\n\u00e2\u00e3 stream\n');
    await smtpSender({ host: '127.0.0.1', port: smtp.port })({
      ...mail,
      attachments: [
        { name: 'Attestation Élodie Van den Bos.pdf', type: 'application/pdf', bytes: pdf },
        { name: 'Attestation Mowgli.pdf', type: 'application/pdf', bytes: pdf },
      ],
    });
    const [message] = smtp.messages;
    assert.equal(message.text, 'Bonjour');
    assert.deepEqual(
      message.attachments.map((a) => [a.type, a.disposition, a.bytes.equals(pdf)]),
      [
        ['application/pdf', "attachment; filename*=UTF-8''Attestation%20%C3%89lodie%20Van%20den%20Bos.pdf", true],
        ['application/pdf', 'attachment; filename="Attestation Mowgli.pdf"', true],
      ],
    );
  });

  test('a line break in a subject or in a sender’s name starts no header of its own', async () => {
    const smtp = await server();
    await smtpSender({ host: '127.0.0.1', port: smtp.port })({
      ...mail,
      from: { name: 'Akela\r\nBcc: autre@example.be', address: 'compta@99e.example' },
      subject: 'Rappel\r\nBcc: autre@example.be',
    });
    const [message] = smtp.messages;
    assert.equal(message.subject, 'Rappel Bcc: autre@example.be');
    assert.equal(message.headers.From, '"Akela Bcc: autre@example.be" <compta@99e.example>');
    assert.equal(message.headers.Bcc, undefined);
    assert.deepEqual(message.to, ['akela@example.be']);
  });

  test('on a server that offers STARTTLS, the password and the message go under TLS', async () => {
    const smtp = await server({ keys, users: { scouts: 'secret' } });
    await smtpSender({ host: 'localhost', port: smtp.port, user: 'scouts', password: 'secret', trust })(mail);
    assert.deepEqual(sent(smtp), ['EHLO', 'STARTTLS', 'EHLO', 'AUTH', 'MAIL', 'RCPT', 'DATA', 'QUIT']);
    assert.deepEqual(smtp.commands.filter((c) => !c.encrypted).map((c) => c.line.split(' ')[0]), ['EHLO', 'STARTTLS']);
    assert.deepEqual(smtp.messages.map((m) => [m.user, m.encrypted, m.text]), [['scouts', true, 'Bonjour']]);
  });

  test('a server that speaks TLS from the first byte, as on port 465, gets them under TLS too', async () => {
    const smtp = await server({ keys, tlsFromStart: true, users: { scouts: 'secret' } });
    await smtpSender({ host: 'localhost', port: smtp.port, tlsFromStart: true, user: 'scouts', password: 'secret', trust })(mail);
    assert.deepEqual(sent(smtp), ['EHLO', 'AUTH', 'MAIL', 'RCPT', 'DATA', 'QUIT']);
    assert.deepEqual(smtp.messages.map((m) => [m.user, m.encrypted]), [['scouts', true]]);
  });

  test('a server that offers no TLS is not given the password', async () => {
    const smtp = await server({ users: { scouts: 'secret' } });
    await assert.rejects(smtpSender({ host: '127.0.0.1', port: smtp.port, user: 'scouts', password: 'secret' })(mail), /no TLS/);
    assert.deepEqual(sent(smtp), ['EHLO']);
    assert.deepEqual(smtp.messages, []);
  });

  test('a server whose certificate is not trusted gets neither the password nor the message', async () => {
    const smtp = await server({ keys, users: { scouts: 'secret' } });
    await assert.rejects(smtpSender({ host: 'localhost', port: smtp.port, user: 'scouts', password: 'secret' })(mail), /self-signed certificate/);
    assert.deepEqual(sent(smtp), ['EHLO', 'STARTTLS']);
    assert.deepEqual(smtp.messages, []);
  });

  test('a wrong password: the error says the server’s answer and not the password', async () => {
    const smtp = await server({ keys, users: { scouts: 'secret' } });
    const failed = await smtpSender({ host: 'localhost', port: smtp.port, user: 'scouts', password: 'wrong horse', trust })(mail).catch((err) => err);
    assert.equal(failed.message, 'SMTP: « 535 5.7.8 Authentication credentials invalid » to AUTH PLAIN');
    assert.deepEqual(smtp.messages, []);
  });

  test('a server that stops answering is given up on', async () => {
    const mute = net.createServer((socket) => socket.write('220 fake ESMTP\r\n'));
    servers.push(mute);
    await new Promise((r) => mute.listen(0, '127.0.0.1', r));
    await assert.rejects(smtpSender({ host: '127.0.0.1', port: mute.address().port, timeoutMs: 100 })(mail), /stopped answering/);
  });

  test('a recipient the server refuses: the message is not sent to the others either', async () => {
    const smtp = await server({ refused: ['parti@example.be'] });
    const failed = await smtpSender({ host: '127.0.0.1', port: smtp.port })({ ...mail, to: ['akela@example.be', 'parti@example.be'] }).catch((err) => err);
    assert.equal(failed.message, 'SMTP: « 550 5.1.1 No such user here » to RCPT TO:<parti@example.be>');
    assert.deepEqual(smtp.messages, []);
  });
});
