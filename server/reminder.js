import { epc, sepa } from './epc.js';
import { escaped, euros, page, spaced } from './letter.js';
import { qrPng } from './qr.js';

const frDate = (iso) => iso.split('-').reverse().join('/');
const sumOf = (entries) => entries.reduce((sum, e) => sum + e.amount, 0);
const QR = { cid: 'qr@paiement', name: 'qr-paiement.png' };

/**
 * The e-mail that tells someone where they stand with a section for a scout year: each income of
 * [due] they still owe it, and each expense of [owed] they advanced and are still to be repaid, or
 * invoiced (its dueOn then not null) and are still to be paid
 * ({ date, amount, description, activity }, the oldest first), one at least of either. One makes up
 * for the other: only the balance is paid, or repaid. They pay it into [account] ({ holder, iban }),
 * undefined when the section has none a payer's bank would accept; with an account, its page shows
 * a payment QR code of the balance, whose text is [qr]. The section repays it into [iban], undefined
 * until the treasurer knows it. [treasurer] is the name of who sends it. It says « tu » to someone
 * [familiar]: an animateur, in the Route or of the unit staff.
 */
export function reminderEmail({ name, section, year, due, owed, account, iban, treasurer, familiar }) {
  const blocks = [];
  const say = (vous, tu) => (familiar ? tu : vous);
  const p = (text) => blocks.push({ text, html: `<p>${escaped(text)}</p>` });
  const listed = (entries) => {
    const lines = entries.map((e) => {
      const what = e.description.toLowerCase() === e.activity.toLowerCase() ? e.activity : `${e.activity} · ${e.description}`;
      return `${frDate(e.date)} · ${what} : ${euros(e.amount)}`;
    });
    blocks.push({ text: lines.map((l) => `- ${l}`).join('\n'), html: `<ul>${lines.map((l) => `<li>${escaped(l)}</li>`).join('')}</ul>` });
    if (entries.length > 1) {
      const total = `Total : ${euros(sumOf(entries))}`;
      blocks.push({ text: total, html: `<p><strong>${escaped(total)}</strong></p>` });
    }
  };
  const owes = due.length > 0;
  const isOwed = owed.length > 0;
  const balance = sumOf(due) - sumOf(owed);
  const qr = balance > 0 && account ? epc(account, balance, sepa(name)) : null;
  p('Bonjour,');
  if (owes) {
    p(`Sauf erreur de notre part, il reste à régler au nom de ${name} (${section}, année scoute ${year}) :`);
    listed(due);
  }
  const invoices = owed.filter((e) => e.dueOn !== null).length;
  if (isOwed) {
    const what =
      invoices === 0
        ? `rembourser ces dépenses, avancées par ${name}`
        : invoices === owed.length
          ? `payer ces factures de ${name}`
          : `régler ces dépenses, avancées ou facturées par ${name}`;
    p(
      owes
        ? `De son côté, ${section} doit encore ${what} :`
        : `Sauf erreur de notre part, ${section} doit encore ${what} (année scoute ${year}) :`,
    );
    listed(owed);
  }
  if (owes && isOwed) {
    const net = `${euros(Math.abs(balance))}`;
    p(
      balance > 0
        ? `L’un compensant l’autre, il reste à régler ${net} au nom de ${name}.`
        : balance < 0
          ? `L’un compensant l’autre, ${section} doit encore ${net} à ${name}.`
          : 'L’un compensant l’autre, plus rien n’est dû de part et d’autre.',
    );
  }
  if (qr) {
    p(`${say('Vous pouvez', 'Tu peux')} verser ce montant sur le compte ${spaced(account.iban)}, au nom de « ${account.holder} », avec « ${name} » en communication.`);
    blocks.push({ html: `<p>${escaped(`Ou ${say('scannez', 'scanne')} ce QR code avec l’application de ${say('votre', 'ta')} banque : le virement est prérempli.`)}</p>` });
    blocks.push({ html: `<p><img src="cid:${QR.cid}" width="240" height="240" alt="QR code de paiement"></p>` });
  }
  if (balance < 0) {
    p(
      iban
        ? `${invoices ? 'Le paiement' : 'Le remboursement'} sera versé sur le compte ${spaced(iban)}.`
        : `Pour recevoir ce ${invoices ? 'paiement' : 'remboursement'}, ${say('répondez', 'réponds')} à cet e-mail avec le numéro du compte où le verser.`,
    );
  }
  p(
    `${balance > 0 ? `${say('Si vous avez payé entre-temps, ne tenez', 'Si tu as payé entre-temps, ne tiens')} pas compte de ce message. ` : ''}Pour toute question, ${say('répondez', 'réponds')} à cet e-mail.`,
  );
  const yours = say('Bien à vous', 'Bien à toi');
  blocks.push({ text: `${yours},\n${treasurer}`, html: `<p>${yours},<br>${escaped(treasurer)}</p>` });
  return {
    subject: `${owes ? (isOwed ? 'Récapitulatif' : 'Rappel de paiement') : invoices ? 'Paiement' : 'Remboursement'} : ${name} (${section})`,
    text: `${blocks.flatMap((b) => b.text ?? []).join('\n\n')}\n`,
    html: page(blocks.map((b) => b.html)),
    images: qr ? [{ ...QR, png: qrPng(qr) }] : [],
    qr,
  };
}
