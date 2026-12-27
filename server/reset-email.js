import { letter, linkParagraph, paragraph, SIGNATURE } from './letter.js';

/** The e-mail that gives [name] the [link] to choose a new password with. */
export const resetEmail = ({ name, link }) =>
  letter('Ton nouveau mot de passe pour 99e Admin', [
    paragraph(`Bonjour ${name},`),
    linkParagraph('Pour choisir un nouveau mot de passe, ouvre ce lien :', link),
    paragraph('Il sert une fois, pendant une heure : ne le transmets à personne.'),
    paragraph('Si tu n’as rien demandé, ignore cet e-mail : ton mot de passe reste le même.'),
    paragraph(SIGNATURE),
  ]);
