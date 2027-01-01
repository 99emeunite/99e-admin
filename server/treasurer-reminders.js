import { addDays, DAY_FROM, frDay, weekdayOf } from './calendar.js';
import { treasurersOf } from './desk.js';
import { someOf } from './notifications.js';
import { salesCount } from './sales.js';

const SOON_DAYS = 3;
const MONDAY = 1;

/** What the notifications of the treasurers ask for, for addNotificationRoutes. */
export const treasurerRequests = (db) => ({
  invoice: (ids, _subject, toldAt) =>
    !!db.prepare('SELECT 1 FROM entries WHERE id IN (SELECT value FROM json_each(?)) AND created_at <= ? AND repaid_on IS NULL').get(JSON.stringify(ids), toldAt),
  sales_to_validate: ([sectionId]) => salesCount(db, sectionId).toValidate > 0,
});

/** Tells a section's treasurers of its invoices to pay, three days before their due date and once it is over. */
export function createInvoiceReminders(db, notifications) {
  const unpaid = db.prepare(
    `SELECT e.id, e.section_id, e.due_on, e.due_on < :today AS late, a.scout_year_id, s.name AS section, c.name AS supplier
     FROM entries e JOIN activities a ON a.id = e.activity_id JOIN sections s ON s.id = e.section_id JOIN counterparties c ON c.id = e.counterparty_id
     WHERE e.repaid_on IS NULL AND e.due_on <= :soon ORDER BY e.due_on, e.id`,
  );
  return async function remind(now) {
    const today = now.slice(0, 10);
    if (now.slice(11) < DAY_FROM) return;
    const due = unpaid.all({ today, soon: addDays(today, SOON_DAYS) }).filter((e) => notifications.due(`invoice:${e.id}:${e.due_on}:${e.late ? 'late' : 'soon'}`, today));
    for (const group of Map.groupBy(due, (e) => `${e.section_id}:${e.scout_year_id}:${e.late}`).values()) {
      const [{ section_id: sectionId, scout_year_id: yearId, section, late }] = group;
      const listed = someOf(group.map((e) => `${e.supplier}, pour le ${frDay(e.due_on)}`), ' ; ');
      await notifications.tell('invoice', treasurersOf(db, sectionId), {
        title: late ? (group.length === 1 ? 'Facture en retard' : `${group.length} factures en retard`) : group.length === 1 ? 'Facture à payer' : `${group.length} factures à payer`,
        body: `${section} : ${listed}.`,
        url: `/compta/sections/${sectionId}/years/${yearId}`,
        subject: `invoice:${group.map((e) => e.id).join(':')}`,
      });
    }
  };
}

/** Tells a section's treasurers, on Mondays, of its sales, paid or on credit, not in its books yet. */
export function createSalesReminders(db, notifications) {
  return async function remind(now) {
    const today = now.slice(0, 10);
    if (now.slice(11) < DAY_FROM || weekdayOf(today) !== MONDAY) return;
    for (const { id, name } of db.prepare('SELECT id, name FROM sections').all()) {
      const { toValidate } = salesCount(db, id);
      if (toValidate === 0 || !notifications.due(`sales:${id}:${today}`, today)) continue;
      await notifications.tell('sales_to_validate', treasurersOf(db, id), {
        title: toValidate === 1 ? 'Une vente à valider' : `${toValidate} ventes à valider`,
        body: `${name} : ${toValidate === 1 ? 'elle n’est pas encore' : 'elles ne sont pas encore'} dans la Compta.`,
        url: `/sales/sections/${id}`,
        subject: `sales:${id}`,
      });
    }
  };
}
