import { escaped, page, SIGNATURE } from './letter.js';

const DAY = new Intl.DateTimeFormat('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' });

/**
 * The e-mail by which the unit staff gives [firstName] the [code] to open their account with, until
 * [expiresAt], and the [link] that fills it in.
 */
export function inviteEmail({ firstName, code, expiresAt, link }) {
  const shown = `${code.slice(0, 5)} ${code.slice(5)}`;
  const p = (text) => ({ text, html: `<p>${escaped(text).replaceAll('\n', '<br>')}</p>` });
  const blocks = [
    p(`Bonjour ${firstName},`),
    p('Le staff d’unité vous invite à rejoindre 99e Admin, l’application d’administration de la 99e unité scoute.'),
    {
      text: `Pour créer votre compte, ouvrez ce lien :\n${link}`,
      html: `<p>Pour créer votre compte, ouvrez ce lien :<br><a href="${escaped(link)}">${escaped(link)}</a></p>`,
    },
    {
      text: `Votre code d’invitation y est déjà rempli. Si l’application vous le demande : ${shown}`,
      html: `<p>Votre code d’invitation y est déjà rempli. Si l’application vous le demande : <strong>${shown}</strong></p>`,
    },
    p(`Cette invitation sert une fois, jusqu’au ${DAY.format(expiresAt)}, et relie votre compte à votre fiche de membre : ne la transmettez à personne.`),
    p('Pour toute question, répondez à cet e-mail.'),
    p(SIGNATURE),
  ];
  return {
    subject: 'Votre invitation à rejoindre 99e Admin',
    text: `${blocks.map((b) => b.text).join('\n\n')}\n`,
    html: page(blocks.map((b) => b.html)),
  };
}
