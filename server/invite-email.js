import { escaped, page } from './letter.js';

const DAY = new Intl.DateTimeFormat('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' });

/**
 * The e-mail that gives [firstName] the [code] to open their account with, until [expiresAt], on
 * the application at [url]. Its answers go to [admin], the name of who invites them.
 */
export function inviteEmail({ firstName, code, expiresAt, url, admin }) {
  const shown = `${code.slice(0, 5)} ${code.slice(5)}`;
  const until = DAY.format(expiresAt);
  const p = (text) => ({ text, html: `<p>${escaped(text)}</p>` });
  const blocks = [
    p(`Bonjour ${firstName},`),
    p(`${admin} vous invite à rejoindre 99e Admin, l’application d’administration de la 99e unité scoute.`),
    { text: `Votre code d’invitation : ${shown}`, html: `<p>Votre code d’invitation : <strong>${shown}</strong></p>` },
    {
      text: `Pour ouvrir votre compte, allez sur ${url}, choisissez « J’ai reçu un code d’invitation » et entrez ce code.`,
      html: `<p>Pour ouvrir votre compte, allez sur <a href="${escaped(url)}">${escaped(url)}</a>, choisissez « J’ai reçu un code d’invitation » et entrez ce code.</p>`,
    },
    p(`Il sert une fois, jusqu’au ${until}, et relie votre compte à votre fiche de membre : ne le transmettez à personne.`),
    p(`Pour toute question, répondez à cet e-mail : il arrive chez ${admin}.`),
  ];
  return {
    subject: 'Votre invitation à rejoindre 99e Admin',
    text: `${blocks.map((b) => b.text).join('\n\n')}\n`,
    html: page(blocks.map((b) => b.html)),
  };
}
