import { adminsOf } from './admin.js';
import { addDays, belgianTime, DAY_FROM, frDay } from './calendar.js';

// A failure a day long may be Google's own.
const FAILING_DAYS = 2;
const AGAIN_DAYS = 7;
// The page of the admin mode where each is linked again (app/lib/ui/router.dart).
const CONNECTIONS = '/admin/connections';

/**
 * Tells the administrators, then every week, of the database not copied to the Drive ([backsUp]:
 * whether this server does) and of a linked Google account that no longer gives access.
 */
export function createUpkeepReminders(db, notifications, { drive, calendar, meetings, backsUp }) {
  const accounts = [
    { id: 'drive', of: drive, name: 'Google Drive', lost: 'les tickets, les attestations et la sauvegarde n’y arrivent plus' },
    { id: 'calendar', of: calendar, name: 'L’agenda des locaux', lost: 'les réservations et les tâches n’y arrivent plus' },
    { id: 'meetings', of: meetings, name: 'L’agenda des réunions', lost: 'l’application ne lit plus les réunions' },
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
      await notifications.tell('upkeep', adminsOf(db), message);
    };

    for (const { id, of, name, lost } of accounts) {
      if (!(await of.accessLost())) continue;
      // Linked again, it is another failure.
      const key = `lost:${id}:${of.linked().linked_at}`;
      const since = notifications.lastTold(`${key}:since`);
      if (since === null) notifications.toldOn(`${key}:since`, today);
      else if (today >= addDays(since, FAILING_DAYS)) await tell(key, { title: `${name} n’est plus accessible`, body: `Google refuse l’accès au compte lié : ${lost}. Lie-le à nouveau.`, url: CONNECTIONS });
    }

    const linked = drive.linked();
    if (!backsUp || !linked || (await drive.accessLost())) return;
    const last = belgianTime(new Date(linked.backed_up_at ?? linked.linked_at)).slice(0, 10);
    if (last > addDays(today, -FAILING_DAYS)) return;
    await tell(`backup:${last}`, {
      title: 'La sauvegarde ne se fait plus',
      body: linked.backed_up_at === null ? `Google Drive est lié depuis le ${frDay(last)}, et n’a encore reçu aucune copie de la base de données.` : `La dernière copie de la base de données date du ${frDay(last)}.`,
      url: CONNECTIONS,
    });
  };
}
