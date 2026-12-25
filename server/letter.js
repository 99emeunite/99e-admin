/** How the unit staff signs its e-mails. */
export const SIGNATURE = `Le staff d’unité de la 99ème

99ème Unité Mettewie Molenbeek
Rue du Bon Pasteur, 50 – 1080 Bruxelles
www.99eme.be – su@99eme.be`;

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
