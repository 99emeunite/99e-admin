import { HttpError } from './http.js';

const MAX_LENGTH = 20_000;
const MAX_LINK = 2000;

const isTrue = (v) => v === true;
const isBetween = (min, max) => (v) => Number.isInteger(v) && v >= min && v <= max;
// What the app's editor (app/lib/ui/rich_text.dart) puts on a text. It cannot open a document with
// any other attribute.
const ATTRIBUTES = {
  b: isTrue,
  i: isTrue,
  u: isTrue,
  a: (v) => typeof v === 'string' && v.length <= MAX_LINK && /^https?:\/\//.test(v),
  heading: isBetween(1, 3),
  block: (v) => ['ul', 'ol', 'cl', 'code', 'quote'].includes(v),
  checked: isTrue,
  indent: isBetween(1, 8),
};

const isObject = (v) => typeof v === 'object' && v !== null && !Array.isArray(v);
const isInsert = (op) =>
  isObject(op) &&
  typeof op.insert === 'string' &&
  op.insert !== '' &&
  (op.attributes === undefined ||
    (isObject(op.attributes) && Object.entries(op.attributes).every(([key, value]) => Object.hasOwn(ATTRIBUTES, key) && ATTRIBUTES[key](value))));

/**
 * The rich text [ops] as the database keeps it, null for none: a Delta, the texts of the document
 * one after the other, each with its attributes, those of a line on the newline that ends it.
 */
export function readRichText(ops, field) {
  if (ops === null) return null;
  const valid =
    Array.isArray(ops) && ops.length > 0 && ops.every(isInsert) && ops.at(-1).insert.endsWith('\n') && ops.reduce((length, op) => length + op.insert.length, 0) <= MAX_LENGTH;
  if (!valid) throw new HttpError(400, 'invalid', { field });
  return JSON.stringify(ops.map(({ insert, attributes }) => ({ insert, attributes })));
}

export const richTextJson = (kept) => (kept === null ? null : JSON.parse(kept));
