// The header line of a Desk export (« Export des membres avec contacts », December 2026), in its order.
export const HEADER =
  "ID Membre,Membre : Nom,Prénom,Type de contact,Contact : Nom,Prénom,Téléphone 1,Téléphone 2,GSM,EMail,Type d'adresse,Rue," +
  "Numéro,Bte,Info cpl adresse,Code Postal,Localité,ISO Pays,Pays,Courrier fédération,Courrier d'unité,Membre : Nom,Prénom," +
  "Date de naissance,Genre,Totem,Quali,Handicap,Nom du groupe d'unités,Groupe,Unité,UNITE,SECTION,Fonction au sein de l'unité," +
  'FONCTION_ORDRE,FONCTION,FONCTION_VALUE,Organe,Fonction principale,Branche,Section,Sizaine/Patrouillle,Date début,Date fin,' +
  'fin de mandat,Niveau formation,COTISATION,Assurance complémentaire,statut';
// Desk heads three columns « Prénom »: here each is named after the « … : Nom » before it.
const COLUMNS = HEADER.split(',').map((c, i, all) => (c === 'Prénom' ? all[i - 1].replace('Nom', 'Prénom') : c));

const UNIT = 'BH099-SCOUTS DU METTEWIE - MOLENBEEK-SAINT-JEAN';
const SECTIONS = {
  meute: { Branche: 'Louveteaux', SECTION: 'MEUTE FLEUR ROUGE', Section: 'BH099L1' },
  troupe: { Branche: 'Eclaireurs', SECTION: 'LA TROUPE RANGERS', Section: 'BH099E1' },
  clan: { Branche: 'Route', SECTION: 'CLAN DES CIMES', Section: 'BH099R1' },
  iama: { Branche: 'Iama locaux', SECTION: 'BH099 Clan Iama', Section: 'BH099AL1' },
  unit: { Branche: '', SECTION: '', Section: '' },
};

/**
 * One line of the export: the person [p] in [section], with [fn], and one of their contacts. Unless
 * [extra] names another, it is their « Contact principal », which Desk gives their own name.
 */
export function line(p, section, fn = 'Scout', extra = {}) {
  const row = {
    'Type de contact': 'Contact principal',
    'Contact : Nom': p['Membre : Nom'],
    'Contact : Prénom': p['Membre : Prénom'],
    EMail: `${p['Membre : Prénom'].toLowerCase()}@example.be`,
    "Type d'adresse": 'Domicile',
    Rue: 'Rue des Loups',
    // Each at their own number of the street: members at one address are one family.
    Numéro: p['ID Membre'].slice(-1),
    'Code Postal': '1080',
    Localité: 'Molenbeek-Saint-Jean',
    'ISO Pays': 'BE',
    Pays: 'BELGIQUE',
    Genre: 'H',
    'Date de naissance': '2016-03-04',
    'Fonction au sein de l\'unité': UNIT,
    "Nom du groupe d'unités": 'Bruxelles-Zénith Ouest',
    'Date début': '2026-09-01',
    'Fonction principale': 'true',
    Handicap: 'false',
    statut: 'Membre',
    ...p,
    ...SECTIONS[section],
    FONCTION: fn,
    ...extra,
  };
  return COLUMNS.map((c) => row[c] ?? '').join(',');
}

/** The cells of a contact of a member other than themself, whom Desk mostly lists without an address. */
export const contact = (kind, lastName, firstName, cells = {}) => ({
  'Type de contact': kind,
  'Contact : Nom': lastName,
  'Contact : Prénom': firstName,
  EMail: '',
  "Type d'adresse": '',
  Rue: '',
  Numéro: '',
  'Code Postal': '',
  Localité: '',
  'ISO Pays': '',
  Pays: '',
  ...cells,
});

export const mowgli = { 'ID Membre': '1000001', 'Membre : Nom': 'Jungle', 'Membre : Prénom': 'Mowgli' };
export const baloo = { 'ID Membre': '1000002', 'Membre : Nom': 'Ours', 'Membre : Prénom': 'Baloo', 'Date de naissance': '1998-05-06', Totem: 'Ours brun' };
export const kaa = { 'ID Membre': '1000003', 'Membre : Nom': 'Python', 'Membre : Prénom': 'Kaa' };
export const raksha = { 'ID Membre': '1000004', 'Membre : Nom': 'Louve', 'Membre : Prénom': 'Raksha', Genre: 'F' };
export const hathi = { 'ID Membre': '1000005', 'Membre : Nom': 'Éléphant', 'Membre : Prénom': 'Hathi' };

export const csv = (...lines) => [HEADER, ...lines].join('\n') + '\n';
