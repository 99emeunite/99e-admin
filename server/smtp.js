import crypto from 'node:crypto';
import net from 'node:net';
import os from 'node:os';
import tls from 'node:tls';

const CRLF = '\r\n';

/** An address a command can carry: printable ASCII, without the brackets that close its argument. */
export const ADDRESS = /^[!-;=?A-~]+@[!-;=?A-~]+$/;

// A server may refuse a greeting that is no domain name, such as a container's host name.
const CLIENT = /^[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(os.hostname()) ? os.hostname() : '[127.0.0.1]';

// RFC 2047: an encoded word is 75 characters at most and never holds part of a character, hence
// 45 bytes of text in each.
function encoded(text) {
  const words = [''];
  for (const char of text) {
    if (Buffer.byteLength(words.at(-1) + char) > 45) words.push('');
    words[words.length - 1] += char;
  }
  return words.map((w) => `=?UTF-8?B?${Buffer.from(w).toString('base64')}?=`).join(`${CRLF} `);
}
const ascii = (text) => /^[ -~]*$/.test(text);
// A line break in a name or a subject would start a header of its own.
const oneLine = (text) => text.replace(/[\x00-\x1f\x7f]+/g, ' ');
function mailbox({ name, address }) {
  if (!name) return address;
  const shown = oneLine(name);
  return `${ascii(shown) ? `"${shown.replace(/["\\]/g, '\\$&')}"` : encoded(shown)} <${address}>`;
}

const crlf = (text) => Buffer.from(text.replace(/\r?\n/g, CRLF));
const part = (type, bytes, headers = []) => [`Content-Type: ${type}`, 'Content-Transfer-Encoding: base64', ...headers, '', ...bytes.toString('base64').match(/.{1,76}/g)];

