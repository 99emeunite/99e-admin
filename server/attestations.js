import { EMAIL_RE, HttpError, int, str } from './http.js';
import { comptaRights, isDate } from './compta.js';
import { listEveryone, parentsByPerson, recipientsOf } from './desk.js';
import { inFileName } from './drive.js';
import { letter, paragraph, SIGNATURE, UNIT_STAFF } from './letter.js';
import { ADDRESS } from './smtp.js';

// One child's attestation, as the app cuts it from the federation's PDF: three pages, about 300 kB
// with the letter's picture. The body carries it in base64.
const MAX_PDF = 4 * 1024 * 1024;
const BODY_LIMIT = 6 * 1024 * 1024;

const MAX_TYPED_EMAILS = 10;

const byName = new Intl.Collator('fr', { sensitivity: 'base' });

/** Without accents, case or punctuation: « Van den Bos-Élodie » and « VAN DEN BOS ELODIE » are one. */
const plain = (s) =>
  (s ?? '')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();

// The attestation writes names in capitals, the letter as « Jungle Mowgli » or « ELEPHANT Hathi ».
const titled = (s) => s.toLowerCase().replace(/(^|[\s'’-])(\p{L})/gu, (_, before, l) => before + l.toUpperCase());

/**
 * The member an attestation is for: the one of its name born on its birth date, else the only one
 * of its name, else the only one of its last name born that day (a first name spelt otherwise).
 */
function matchOf(a, people) {
  const named = plain(a.last_name && a.first_name ? `${a.last_name} ${a.first_name}` : a.name);
  const born = (list) => (a.birth_date ? list.filter((p) => p.birth_date === a.birth_date) : []);
  const one = (list) => (list.length === 1 ? list[0] : null);
  const sameName = people.filter((p) => plain(`${p.last_name} ${p.first_name}`) === named);
  return (
    one(born(sameName)) ??
    one(sameName) ??
    (a.last_name ? one(born(people.filter((p) => plain(p.last_name) === plain(a.last_name)))) : null)
  );
}

/** The e-mail that brings a child's parents their attestation for [year]; [name] is empty when the app could not read it. */
const attestationEmail = ({ name, year }) =>
  letter(`Attestation fiscale ${year}${name && ` : ${name}`}`, [
    paragraph('Bonjour,'),
    paragraph(`Voici l’attestation fiscale de votre enfant${name && `, ${name},`} pour l’année ${year} chez les scouts : vous la trouverez en pièce jointe.`),
    paragraph('La lettre qui l’accompagne explique comment l’utiliser dans votre déclaration d’impôt.'),
    paragraph(`Cordialement,\n\n${SIGNATURE}`),
  ]);

export function addAttestationRoutes(r, db, mailer, drive) {
  const unitStaff = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitStaff) throw new HttpError(403, 'forbidden');
  };
  const readYear = (v) => int(v, 2000, 2100, 'year');

  const people = () => db.prepare('SELECT id, first_name, last_name, birth_date, email FROM people').all();

  /**
   * The attestations of [where], each with the member it is for and whom its e-mail goes to. A
   * member's sections are those they were in during the year of expenses, which two scout years share.
   */
  const attestations = (where, ...values) => {
    const all = people();
    const byId = new Map(all.map((p) => [p.id, p]));
    const parents = parentsByPerson(db);
    const sections = new Map(
      db
        .prepare(
          `SELECT m.person_id, y.start_year, json_group_array(DISTINCT s.name) AS names
           FROM memberships m JOIN sections s ON s.id = m.section_id JOIN scout_years y ON y.id = m.scout_year_id
           GROUP BY m.person_id, y.start_year`,
        )
        .all()
        .map((m) => [`${m.person_id} ${m.start_year}`, JSON.parse(m.names)]),
    );
    const sectionsIn = (personId, year) => [...new Set([year - 1, year].flatMap((y) => sections.get(`${personId} ${y}`) ?? []))];
    return db
      .prepare(
        `SELECT a.id, a.year, a.number, a.name, a.last_name, a.first_name, a.birth_date, a.person_id, a.typed_emails,
                (SELECT e.sent_at FROM attestation_emails ae JOIN emails e ON e.id = ae.email_id
                 WHERE ae.attestation_id = a.id ORDER BY e.sent_at DESC LIMIT 1) AS sent_at,
                (SELECT e.recipients FROM attestation_emails ae JOIN emails e ON e.id = ae.email_id
                 WHERE ae.attestation_id = a.id ORDER BY e.sent_at DESC LIMIT 1) AS sent_to
         FROM attestations a ${where}`,
      )
      .all(...values)
      .map((a) => {
        const person = (a.person_id && byId.get(a.person_id)) || matchOf(a, all);
        const fromDesk = person ? recipientsOf(false, person.email, parents.get(person.id) ?? []) : [];
        const typed = !fromDesk.length && a.typed_emails !== null;
        const read = a.last_name && a.first_name ? `${titled(a.first_name)} ${titled(a.last_name)}` : titled(a.name);
        return {
          id: a.id,
          year: a.year,
          number: a.number,
          name: read,
          birthDate: a.birth_date,
          person: person
            ? { id: person.id, firstName: person.first_name, lastName: person.last_name, sections: sectionsIn(person.id, a.year) }
            : null,
          chosen: a.person_id !== null,
          emailTo: typed ? JSON.parse(a.typed_emails) : fromDesk,
          emailsTyped: typed,
          sentAt: a.sent_at,
          sentTo: a.sent_to === null ? null : JSON.parse(a.sent_to),
          sortKey: person ? `${person.last_name} ${person.first_name}` : (a.last_name ?? a.name),
        };
      })
      .sort((x, y) => byName.compare(x.sortKey, y.sortKey))
      .map(({ sortKey: _, ...a }) => a);
  };

  const attestationOf = (ctx) => {
    unitStaff(ctx);
    const [found] = attestations('WHERE a.id = ?', int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id'));
    if (!found) throw new HttpError(404, 'not_found');
    return found;
  };

  r.add('GET', '/api/attestations', (ctx) => ({
    unitStaff: comptaRights(db, ctx.user.id).unitStaff,
    linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    mail: mailer.setup !== null,
    driveLinked: !!drive.linked(),
    years: db.prepare('SELECT DISTINCT year FROM attestations ORDER BY year DESC').all().map((y) => y.year),
  }));

  r.add('GET', '/api/attestations/years/:year', (ctx) => {
    unitStaff(ctx);
    const year = readYear(ctx.params.year);
    return { year, attestations: attestations('WHERE a.year = ?', year) };
  });

  r.add('GET', '/api/attestations/people', (ctx) => {
    unitStaff(ctx);
    return { people: listEveryone(db) };
  });

  // One child's attestation, cut from the PDF of all of them by the app, which reads in it whose it
  // is. Imported again, the attestation of the same number replaces the one before, keeping the
  // member chosen for it, the addresses typed and the e-mails it was sent in.
  r.add(
    'POST',
    '/api/attestations',
    async (ctx) => {
      unitStaff(ctx);
      const b = ctx.body ?? {};
      const orNull = (v, field, max) => (v === null ? null : str(v, { max, field }) || null);
      const year = readYear(b.year);
      const number = orNull(b.number, 'number', 40);
      const name = str(b.name, { max: 200, field: 'name' });
      const lastName = orNull(b.lastName, 'lastName', 100);
      const firstName = orNull(b.firstName, 'firstName', 100);
      if (b.birthDate !== null && !isDate(b.birthDate)) throw new HttpError(400, 'invalid', { field: 'birthDate' });
      const pdf = typeof b.pdf === 'string' ? Buffer.from(b.pdf, 'base64') : Buffer.alloc(0);
      if (!pdf.subarray(0, 5).equals(Buffer.from('%PDF-'))) throw new HttpError(400, 'invalid', { field: 'pdf' });
      if (pdf.length > MAX_PDF) throw new HttpError(413, 'too_large');
      // By last name, as the Drive lists them; the name is empty when the app could not read it.
      const child = titled(lastName && firstName ? `${lastName} ${firstName}` : name) || 'Nom illisible';
      const fileId = await drive.putAttestation(year, {
        name: inFileName(`${[child, number].filter((part) => part !== null).join(' ')}.pdf`),
        type: 'application/pdf',
        bytes: pdf,
      });
      const before = db.prepare('SELECT drive_file_id FROM attestations WHERE year = ? AND number = ?').get(year, number);
      const { id } = db
        .prepare(
          `INSERT INTO attestations (year, number, name, last_name, first_name, birth_date, drive_file_id, imported_by, imported_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
           ON CONFLICT (year, number) DO UPDATE SET name = excluded.name, last_name = excluded.last_name,
             first_name = excluded.first_name, birth_date = excluded.birth_date, pdf = NULL,
             drive_file_id = excluded.drive_file_id,
             imported_by = excluded.imported_by, imported_at = excluded.imported_at
           RETURNING id`,
        )
        .get(year, number, name, lastName, firstName, b.birthDate, fileId, ctx.user.id, Date.now());
      if (before?.drive_file_id) await drive.trash(before.drive_file_id);
      return { status: 201, body: attestations('WHERE a.id = ?', id)[0] };
    },
    { bodyLimit: BODY_LIMIT },
  );

  /** The addresses typed for an attestation, each once; null for none. */
  const readEmails = (v) => {
    if (!Array.isArray(v) || v.length > MAX_TYPED_EMAILS) throw new HttpError(400, 'invalid', { field: 'emails' });
    const emails = v.map((e) => str(e, { max: 200, field: 'emails' }));
    const wrong = emails.find((e) => !EMAIL_RE.test(e) || !ADDRESS.test(e));
    if (wrong !== undefined) throw new HttpError(400, 'invalid', { field: 'emails', email: wrong });
    return emails.length ? JSON.stringify([...new Map(emails.map((e) => [e.toLowerCase(), e])).values()]) : null;
  };

  // Either the member it is for, when the one found by its name is not, or none is (null finds them
  // again by its name), or the addresses it goes to while Desk gives none.
  r.add('PATCH', '/api/attestations/:id', (ctx) => {
    const a = attestationOf(ctx);
    const { personId, emails } = ctx.body ?? {};
    if (emails !== undefined) {
      db.prepare('UPDATE attestations SET typed_emails = ? WHERE id = ?').run(readEmails(emails), a.id);
      return attestations('WHERE a.id = ?', a.id)[0];
    }
    if (personId !== null && !(Number.isInteger(personId) && db.prepare('SELECT 1 FROM people WHERE id = ?').get(personId))) {
      throw new HttpError(400, 'invalid', { field: 'personId' });
    }
    db.prepare('UPDATE attestations SET person_id = ? WHERE id = ?').run(personId, a.id);
    return attestations('WHERE a.id = ?', a.id)[0];
  });

  async function pdfOf(id) {
    const { pdf, drive_file_id } = db.prepare('SELECT pdf, drive_file_id FROM attestations WHERE id = ?').get(id);
    const bytes = drive_file_id === null ? Buffer.from(pdf) : await drive.read(drive_file_id);
    if (!bytes) throw new HttpError(404, 'attestation_file_gone');
    return bytes;
  }

  r.add('GET', '/api/attestations/:id/pdf', async (ctx) => {
    const a = attestationOf(ctx);
    return { bytes: await pdfOf(a.id), type: 'application/pdf' };
  });

  const emailOf = (a) => {
    if (!a.person && !a.emailTo.length) throw new HttpError(409, 'attestation_no_member');
    const name = a.person ? `${a.person.firstName} ${a.person.lastName}` : a.name;
    return { attachment: `${`Attestation fiscale ${a.year} ${name}`.trim()}.pdf`, ...attestationEmail({ name, year: a.year }) };
  };

  r.add('GET', '/api/attestations/:id/email', (ctx) => {
    const a = attestationOf(ctx);
    const { subject, text, attachment } = emailOf(a);
    return { to: a.emailTo, subject, text, attachment };
  });

  r.add('POST', '/api/attestations/:id/email', async (ctx) => {
    const a = attestationOf(ctx);
    const { attachment, subject, text, html } = emailOf(a);
    if (!a.emailTo.length) throw new HttpError(409, 'attestation_no_address');
    const pdf = await pdfOf(a.id);
    const sent = await mailer.send({
      kind: 'attestation',
      to: a.emailTo,
      fromName: UNIT_STAFF.name,
      subject,
      text,
      html,
      attachments: [{ name: attachment, type: 'application/pdf', bytes: pdf }],
      sentBy: ctx.user.id,
    });
    db.prepare('INSERT INTO attestation_emails (email_id, attestation_id) VALUES (?, ?)').run(sent.id, a.id);
    return { status: 201, body: { to: sent.to, sentAt: sent.sentAt } };
  });

  r.add('DELETE', '/api/attestations/:id', async (ctx) => {
    const { id } = attestationOf(ctx);
    const { drive_file_id } = db.prepare('SELECT drive_file_id FROM attestations WHERE id = ?').get(id);
    if (drive_file_id !== null) await drive.trash(drive_file_id);
    db.prepare('DELETE FROM attestations WHERE id = ?').run(id);
    return { ok: true };
  });

  // A year's attestations all at once: a file imported by mistake.
  r.add('DELETE', '/api/attestations/years/:year', async (ctx) => {
    unitStaff(ctx);
    const year = readYear(ctx.params.year);
    if (db.prepare('SELECT 1 FROM attestations WHERE year = ? AND drive_file_id IS NOT NULL').get(year)) await drive.trashAttestations(year);
    db.prepare('DELETE FROM attestations WHERE year = ?').run(year);
    return { ok: true };
  });
}
