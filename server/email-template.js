import { HttpError, str } from './http.js';
import { escaped, page } from './letter.js';

const BOLD = /\*\*(.+?)\*\*/g;
const FIELD = /\{([^{}\n]*)\}/g;

export const fieldsOf = (text) => [...text.matchAll(FIELD)].map((m) => m[1]);

/**
 * The e-mail of [template], what stands between « ** » in bold, each field replaced by its value in
 * [values]: a text, or { text, html } for what a page shows otherwise.
 */
export function filled({ subject, body }, values) {
  const text = (source) => source.replace(BOLD, '$1').replace(FIELD, (_, f) => values[f].text ?? values[f]);
  const html = (source) =>
    escaped(source)
      .replace(BOLD, '<strong>$1</strong>')
      .replace(FIELD, (_, f) => values[f].html ?? escaped(values[f]))
      .replaceAll('\n', '<br>');
  return {
    subject: text(subject),
    text: `${text(body)}\n`,
    html: page(body.split(/\n{2,}/).map((p) => `<p>${html(p)}</p>`)),
  };
}

/**
 * The texts of the e-mails of some [kinds], each the default one until another is written in its
 * place. A kind is { subject, body, fields, bodyFields, required, errors }: its default text, the
 * fields it may hold, those only its body may, the one its body must, and the errors that refuse a
 * text with other fields, or without that one.
 */
export function emailTemplates(db, kinds) {
  const original = ({ subject, body }) => ({ subject, body });
  const read = (kind) => db.prepare('SELECT subject, body FROM email_templates WHERE kind = ?').get(kind) ?? original(kinds[kind]);
  const json = (kind) => ({ ...read(kind), default: original(kinds[kind]) });
  const write = (kind, given) => {
    const { fields, bodyFields, required, errors } = kinds[kind];
    // An accent typed on some keyboards is a character of its own, which no field's name has.
    const text = (field, max) => str(given?.[field], { min: 1, max, field }).normalize('NFC').replace(/\r\n?/g, '\n');
    const subject = text('subject', 200);
    const body = text('body', 20_000);
    const refused = new Set([
      ...fieldsOf(subject).filter((f) => !fields.includes(f)),
      ...fieldsOf(body).filter((f) => !fields.includes(f) && !bodyFields.includes(f)),
    ]);
    if (refused.size) throw new HttpError(400, errors.fields, { fields: [...refused] });
    if (!fieldsOf(body).includes(required)) throw new HttpError(400, errors.required);
    db.prepare(
      `INSERT INTO email_templates (kind, subject, body, updated_at) VALUES (?, ?, ?, ?)
       ON CONFLICT (kind) DO UPDATE SET subject = excluded.subject, body = excluded.body, updated_at = excluded.updated_at`,
    ).run(kind, subject, body, Date.now());
    return json(kind);
  };
  return { read, json, write };
}
