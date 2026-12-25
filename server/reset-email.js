import { letter, linkParagraph, paragraph, SIGNATURE } from './letter.js';

/** The e-mail that gives [name] the [link] to choose a new password with. */
export const resetEmail = ({ name, link }) =>
  letter('Votre nouveau mot de passe pour 99e Admin', [
    paragraph(`Bonjour ${name},`),
    linkParagraph('Pour choisir un nouveau mot de passe, ouvrez ce lien :', link),
    paragraph('Il sert une fois, pendant une heure : ne le transmettez à personne.'),
    paragraph('Si vous n’avez rien demandé, ignorez cet e-mail : votre mot de passe reste le même.'),
    paragraph(SIGNATURE),
  ]);
