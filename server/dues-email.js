import { epc, sepa } from './epc.js';
import { escaped, euros, page, spaced } from './letter.js';
import { qrPng } from './qr.js';

const SIGNATURE = `Le staff d’unité de la 99ème

99ème Unité Mettewie Molenbeek
Rue du Bon Pasteur, 50 – 1080 Bruxelles
www.99eme.be – su@99eme.be`;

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

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si vous êtes dans ce cas, n’hésitez surtout pas à nous envoyer un mail à l’adresse su@99eme.be ou à nous en parler de vive voix en début ou en fin de réunion. Nous trouverons des solutions.

Au plaisir de passer cette année scoute avec vous.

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

En aucun cas, des difficultés financières ne doivent être un obstacle à la participation aux activités. Si vous êtes dans ce cas, n’hésitez surtout pas à nous envoyer un mail à l’adresse su@99eme.be ou à nous en parler de vive voix. Nous trouverons des solutions.

Merci d’avance,

${SIGNATURE}`,
};

/** The unit's e-mails for a member's dues by kind, the first one and its reminder, until its treasurer writes others. */
export const DEFAULT_TEMPLATES = { dues: DUES, dues_reminder: REMINDER };

const QR_DUES = 'QR cotisation';
const QR_SOLIDARITY = 'QR solidaire';
const FIELDS = [
  'salutation',
  'prénom',
  'nom',
  'section',
  'année',
  'montant',
  'communication',
  QR_DUES,
  'montant solidaire',
  'communication solidaire',
  QR_SOLIDARITY,
  'compte',
  'titulaire',
  'comptable',
];
const QR_FIELDS = [QR_DUES, QR_SOLIDARITY];
const BOLD = /\*\*(.+?)\*\*/g;
const FIELD = /\{([^{}\n]*)\}/g;
const fieldsOf = (text) => [...text.matchAll(FIELD)].map((m) => m[1]);

/** What [template] asks for that no e-mail can fill: a field unknown, or an image in its subject. */
export const unknownFields = ({ subject, body }) => [
  ...new Set([...fieldsOf(subject).filter((f) => !FIELDS.includes(f) || QR_FIELDS.includes(f)), ...fieldsOf(body).filter((f) => !FIELDS.includes(f))]),
];
export const showsDuesQr = ({ body }) => fieldsOf(body).includes(QR_DUES);

/**
 * The e-mail for the dues of [member] ({ firstName, lastName, sections, leader, route }) for [year]
 * (« 2026-2027 »): [amount] still to pay into [account] ({ holder, iban }), and beside it
 * [solidarity], what a family may add, each with a payment QR code of its own. In [template], what stands between « ** » is bold. [qrs] are the texts of
 * those the template shows.
 */
export function duesEmail(template, { member, year, amount, solidarity, account, treasurer }) {
  const name = `${member.lastName} ${member.firstName}`;
  const communication = sepa(`Cotisation ${year} - ${name}`);
  const solidarityCommunication = sepa(`Solidarite ${year} - ${name}`);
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
  };
  const codes = {
    [QR_DUES]: { cid: 'qr-cotisation@paiement', name: 'qr-cotisation.png', label: `QR code de paiement : ${euros(amount)}`, qr: epc(account, amount, communication) },
    [QR_SOLIDARITY]: {
      cid: 'qr-solidaire@paiement',
      name: 'qr-solidaire.png',
      label: `QR code du montant solidaire : ${euros(solidarity)}`,
      qr: epc(account, solidarity, solidarityCommunication),
    },
  };
  const text = (source) => source.replace(BOLD, '$1').replace(FIELD, (_, f) => (codes[f] ? `[${codes[f].label}]` : values[f]));
  const html = (source) =>
    escaped(source)
      .replace(BOLD, '<strong>$1</strong>')
      .replace(FIELD, (_, f) => (codes[f] ? `<img src="cid:${codes[f].cid}" width="240" height="240" alt="${escaped(codes[f].label)}">` : escaped(values[f])))
      .replaceAll('\n', '<br>');
  const shown = QR_FIELDS.filter((f) => fieldsOf(template.body).includes(f)).map((f) => codes[f]);
  return {
    subject: text(template.subject),
    text: `${text(template.body)}\n`,
    html: page(template.body.split(/\n{2,}/).map((p) => `<p>${html(p)}</p>`)),
    images: shown.map(({ cid, name, qr }) => ({ cid, name, png: qrPng(qr) })),
    qrs: shown.map(({ label, qr }) => ({ label, qr })),
  };
}
