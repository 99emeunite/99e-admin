import { sectionJson } from './admin.js';
import { belgianTime, addDays, DAY_FROM } from './calendar.js';
import { accountToPay } from './compta.js';
import { epc, sepa } from './epc.js';
import { euros } from './letter.js';
import { someOf } from './notifications.js';

const REMIND_DAYS = 14;

// The entries not paid yet of the members with an account, as debtors or as creditors.
const OUTSTANDING = `
  SELECT e.section_id, e.kind, e.date, e.amount, e.description, e.created_at, a.name AS activity, s.name AS section, c.name, c.person_id, p.user_id
  FROM entries e JOIN counterparties c ON c.id = e.counterparty_id JOIN people p ON p.id = c.person_id
  JOIN activities a ON a.id = e.activity_id JOIN sections s ON s.id = e.section_id
  WHERE e.repaid_on IS NULL AND p.user_id IS NOT NULL`;

const sumOf = (entries) => entries.reduce((sum, e) => sum + e.amount, 0);
/** What someone owes a section, less what it owes them, over all the scout years. */
const balanceOf = (entries) => sumOf(entries.filter((e) => e.kind === 'income')) - sumOf(entries.filter((e) => e.kind === 'expense'));

/** Where the member stands with each section they owe or that owes them, those they owe first. */
export function addDebtRoutes(r, db) {
  const json = ({ date, amount, description, activity }) => ({ date, amount, description, activity });
  r.add('GET', '/api/me/debts', (ctx) => {
    const outstanding = db.prepare(`${OUTSTANDING} AND p.user_id = ? ORDER BY e.date, e.id`).all(ctx.user.id);
    return {
      sections: [...Map.groupBy(outstanding, (e) => e.section_id)]
        .map(([sectionId, entries]) => {
          const balance = balanceOf(entries);
          const account = balance > 0 ? accountToPay(db, sectionId) : undefined;
          const { name } = entries[0];
          return {
            section: sectionJson(db.prepare('SELECT * FROM sections WHERE id = ?').get(sectionId)),
            name,
            due: entries.filter((e) => e.kind === 'income').map(json),
            owed: entries.filter((e) => e.kind === 'expense').map(json),
            balance,
            account: account ?? null,
            // As its text: the application draws it.
            qr: account ? epc(account, balance, sepa(name)) : null,
          };
        })
        .sort((a, b) => b.balance - a.balance),
    };
  });
}

/** What the notifications of the debts ask for, for addNotificationRoutes. */
export const debtRequests = (db) => ({
  debt: (ids) => balanceOf(db.prepare(`${OUTSTANDING} AND p.id = ? AND e.section_id = ?`).all(...ids)) > 0,
});

/** Whether an expense told repaid still is, for addNotificationRoutes. */
export const debtNews = (db) => ({
  repaid: (ids, _subject, toldAt) =>
    !!db.prepare('SELECT 1 FROM entries WHERE id IN (SELECT value FROM json_each(?)) AND created_at <= ? AND repaid_on IS NOT NULL').get(JSON.stringify(ids), toldAt),
});

/** Tells a member, the day after it is entered then every two weeks until it is paid, that they owe a section. */
export function createDebtReminders(db, notifications) {
  const enteredOn = (e) => belgianTime(new Date(e.created_at)).slice(0, 10);
  return async function remind(now) {
    const today = now.slice(0, 10);
    if (now.slice(11) < DAY_FROM) return;
    for (const entries of Map.groupBy(db.prepare(OUTSTANDING).all(), (e) => `${e.person_id}:${e.section_id}`).values()) {
      const balance = balanceOf(entries);
      if (balance <= 0) continue;
      const [{ person_id: personId, section_id: sectionId, section, user_id: userId }] = entries;
      const key = `debt:${personId}:${sectionId}`;
      const last = notifications.lastTold(key);
      const fresh = entries.some((e) => e.kind === 'income' && enteredOn(e) < today && (last === null || enteredOn(e) >= last));
      if (!fresh && (last === null || today < addDays(last, REMIND_DAYS))) continue;
      notifications.toldOn(key, today);
      await notifications.tell('debt', [userId], {
        title: `Tu dois de l’argent à ${section}`,
        body: `Il te reste ${euros(balance)} à payer. Le détail et le QR code de paiement sont ici.`,
        // The amount stays in the app, off a locked screen.
        pushed: 'Le détail et le QR code de paiement sont dans 99e Admin.',
        url: '/account/debts',
        subject: key,
      });
    }
  };
}

/** Tells the members whose expenses, of [entryIds], a section has just repaid. */
export function tellRepaid(db, notifications, entryIds, by) {
  const repaid = db
    .prepare(
      `SELECT e.id, e.section_id, e.amount, e.description, e.due_on, s.name AS section, p.user_id
       FROM entries e JOIN counterparties c ON c.id = e.counterparty_id JOIN people p ON p.id = c.person_id JOIN sections s ON s.id = e.section_id
       WHERE e.id IN (SELECT value FROM json_each(?)) AND e.kind = 'expense' AND e.repaid_on IS NOT NULL AND p.user_id IS NOT NULL ORDER BY e.date, e.id`,
    )
    .all(JSON.stringify(entryIds));
  for (const entries of Map.groupBy(repaid, (e) => `${e.user_id}:${e.section_id}`).values()) {
    const [{ user_id: userId, section }] = entries;
    const done = entries.every((e) => e.due_on === null) ? 'remboursé' : 'payé';
    const what = someOf(entries.map((e) => `« ${e.description} »`), ', ');
    notifications.tell('repaid', [userId], {
      title: `${section} t’a ${done}`,
      body: `${euros(sumOf(entries))} pour ${what}.`,
      pushed: `Pour ${what}.`,
      url: '/account/debts',
      subject: `repaid:${entries.map((e) => e.id).join(':')}`,
      by,
    });
  }
}