// RFC 2231: a name outside ASCII is written percent-encoded, in UTF-8.
function fileName(name) {
  const shown = oneLine(name);
  if (ascii(shown) && !/["\\]/.test(shown)) return `filename="${shown}"`;
  return `filename*=UTF-8''${encodeURIComponent(shown).replace(/['()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`)}`;
}

// What a mail reader shows, then the files that come with it.
function body({ attachments = [], ...shown }) {
  if (!attachments.length) return readable(shown);
  const mixed = crypto.randomUUID();
  return [
    `Content-Type: multipart/mixed; boundary="${mixed}"`,
    '',
    `--${mixed}`,
    ...readable(shown),
    ...attachments.flatMap((a) => [`--${mixed}`, ...part(a.type, a.bytes, [`Content-Disposition: attachment; ${fileName(a.name)}`])]),
    `--${mixed}--`,
  ];
}

// The text alone, or beside it the page a mail reader shows instead, with the images it draws.
function readable({ text, html, images = [] }) {
  const plain = part('text/plain; charset=utf-8', crlf(text));
  if (!html) return plain;
  const [either, page] = [crypto.randomUUID(), crypto.randomUUID()];
  return [
    `Content-Type: multipart/alternative; boundary="${either}"`,
    '',
    `--${either}`,
    ...plain,
    `--${either}`,
    `Content-Type: multipart/related; boundary="${page}"`,
    '',
    `--${page}`,
    ...part('text/html; charset=utf-8', crlf(html)),
    ...images.flatMap((i) => [`--${page}`, ...part('image/png', i.png, [`Content-ID: <${i.cid}>`, `Content-Disposition: inline; filename="${i.name}"`])]),
    `--${page}--`,
    `--${either}--`,
  ];
}

// The message as the server takes it after DATA. None of its lines starts with a dot: they are
// headers, base64, or the dashes of a boundary.
function compose({ from, to, replyTo, subject, ...content }) {
  const title = oneLine(subject);
  return [
    `From: ${mailbox(from)}`,
    `To: ${to.join(`,${CRLF} `)}`,
    ...(replyTo ? [`Reply-To: ${mailbox(replyTo)}`] : []),
    `Subject: ${ascii(title) ? title : encoded(title)}`,
    `Date: ${new Date().toUTCString().replace('GMT', '+0000')}`,
    `Message-ID: <${crypto.randomUUID()}@${from.address.split('@')[1]}>`,
    'MIME-Version: 1.0',
    ...body(content),
  ].join(CRLF);
}

// Resolves once the socket is connected, or encrypted. A silence of [timeoutMs] ends the connection.
function opened(socket, event, timeoutMs) {
  socket.setTimeout(timeoutMs, () => socket.destroy(new Error('SMTP: the server stopped answering')));
  return new Promise((resolve, reject) => {
    socket.once(event, resolve);
    socket.once('error', reject);
  });
}

// The server's answers, one at a time. An answer of several lines has a dash after the code of each
// but the last.
function converse(socket) {
  let received = '';
  let failure = null;
  let wake = () => {};
  socket.on('data', (chunk) => {
    received += chunk.toString('latin1');
    wake();
  });
  socket.on('error', (err) => {
    failure = err;
    wake();
  });
  socket.on('close', () => {
    failure ??= new Error('SMTP: the server closed the connection');
    wake();
  });
  const answer = () =>
    new Promise((resolve, reject) => {
      wake = () => {
        const m = /^(?:\d{3}-.*\r?\n)*(\d{3})(?: .*)?\r?\n/.exec(received);
        if (m) {
          received = received.slice(m[0].length);
          resolve({ code: Number(m[1]), text: m[0].trimEnd() });
        } else if (failure) reject(failure);
      };
      wake();
    });
  /** [shown] stands for [line] in an error: a password, or a whole message, is not logged. */
  async function command(line, expected, shown = line) {
    if (line !== null) socket.write(line + CRLF);
    const got = await answer();
    if (!expected.includes(got.code)) throw new Error(`SMTP: « ${got.text} » to ${shown}`);
    return got.text;
  }
  return { command };
}

/**
 * Sends a message { from: { name, address }, to: [address], subject, text }, whose answers go to
 * replyTo ({ name, address }) if it has one, through the SMTP server at [host]:[port], signed in as
 * [user] if given. With html, a mail reader shows that page instead of the text, and in it each
 * of images ({ cid, name, png }) where the page says « cid:… ». Each of attachments ({ name, type,
 * bytes }) comes with it as a file. Port 465 speaks TLS from its first byte
 * ([tlsFromStart]); on another the connection starts plain and upgrades when the server offers it.
 * [trust] adds to the TLS options: the tests' certificate authority. It gives up on a server silent
 * for [timeoutMs]: less than the application's wait for an answer (20 s), which then reads why.
 */
export function smtpSender({ host, port, user = null, password = null, tlsFromStart = port === 465, trust = {}, timeoutMs = 10_000 }) {
  return async function send(mail) {
    let socket = tlsFromStart ? tls.connect({ host, port, ...trust }) : net.connect({ host, port });
    try {
      await opened(socket, tlsFromStart ? 'secureConnect' : 'connect', timeoutMs);
      let smtp = converse(socket);
      await smtp.command(null, [220], 'the connection');
      const offers = await smtp.command(`EHLO ${CLIENT}`, [250]);
      if (!socket.encrypted && /^250[ -]STARTTLS\s*$/im.test(offers)) {
        await smtp.command('STARTTLS', [220]);
        // Under TLS the plain socket carries the bytes and reads none itself: it would time out.
        socket.setTimeout(0);
        socket = tls.connect({ socket, servername: host, ...trust });
        await opened(socket, 'secureConnect', timeoutMs);
        smtp = converse(socket);
        await smtp.command(`EHLO ${CLIENT}`, [250]);
      }
      if (user) {
        if (!socket.encrypted) throw new Error('SMTP: the server offers no TLS to send the password under');
        await smtp.command(`AUTH PLAIN ${Buffer.from(`\0${user}\0${password}`).toString('base64')}`, [235], 'AUTH PLAIN');
      }
      await smtp.command(`MAIL FROM:<${mail.from.address}>`, [250]);
      for (const to of mail.to) await smtp.command(`RCPT TO:<${to}>`, [250, 251]);
      await smtp.command('DATA', [354]);
      await smtp.command(`${compose(mail)}${CRLF}.`, [250], 'the message');
      // The server has the message: whatever it answers to the goodbye, it is sent.
      await smtp.command('QUIT', [221]).catch(() => {});
    } finally {
      socket.destroy();
    }
  };
}
