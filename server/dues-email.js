import { epc, sepa } from './epc.js';
import { fieldsOf, filled } from './email-template.js';
import { escaped, euros, SIGNATURE, spaced, UNIT_STAFF } from './letter.js';
import { qrPng } from './qr.js';

const DUES = {
  subject: 'Cotisation {année} : {prénom} {nom}',
  body: `{salutation},

La nouvelle année scoute commence et nous avons hâte de la vivre ensemble. Comme chaque année, une **cotisation** est demandée pour couvrir l’assurance fédérale, les frais du bâtiment, la logistique et la formation des animateurs.

Il est important de rappeler que, fidèles à l’esprit scout, tant les animateurs que les membres du staff d’unité sont **bénévoles**.

**Cotisation {année} de {prénom} {nom} ({section}) : {montant}**

Nous vous demandons de bien vouloir régler ce montant dès que possible sur le compte de l’unité :

**{compte}**, au nom de « {titulaire} »
**Communication** : « {communication} »

Ou scannez ce QR code avec l’application de votre banque, le virement est prérempli :

{QR cotisation}

**Fonds de solidarité**

Envie de participer au **fonds de solidarité** pour les membres en difficulté ? Vous pouvez verser un montant supplémentaire de **{montant solidaire}** en plus de votre propre cotisation, avec la communication « {communication solidaire} » ou ce second QR code. Votre geste solidaire est grandement apprécié et renforcera l’entraide au sein de notre unité.

{QR solidaire}

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si vous êtes dans ce cas, n’hésitez surtout pas à nous envoyer un mail à l’adresse ${UNIT_STAFF.address} ou à nous en parler de vive voix en début ou en fin de réunion. Nous trouverons des solutions.

Au plaisir de passer cette année scoute avec vous.

${SIGNATURE}`,
};

const DUES_THEMSELF = {
  subject: 'Cotisation {année} : {prénom} {nom}',
  body: `{salutation},

La nouvelle année scoute commence et nous avons hâte de la vivre ensemble. Comme chaque année, une **cotisation** est demandée pour couvrir l’assurance fédérale, les frais du bâtiment, la logistique et la formation des animateurs.

Il est important de rappeler que, fidèles à l’esprit scout, tant les animateurs que les membres du staff d’unité sont **bénévoles**.

**Ta cotisation {année} ({section}) : {montant}**

Nous te demandons de bien vouloir régler ce montant dès que possible sur le compte de l’unité :

**{compte}**, au nom de « {titulaire} »
**Communication** : « {communication} »

Ou scanne ce QR code avec l’application de ta banque, le virement est prérempli :

{QR cotisation}

**Fonds de solidarité**

Envie de participer au **fonds de solidarité** pour les membres en difficulté ? Tu peux verser un montant supplémentaire de **{montant solidaire}** en plus de ta propre cotisation, avec la communication « {communication solidaire} » ou ce second QR code. Ton geste solidaire est grandement apprécié et renforcera l’entraide au sein de notre unité.

{QR solidaire}

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si tu es dans ce cas, n’hésite surtout pas à nous envoyer un mail à l’adresse ${UNIT_STAFF.address} ou à nous en parler de vive voix en début ou en fin de réunion. Nous trouverons des solutions.

Au plaisir de passer cette année scoute avec toi.

${SIGNATURE}`,
};

const REMINDER = {
  subject: 'Rappel : cotisation {année} de {prénom} {nom}',
  body: `{salutation},

Sauf erreur de notre part, nous n’avons pas encore reçu la cotisation {année} de {prénom} {nom} ({section}). Si vous avez payé entre-temps, ne tenez pas compte de ce message.

**Il reste à régler : {montant}**

**{compte}**, au nom de « {titulaire} »
**Communication** : « {communication} »

Ou scannez ce QR code avec l’application de votre banque, le virement est prérempli :

{QR cotisation}

Si vous souhaitez aussi soutenir le **fonds de solidarité** pour les membres en difficulté, vous pouvez verser un montant supplémentaire de **{montant solidaire}** avec ce second QR code :

{QR solidaire}

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si vous êtes dans ce cas, n’hésitez surtout pas à nous envoyer un mail à l’adresse ${UNIT_STAFF.address} ou à nous en parler de vive voix. Nous trouverons des solutions.

Merci d’avance,

${SIGNATURE}`,
};

