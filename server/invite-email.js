import { letter, linkParagraph, paragraph, SIGNATURE } from './letter.js';

const DAY = new Intl.DateTimeFormat('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' });

/**
 * The e-mail by which the unit staff gives [firstName] the [code] to open their account with, until
 * [expiresAt], and the [link] that fills it in.
 */
export function inviteEmail({ firstName, code, expiresAt, link }) {
  const shown = `${code.slice(0, 5)} ${code.slice(5)}`;
  return letter('Votre invitation à rejoindre 99e Admin', [
    paragraph(`Bonjour ${firstName},`),
    paragraph('Le staff d’unité vous invite à rejoindre 99e Admin, l’application d’administration de la 99e unité scoute.'),
    linkParagraph('Pour créer votre compte, ouvrez ce lien :', link),
    {
      text: `Votre code d’invitation y est déjà rempli. Si l’application vous le demande : ${shown}`,
      html: `<p>Votre code d’invitation y est déjà rempli. Si l’application vous le demande : <strong>${shown}</strong></p>`,
    },
    paragraph(`Cette invitation sert une fois, jusqu’au ${DAY.format(expiresAt)}, et relie votre compte à votre fiche de membre : ne la transmettez à personne.`),
    paragraph('Pour toute question, répondez à cet e-mail.'),
    paragraph(SIGNATURE),
  ]);
}
