const euros = (cents) => `${String(Math.floor(cents / 100)).replace(/\B(?=(\d{3})+$)/g, ' ')},${String(cents % 100).padStart(2, '0')} €`;
const frDate = (iso) => iso.split('-').reverse().join('/');

/**
 * The e-mail that tells a debtor what they still owe a section for a scout year: each income of
 * [due] ({ date, amount, description, activity }, the oldest first), and the [account] to pay it
 * into ({ holder, iban }), null when the section has none a payer's bank would accept. Its
 * answers go to [treasurer], the name of who sends it.
 */
export function reminderEmail({ debtor, section, year, due, account, treasurer }) {
  const lines = due.map((e) => {
    const what = e.description.toLowerCase() === e.activity.toLowerCase() ? e.activity : `${e.activity} · ${e.description}`;
    return `- ${frDate(e.date)} · ${what} : ${euros(e.amount)}`;
  });
  const total = due.reduce((sum, e) => sum + e.amount, 0);
  const paragraphs = [
    'Bonjour,',
    `Sauf erreur de notre part, il reste à régler au nom de ${debtor} (${section}, année scoute ${year}) :`,
    lines.join('\n'),
    ...(due.length > 1 ? [`Total : ${euros(total)}`] : []),
    ...(account
      ? [`Vous pouvez verser ce montant sur le compte ${account.iban.replace(/(.{4})(?=.)/g, '$1 ')}, au nom de « ${account.holder} », avec « ${debtor} » en communication.`]
      : []),
    `Si vous avez payé entre-temps, ne tenez pas compte de ce message. Pour toute question, répondez à cet e-mail : il arrive chez ${treasurer}, qui tient ces comptes.`,
    `Bien à vous,\n${treasurer}`,
  ];
  return { subject: `Rappel de paiement : ${debtor} (${section})`, text: `${paragraphs.join('\n\n')}\n` };
}
