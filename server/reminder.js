import { epc, sepa } from './epc.js';
import { qrPng } from './qr.js';

const euros = (cents) => `${String(Math.floor(cents / 100)).replace(/\B(?=(\d{3})+$)/g, ' ')},${String(cents % 100).padStart(2, '0')} €`;
const frDate = (iso) => iso.split('-').reverse().join('/');
const escaped = (text) => text.replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
const QR = { cid: 'qr@paiement', name: 'qr-paiement.png' };

/**
 * The e-mail that tells a debtor what they still owe a section for a scout year: each income of
 * [due] ({ date, amount, description, activity }, the oldest first), and the [account] to pay it
 * into ({ holder, iban }), undefined when the section has none a payer's bank would accept. With
 * an account, its page shows a payment QR code of the whole amount, whose text is [qr]. Its
 * answers go to [treasurer], the name of who sends it.
 */
export function reminderEmail({ debtor, section, year, due, account, treasurer }) {
  const lines = due.map((e) => {
    const what = e.description.toLowerCase() === e.activity.toLowerCase() ? e.activity : `${e.activity} · ${e.description}`;
    return `${frDate(e.date)} · ${what} : ${euros(e.amount)}`;
  });
  const amount = due.reduce((sum, e) => sum + e.amount, 0);
  const intro = `Sauf erreur de notre part, il reste à régler au nom de ${debtor} (${section}, année scoute ${year}) :`;
  const total = due.length > 1 ? `Total : ${euros(amount)}` : null;
  const transfer = account
    ? `Vous pouvez verser ce montant sur le compte ${account.iban.replace(/(.{4})(?=.)/g, '$1 ')}, au nom de « ${account.holder} », avec « ${debtor} » en communication.`
    : null;
  const outro = `Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail : il arrive chez ${treasurer}, qui tient ces comptes.`;
  const qr = account ? epc(account, amount, sepa(debtor)) : null;
  const p = (text) => `<p>${escaped(text)}</p>`;
  return {
    subject: `Rappel de paiement : ${debtor} (${section})`,
    text: `${['Bonjour,', intro, lines.map((l) => `- ${l}`).join('\n'), total, transfer, outro, `Bien à vous,\n${treasurer}`].filter(Boolean).join('\n\n')}\n`,
    html: [
      '<!DOCTYPE html>',
      '<html lang="fr">',
      '<body style="font-family: Arial, Helvetica, sans-serif; font-size: 15px; line-height: 1.5; color: #011831;">',
      p('Bonjour,'),
      p(intro),
      `<ul>${lines.map((l) => `<li>${escaped(l)}</li>`).join('')}</ul>`,
      ...(total ? [`<p><strong>${escaped(total)}</strong></p>`] : []),
      ...(transfer
        ? [
            p(transfer),
            p('Ou scannez ce QR code avec l’application de votre banque : le virement est prérempli.'),
            `<p><img src="cid:${QR.cid}" width="240" height="240" alt="QR code de paiement"></p>`,
          ]
        : []),
      p(outro),
      `<p>Bien à vous,<br>${escaped(treasurer)}</p>`,
      '</body>',
      '</html>',
      '',
    ].join('\n'),
    images: qr ? [{ ...QR, png: qrPng(qr) }] : [],
    qr,
  };
}
