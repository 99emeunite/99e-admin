import { HttpError } from './http.js';
import { ADDRESS, smtpSender } from './smtp.js';

const emailJson = (e) => ({
  id: e.id,
  kind: e.kind,
  to: JSON.parse(e.recipients),
  subject: e.subject,
  sentBy: e.sent_by_name,
  sentAt: e.sent_at,
  error: e.error,
});

// « 99e Admin <compta@example.be> », or the address alone.
function mailbox(text) {
  const named = /^(.*)<(.+)>$/.exec(text);
  const [name, address] = named ? [named[1].trim(), named[2].trim()] : ['', text];
  if (!ADDRESS.test(address)) throw new Error(`MAIL_FROM gives no address to send from: « ${text} »`);
  return { name, address };
}

/**
 * Every e-mail of the server leaves from here. [smtp] ({ host, port, user, password }) is null on
 * a server that sends none; [from] is then not read. [onlyTo] lists who may receive one, each an
 * address or the « @domain » of several; empty, anyone may. A server for tests is given such a
 * list, or an SMTP server that delivers nothing: it never writes to a member.
 */
export function createMailer(db, { smtp, from, onlyTo }) {
  const deliver = smtp && smtpSender(smtp);
  const sender = smtp && mailbox(from ?? '');
  const tests = onlyTo.map((a) => a.toLowerCase());
  const mayReceive = (address) =>
    tests.length === 0 || tests.some((t) => (t.startsWith('@') ? address.toLowerCase().endsWith(t) : address.toLowerCase() === t));

  const emails = (where = '', ...values) =>
    db
      .prepare(
        `SELECT e.id, e.kind, e.recipients, e.subject, e.sent_at, e.error, u.name AS sent_by_name
         FROM emails e LEFT JOIN users u ON u.id = e.sent_by ${where} ORDER BY e.id DESC LIMIT 50`,
      )
      .all(...values)
      .map(emailJson);

  /**
   * Sends one e-mail to all of [to] and records it, sent or not; [sentBy] is the account that asked.
   * It leaves from the server's address, under [fromName] if given, else the server's own name.
   * Its answers go to [replyTo] ({ name, address }) if given, else to the server's own address.
   * [html] and [images] are the page a mail reader shows instead of [text], and [attachments] the
   * files that come with it (smtp.js).
   */
  async function send({ kind, to, fromName = sender?.name, replyTo, subject, text, html, images, attachments, sentBy }) {
    if (!smtp) throw new HttpError(409, 'mail_off');
    if (![...to, ...(replyTo ? [replyTo.address] : [])].every((a) => ADDRESS.test(a))) throw new HttpError(400, 'invalid', { field: 'email' });
    const refused = to.filter((a) => !mayReceive(a));
    if (refused.length) throw new HttpError(409, 'mail_tests_only', { emails: refused });
    let error = null;
    try {
      await deliver({ from: { ...sender, name: fromName }, to, replyTo, subject, text, html, images, attachments });
    } catch (err) {
      console.error(`E-mail not sent: ${err.message}`);
      error = err.message;
    }
    const { id } = db
      .prepare('INSERT INTO emails (kind, recipients, subject, sent_by, sent_at, error) VALUES (?, ?, ?, ?, ?, ?) RETURNING id')
      .get(kind, JSON.stringify(to), subject, sentBy, Date.now(), error);
    if (error) throw new HttpError(503, 'mail_unavailable');
    return emails('WHERE e.id = ?', id)[0];
  }

  return {
    setup: smtp ? { host: smtp.host, port: smtp.port, user: smtp.user, from, onlyTo } : null,
    emails,
    send,
  };
}

export function addMailRoutes(r, mailer) {
  const admin = { auth: 'admin' };
  r.add('GET', '/api/admin/mail', () => ({ mail: mailer.setup, emails: mailer.emails() }), admin);
  r.add(
    'POST',
    '/api/admin/mail/test',
    async (ctx) => ({
      status: 201,
      body: await mailer.send({
        kind: 'test',
        to: [ctx.user.email],
        subject: 'E-mail d’essai de 99e Admin',
        text: `Bonjour ${ctx.user.name},\n\nVous avez demandé cet e-mail d’essai depuis le mode admin de 99e Admin : le serveur envoie bien ses e-mails.\n`,
        sentBy: ctx.user.id,
      }),
    }),
    admin,
  );
}
