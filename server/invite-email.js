import { filled } from './email-template.js';
import { escaped, SIGNATURE } from './letter.js';

const DAY = new Intl.DateTimeFormat('fr-BE', { day: '2-digit', month: '2-digit', year: 'numeric', timeZone: 'Europe/Brussels' });

/** The unit staff's e-mail that invites an animateur (email-template.js). */
export const INVITE_EMAIL = {
  subject: 'Votre invitation à rejoindre 99e Admin',
  body: `Bonjour {prénom},

Le staff d’unité vous invite à rejoindre 99e Admin, l’application d’administration de la 99e unité scoute.

Pour créer votre compte, ouvrez ce lien :
{lien}

Votre code d’invitation y est déjà rempli. Si l’application vous le demande : **{code}**

Cette invitation sert une fois, jusqu’au {date limite}, et relie votre compte à votre fiche de membre : ne la transmettez à personne.

Pour toute question, répondez à cet e-mail.

${SIGNATURE}`,
  fields: ['prénom', 'nom', 'date limite'],
  // The subjects of the e-mails sent are kept and listed: a code that opens an account is not to be there.
  bodyFields: ['lien', 'code'],
  required: 'lien',
  errors: { fields: 'invite_template_fields', required: 'invite_template_link' },
};

/**
 * The e-mail that gives [firstName] [lastName] the [code] to open their account with, until
 * [expiresAt], and the [link] that fills it in.
 */
export const inviteEmail = (template, { firstName, lastName, code, expiresAt, link }) =>
  filled(template, {
    prénom: firstName,
    nom: lastName,
    'date limite': DAY.format(expiresAt),
    lien: { text: link, html: `<a href="${escaped(link)}">${escaped(link)}</a>` },
    code: `${code.slice(0, 5)} ${code.slice(5)}`,
  });
