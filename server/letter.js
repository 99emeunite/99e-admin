/** The name the unit staff's own e-mails come under, and the address a member writes to it at: prod's MAIL_FROM. */
export const UNIT_STAFF = { name: 'Staff d’unité de la 99ème', address: 'admin@99eme.be' };

/** How the unit staff signs its e-mails. */
export const SIGNATURE = `Le staff d’unité de la 99ème

99ème Unité Mettewie Molenbeek
Rue du Bon Pasteur, 50 – 1080 Bruxelles
www.99eme.be – ${UNIT_STAFF.address}`;

export const euros = (cents) => `${String(Math.floor(cents / 100)).replace(/\B(?=(\d{3})+$)/g, ' ')},${String(cents % 100).padStart(2, '0')} €`;
export const escaped = (text) => text.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
export const spaced = (iban) => iban.replace(/(.{4})(?=.)/g, '$1 ');

/** The page of an e-mail, of its [blocks] in HTML. */
export const page = (blocks) =>
  [
    '<!DOCTYPE html>',
    '<html lang="fr">',
    '<body style="font-family: Arial, Helvetica, sans-serif; font-size: 15px; line-height: 1.5; color: #011831;">',
    ...blocks,
    '</body>',
    '</html>',
    '',
  ].join('\n');

/** A paragraph of a [letter]. */
export const paragraph = (text) => ({ text, html: `<p>${escaped(text).replaceAll('\n', '<br>')}</p>` });

/** A paragraph of a [letter]: [text], then the [link] to open. */
export const linkParagraph = (text, link) => ({
  text: `${text}\n${link}`,
  html: `<p>${escaped(text)}<br><a href="${escaped(link)}">${escaped(link)}</a></p>`,
});

/** The e-mail of [blocks], each in [text] and in [html]. */
export const letter = (subject, blocks) => ({
  subject,
  text: `${blocks.map((b) => b.text).join('\n\n')}\n`,
  html: page(blocks.map((b) => b.html)),
});
