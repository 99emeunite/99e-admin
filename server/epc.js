// A payment QR code's communication holds 140 characters (EPC069-12).
const COMMUNICATION = 140;

/**
 * The SEPA character set, which every bank takes in a transfer's communication: Latin letters
 * without accents, digits and a few signs.
 */
export const sepa = (text) =>
  text
    .normalize('NFD')
    .replace(/\p{Mn}/gu, '')
    .replace(/×/g, 'x')
    .replace(/’/g, "'")
    .replace(/[œŒæÆß]/g, (c) => ({ œ: 'oe', Œ: 'OE', æ: 'ae', Æ: 'AE', ß: 'ss' })[c])
    .replace(/[^A-Za-z0-9/\-?:().,'+ ]/g, ' ')
    .replace(/ {2,}/g, ' ')
    .trim()
    .slice(0, COMMUNICATION);

/** 12,50 € as a payment QR code writes it: EUR12.50. */
const epcAmount = (cents) => `EUR${Math.floor(cents / 100)}.${String(cents % 100).padStart(2, '0')}`;

/**
 * The text of a payment QR code (EPC069-12, version 002, in UTF-8: a SEPA credit transfer), which a
 * banking app reads to fill a transfer. No BIC: within the SEPA area the IBAN is enough.
 */
export const epc = ({ holder, iban }, amount, communication) =>
  ['BCD', '002', '1', 'SCT', '', holder, iban, epcAmount(amount), '', '', communication].join('\n');