const REMINDER_THEMSELF = {
  subject: 'Rappel : cotisation {année} de {prénom} {nom}',
  body: `{salutation},

Sauf erreur de notre part, nous n’avons pas encore reçu ta cotisation {année} ({section}). Si tu as payé entre-temps, ne tiens pas compte de ce message.

**Il te reste à régler : {montant}**

**{compte}**, au nom de « {titulaire} »
**Communication** : « {communication} »

Ou scanne ce QR code avec l’application de ta banque, le virement est prérempli :

{QR cotisation}

Si tu souhaites aussi soutenir le **fonds de solidarité** pour les membres en difficulté, tu peux verser un montant supplémentaire de **{montant solidaire}** avec ce second QR code :

{QR solidaire}

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si tu es dans ce cas, n’hésite surtout pas à nous envoyer un mail à l’adresse ${UNIT_STAFF.address} ou à nous en parler de vive voix. Nous trouverons des solutions.

Merci d’avance,

${SIGNATURE}`,
};

const QR_DUES = 'QR cotisation';
const QR_SOLIDARITY = 'QR solidaire';
const QR_FIELDS = [QR_DUES, QR_SOLIDARITY];
const RULES = {
  fields: ['salutation', 'prénom', 'nom', 'section', 'année', 'montant', 'communication', 'montant solidaire', 'communication solidaire', 'compte', 'titulaire', 'comptable'],
  bodyFields: QR_FIELDS,
  required: QR_DUES,
  errors: { fields: 'dues_template_fields', required: 'dues_template_qr' },
};

/** The unit's e-mails for a member's dues: the first one and its reminder. */
export const DUES_EMAILS = ['dues', 'dues_reminder'];

/**
 * Their texts (email-template.js), each in two: to an animé's parents, and to the animateurs, the
 * Route and the unit staff themselves.
 */
export const DUES_TEMPLATES = {
  dues: { ...DUES, ...RULES },
  dues_themself: { ...DUES_THEMSELF, ...RULES },
  dues_reminder: { ...REMINDER, ...RULES },
  dues_reminder_themself: { ...REMINDER_THEMSELF, ...RULES },
};

export const duesTemplate = (kind, { leader, route }) => (leader || route ? `${kind}_themself` : kind);

/**
 * The e-mail for the dues of [member] ({ firstName, lastName, sections, leader, route }) for [year]
 * (« 2026-2027 »): [amount] still to pay into [account] ({ holder, iban }), and beside it
 * [solidarity], what a family may add, each with a payment QR code of its own. [qrs] are the
 * texts of those [template] shows.
 */
export function duesEmail(template, { member, year, amount, solidarity, account, treasurer }) {
  const name = `${member.lastName} ${member.firstName}`;
  const communication = sepa(`Cotisation ${year} - ${name}`);
  const solidarityCommunication = sepa(`Solidarite ${year} - ${name}`);
  const codes = {
    [QR_DUES]: { cid: 'qr-cotisation@paiement', name: 'qr-cotisation.png', label: `QR code de paiement : ${euros(amount)}`, qr: epc(account, amount, communication) },
    [QR_SOLIDARITY]: {
      cid: 'qr-solidaire@paiement',
      name: 'qr-solidaire.png',
      label: `QR code du montant solidaire : ${euros(solidarity)}`,
      qr: epc(account, solidarity, solidarityCommunication),
    },
  };
  const image = ({ cid, label }) => ({
    text: `[${label}]`,
    html: `<img src="cid:${cid}" width="240" height="240" alt="${escaped(label)}">`,
  });
  const values = {
    salutation: member.leader || member.route ? `Bonjour ${member.firstName}` : 'Chers parents',
    prénom: member.firstName,
    nom: member.lastName,
    section: member.sections.join(', '),
    année: year,
    montant: euros(amount),
    communication,
    'montant solidaire': euros(solidarity),
    'communication solidaire': solidarityCommunication,
    compte: spaced(account.iban),
    titulaire: account.holder,
    comptable: treasurer,
    [QR_DUES]: image(codes[QR_DUES]),
    [QR_SOLIDARITY]: image(codes[QR_SOLIDARITY]),
  };
  const shown = QR_FIELDS.filter((f) => fieldsOf(template.body).includes(f)).map((f) => codes[f]);
  return {
    ...filled(template, values),
    images: shown.map(({ cid, name, qr }) => ({ cid, name, png: qrPng(qr) })),
    qrs: shown.map(({ label, qr }) => ({ label, qr })),
  };
}
