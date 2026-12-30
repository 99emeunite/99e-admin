import { adminsOf } from './admin.js';
import { addDays, belgianTime, DAY_FROM, frDay } from './calendar.js';

// A failure a day long may be Google's own.
const FAILING_DAYS = 2;
const AGAIN_DAYS = 7;
// The page of the admin mode where each is linked again (app/lib/ui/router.dart).
const CONNECTIONS = '/admin/connections';

// Linked again, or backed up since, it is another failure.
const lostKey = (id, { linked_at }) => `lost:${id}:${linked_at}`;
const lastBackup = ({ backed_up_at, linked_at }) => belgianTime(new Date(backed_up_at ?? linked_at)).slice(0, 10);
const backupKey = (linked) => `backup:${lastBackup(linked)}`;

/** What the notifications of the administrators ask for, for addNotificationRoutes. */
export const upkeepRequests = (accounts) => ({
  upkeep: (_ids, subject) =>
    Object.entries(accounts).some(([id, of]) => {
      const linked = of.linked();
      return linked && (subject === lostKey(id, linked) || (id === 'drive' && subject === backupKey(linked)));
    }),
});

/**
 * Tells the administrators, then every week, of the database not copied to the Drive ([backsUp]:
 * whether this server does) and of a linked Google account that no longer gives access.
 */
export function createUpkeepReminders(db, notifications, { drive, calendar, meetings, backsUp }) {
  const accounts = [
    { id: 'drive', of: drive, name: 'Google Drive', lost: 'les tickets, les attestations, les images des articles et la sauvegarde n’y arrivent plus' },
    { id: 'calendar', of: calendar, name: 'L’agenda des locaux', lost: 'les réservations et les tâches n’y arrivent plus' },
    { id: 'meetings', of: meetings, name: 'L’agenda des réunions', lost: 'l’application ne lit plus les réunions, et le calendrier n’y arrive plus' },
  ];
  let checkedOn = null;

  return async function remind(now) {
    const today = now.slice(0, 10);
    if (now.slice(11) < DAY_FROM || checkedOn === today) return;
    checkedOn = today;
    const tell = async (key, message) => {
      const last = notifications.lastTold(key);
      if (last !== null && today < addDays(last, AGAIN_DAYS)) return;
      notifications.toldOn(key, today);
      await notifications.tell('upkeep', adminsOf(db), { ...message, subject: key });
    };

    for (const { id, of, name, lost } of accounts) {
      if (!(await of.accessLost())) continue;
      const key = lostKey(id, of.linked());
      const since = notifications.lastTold(`${key}:since`);
      if (since === null) notifications.toldOn(`${key}:since`, today);
      else if (today >= addDays(since, FAILING_DAYS)) await tell(key, { title: `${name} n’est plus accessible`, body: `Google refuse l’accès au compte lié : ${lost}. Lie-le à nouveau.`, url: CONNECTIONS });
    }

    const linked = drive.linked();
    if (!backsUp || !linked || (await drive.accessLost())) return;
    const last = lastBackup(linked);
    if (last > addDays(today, -FAILING_DAYS)) return;
    await tell(backupKey(linked), {
      title: 'La sauvegarde ne se fait plus',
      body: linked.backed_up_at === null ? `Google Drive est lié depuis le ${frDay(last)}, et n’a encore reçu aucune copie de la base de données.` : `La dernière copie de la base de données date du ${frDay(last)}.`,
      url: CONNECTIONS,
    });
  };
}
