// An SMTP server as the server reaches it, for the tests: what it was sent, read as its recipient would.
import net from 'node:net';
import tls from 'node:tls';

// Encoded words that follow each other are one text: the fold between them is not part of it.
const decodeWords = (value) => value.replace(/=\?UTF-8\?B\?([^?]*)\?=(\r\n )?/g, (_, word) => Buffer.from(word, 'base64').toString());

// A message, or one of its parts: its headers and what follows them.
function open(raw) {
  const end = raw.indexOf('\r\n\r\n');
  const headers = Object.fromEntries(
    decodeWords(raw.slice(0, end))
      .replace(/\r\n /g, ' ')
      .split('\r\n')
      .map((h) => [h.slice(0, h.indexOf(': ')), h.slice(h.indexOf(': ') + 2)]),
  );
  return { headers, content: raw.slice(end + 4) };
}

// Its parts that are no group of parts themselves, decoded.
function leaves(raw) {
  const { headers, content } = open(raw);
  const boundary = /boundary="([^"]+)"/.exec(headers['Content-Type'])?.[1];
  if (!boundary) return [{ headers, bytes: Buffer.from(content, 'base64') }];
  return content
    .split(`--${boundary}`)
    .slice(1, -1)
    .flatMap((part) => leaves(part.slice(2, -2)));
}

function read(lines) {
  const raw = lines.join('\r\n');
  const { headers } = open(raw);
  const parts = leaves(raw);
  const of = (type) => parts.filter((p) => p.headers['Content-Type'].startsWith(type));
  return {
    headers,
    subject: headers.Subject,
    text: of('text/plain')[0].bytes.toString(),
    html: of('text/html')[0]?.bytes.toString() ?? null,
    images: of('image/').map((p) => ({ cid: p.headers['Content-ID'], disposition: p.headers['Content-Disposition'], png: p.bytes })),
    attachments: parts
      .filter((p) => p.headers['Content-Disposition']?.startsWith('attachment'))
      .map((p) => ({ type: p.headers['Content-Type'], disposition: p.headers['Content-Disposition'], bytes: p.bytes })),
  };
}

/**
 * [users]: the password of each user; with any, a message is taken after signing in only.
 * [keys]: { key, cert }, offered as STARTTLS, or spoken from the first byte with [tlsFromStart].
 * [refused]: the recipients the server does not take.
 * Its [messages] are { from, to, headers, subject, text, html, images, attachments, user, encrypted },
 * html null and images and attachments empty for a message of text alone; [commands] is every
 * line it received before a message's, with whether the connection was encrypted by then.
 */
export async function fakeSmtp({ users = null, keys = null, tlsFromStart = false, refused = [] } = {}) {
  const smtp = { messages: [], commands: [] };

  function session(socket, encrypted, user = null) {
    let received = '';
    let envelope = { from: null, to: [] };
    let data = null;
    const say = (line) => socket.write(`${line}\r\n`);
    function take(line) {
      if (data) {
        if (line !== '.') return data.push(line);
        smtp.messages.push({ ...envelope, ...read(data), user, encrypted });
        data = null;
        envelope = { from: null, to: [] };
        return say('250 2.0.0 Taken');
      }
      smtp.commands.push({ line, encrypted });
      const [, verb, rest] = /^(\S+)\s*(.*)$/.exec(line);
      const address = /<(.*)>/.exec(rest)?.[1];
      switch (verb.toUpperCase()) {
        case 'EHLO':
          say('250-fake');
          if (keys && !encrypted) say('250-STARTTLS');
          if (users) say('250-AUTH PLAIN');
          return say('250 SIZE 1000000');
        case 'STARTTLS':
          say('220 2.0.0 Go ahead');
          socket.removeAllListeners('data');
          return session(new tls.TLSSocket(socket, { isServer: true, secureContext: tls.createSecureContext(keys) }), true);
        case 'AUTH': {
          const [, name, password] = Buffer.from(rest.split(' ')[1], 'base64').toString().split('\0');
          if (users[name] !== password) return say('535 5.7.8 Authentication credentials invalid');
          user = name;
          return say('235 2.7.0 Signed in');
        }
        case 'MAIL':
          if (users && !user) return say('530 5.7.0 Authentication required');
          envelope.from = address;
          return say('250 2.1.0 Ok');
        case 'RCPT':
          if (refused.includes(address)) return say('550 5.1.1 No such user here');
          envelope.to.push(address);
          return say('250 2.1.5 Ok');
        case 'DATA':
          data = [];
          return say('354 Go ahead');
        case 'QUIT':
          say('221 2.0.0 Bye');
          return socket.end();
        default:
          return say('500 5.5.1 Unknown command');
      }
    }
    socket.on('error', () => {});
    socket.on('data', (chunk) => {
      received += chunk;
      for (let end; (end = received.indexOf('\r\n')) >= 0; ) {
        const line = received.slice(0, end);
        received = received.slice(end + 2);
        take(line);
      }
    });
  }

  const greet = (socket) => {
    socket.write('220 fake ESMTP\r\n');
    session(socket, tlsFromStart);
  };
  const server = tlsFromStart ? tls.createServer(keys, greet) : net.createServer(greet);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  smtp.port = server.address().port;
  smtp.close = (done) => server.close(done);
  return smtp;
}
