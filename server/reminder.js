import { epc, sepa } from './epc.js';
import { qrPng } from './qr.js';

const euros = (cents) => `${String(Math.floor(cents / 100)).replace(/\B(?=(\d{3})+$)/g, ' ')},${String(cents % 100).padStart(2, '0')} €`;
const frDate = (iso) => iso.split('-').reverse().join('/');
const escaped = (text) => text.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
const spaced = (iban) => iban.replace(/(.{4})(?=.)/g, '$1 ');
const sumOf = (entries) => entries.reduce((sum, e) => sum + e.amount, 0);
const QR = { cid: 'qr@paiement', name: 'qr-paiement.png' };

/**
 * The e-mail that tells someone where they stand with a section for a scout year: each income of
 * [due] they still owe it, and each expense of [owed] they advanced and are still to be repaid
 * ({ date, amount, description, activity }, the oldest first), one at least of either. One makes up
 * for the other: only the balance is paid, or repaid. They pay it into [account] ({ holder, iban }),
 * undefined when the section has none a payer's bank would accept; with an account, its page shows
 * a payment QR code of the balance, whose text is [qr]. The section repays it into [iban], undefined
 * until the treasurer knows it. Its answers go to [treasurer], the name of who sends it.
 */
export function reminderEmail({ name, section, year, due, owed, account, iban, treasurer }) {
  const blocks = [];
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
  if (isOwed) {
    p(
      owes
        ? `De son côté, ${section} doit encore rembourser ces dépenses, avancées par ${name} :`
        : `Sauf erreur de notre part, ${section} doit encore rembourser ces dépenses, avancées par ${name} (année scoute ${year}) :`,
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
    p(`Vous pouvez verser ce montant sur le compte ${spaced(account.iban)}, au nom de « ${account.holder} », avec « ${name} » en communication.`);
    blocks.push({ html: `<p>${escaped('Ou scannez ce QR code avec l’application de votre banque : le virement est prérempli.')}</p>` });
    blocks.push({ html: `<p><img src="cid:${QR.cid}" width="240" height="240" alt="QR code de paiement"></p>` });
  }
  if (balance < 0) {
    p(
      iban
        ? `Le remboursement sera versé sur le compte ${spaced(iban)}.`
        : 'Pour recevoir ce remboursement, répondez à cet e-mail avec le numéro du compte où le verser.',
    );
  }
  p(
    `${balance > 0 ? 'Si vous avez payé entre-temps, ne tenez pas compte de ce message. ' : ''}Pour toute question, répondez à cet e-mail : il arrive chez ${treasurer}, qui tient ces comptes.`,
  );
  blocks.push({ text: `Bien à vous,\n${treasurer}`, html: `<p>Bien à vous,<br>${escaped(treasurer)}</p>` });
  return {
    subject: `${owes ? (isOwed ? 'Récapitulatif' : 'Rappel de paiement') : 'Remboursement'} : ${name} (${section})`,
    text: `${blocks.flatMap((b) => b.text ?? []).join('\n\n')}\n`,
    html: [
      '<!DOCTYPE html>',
      '<html lang="fr">',
      '<body style="font-family: Arial, Helvetica, sans-serif; font-size: 15px; line-height: 1.5; color: #011831;">',
      ...blocks.map((b) => b.html),
      '</body>',
      '</html>',
      '',
    ].join('\n'),
    images: qr ? [{ ...QR, png: qrPng(qr) }] : [],
    qr,
  };
}
