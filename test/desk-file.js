// The header line of a Desk export (« Export des membres », December 2026), in its order.
export const HEADER =
  "Tiers,Nom,Prenom,Genre,Date de naissance,Tél,GSM,Email Tiers,Rue,No,Bte,cplt adr,Code Postal,Ville,Pays,Type d'adresse," +
  "Courrier fédération,Courrier d'unité,Tarif,Assurance complémentaire,Groupe unités,Fonction au sein de l'unité,FONCTION," +
  'Branche,SECTION,Section,Handicap,Date début,Date fin,fin de mandat,Fonction principale,Totem,Quali,Sizaine/Patrouillle,' +
  'Niveau formation,' + Array.from({ length: 20 }, (_, i) => (i === 14 ? 'Zone 15' : `Champ libre ${i + 1}`)).join(',');
const COLUMNS = HEADER.split(',');

const UNIT = 'BH099-SCOUTS DU METTEWIE - MOLENBEEK-SAINT-JEAN';
const SECTIONS = {
  meute: { Branche: 'Louveteaux', SECTION: 'MEUTE FLEUR ROUGE', Section: 'BH099L1' },
  troupe: { Branche: 'Eclaireurs', SECTION: 'LA TROUPE RANGERS', Section: 'BH099E1' },
  iama: { Branche: 'Iama locaux', SECTION: 'BH099 Clan Iama', Section: 'BH099AL1' },
  unit: { Branche: '', SECTION: '', Section: '' },
};

/** One line of the export: the person [p] in [section], with [fn]. */
export function line(p, section, fn = 'Scout', extra = {}) {
  const row = {
    Genre: 'H',
    'Date de naissance': '2016-03-04',
    'Email Tiers': `${p.Prenom.toLowerCase()}@example.be`,
    Rue: 'Rue des Loups',
    No: '7',
    'Code Postal': '1080',
    Ville: 'Molenbeek-Saint-Jean',
    Pays: 'BELGIQUE',
    "Type d'adresse": 'Domicile',
    'Fonction au sein de l\'unité': UNIT,
    'Groupe unités': 'Bruxelles-Zénith Ouest',
    'Date début': '2026-09-01',
    'Fonction principale': 'true',
    Handicap: 'false',
    ...p,
    ...SECTIONS[section],
    FONCTION: fn,
    ...extra,
  };
  return COLUMNS.map((c) => row[c] ?? '').join(',');
}

export const mowgli = { Tiers: '1000001', Nom: 'Jungle', Prenom: 'Mowgli' };
export const baloo = { Tiers: '1000002', Nom: 'Ours', Prenom: 'Baloo', 'Date de naissance': '1998-05-06', Totem: 'Ours brun' };
export const kaa = { Tiers: '1000003', Nom: 'Python', Prenom: 'Kaa' };
export const raksha = { Tiers: '1000004', Nom: 'Louve', Prenom: 'Raksha', Genre: 'F' };
export const hathi = { Tiers: '1000005', Nom: 'Éléphant', Prenom: 'Hathi' };

export const csv = (...lines) => [HEADER, ...lines].join('\n') + '\n';
