import { refuseImpersonated } from './auth.js';
import { HttpError, int } from './http.js';
import { sectionsLed } from './desk.js';
import { roomRights } from './rooms.js';

const DAYS_KEPT = 90;
const SHOWN = 200;

const leader = ({ led }) => led.length > 0;
const admin = ({ isAdmin }) => isAdmin;
const treasurer = ({ led }) => led.some((l) => l.treasurer);
const linked = ({ person }) => person;
const decider = ({ decides }) => decides;

/** Each kind of notification as Mon compte lists it, for those it is for. */
const TYPES = {
  turn_reminder: { group: 'Tâches', title: 'Tour à faire', detail: 'La veille à 18 h et le jour même à 8 h, tant que le tour n’est pas coché.', concerns: leader },
  turn_late: { group: 'Tâches', title: 'Tour en retard', detail: 'Le lendemain d’un tour qui n’est pas coché ; trois jours après, le staff d’unité le reçoit aussi.', concerns: leader },
  turns_changed: { group: 'Tâches', title: 'Changement dans les tours', detail: 'Quand ta section reçoit des tours, ou que l’un des siens est déplacé, confié à une autre ou supprimé : une demi-heure après la dernière correction du staff d’unité.', concerns: leader },
  turn_offered: { group: 'Tâches', title: 'Tour proposé en échange', detail: 'Quand une autre section propose un de ses tours à la tienne.', concerns: leader },
  offer_taken: { group: 'Tâches', title: 'Échange accepté', detail: 'Quand une section reprend un tour que la tienne propose, et qui l’a accepté.', concerns: leader },
  booking_request: { group: 'Locaux', title: 'Réservation à approuver', detail: 'Quand une section demande un local qui attend ton accord.', concerns: decider },
  booking_answer: { group: 'Locaux', title: 'Réponse à une réservation', detail: 'Quand une réservation de ta section est acceptée, refusée ou annulée.', concerns: leader },
  room_booked: { group: 'Locaux', title: 'Local réservé par une autre section', detail: 'Quand la réservation d’une autre section est confirmée, d’office ou une fois approuvée.', concerns: leader },
  booking_reminder: { group: 'Locaux', title: 'Réservation du lendemain', detail: 'La veille à 18 h, pour les locaux que ta section a réservés.', concerns: leader },
  cu_agenda: { group: 'CU', title: 'Ordre du jour du CU', detail: 'Quand le staff d’unité publie l’ordre du jour d’un CU à venir.', concerns: leader },
  cu_report: { group: 'CU', title: 'Nouveau rapport de CU', detail: 'Quand le rapport d’un CU de l’année est importé : une demi-heure après le dernier import.', concerns: leader },
  explo_planned: { group: 'Explos π', title: 'Pionnier en explo dans ta section', detail: 'Quand un pionnier est attendu en explo dans ta section, que ses dates changent ou que l’explo est annulée.', concerns: leader },
  explo_feedback: { group: 'Explos π', title: 'Retour sur une explo', detail: 'Quand la section qui l’a accueilli écrit son retour sur l’explo d’un de tes pionniers.', concerns: leader },
  debt: { group: 'Argent', title: 'Argent à payer', detail: 'Quand tu dois de l’argent à une section : le lendemain, puis toutes les deux semaines jusqu’au paiement. Le montant ne s’affiche que dans l’application.', concerns: linked },
  repaid: { group: 'Argent', title: 'Dépense remboursée', detail: 'Quand une section te rembourse une dépense que tu as avancée.', concerns: linked },
  invoice: { group: 'Argent', title: 'Facture à payer', detail: 'Trois jours avant l’échéance d’une facture de ta section, puis si elle est dépassée.', concerns: treasurer },
  sales_to_validate: { group: 'Argent', title: 'Ventes à valider', detail: 'Le lundi, s’il reste des ventes payées ou à crédit à mettre dans la Compta de ta section.', concerns: treasurer },
  upkeep: { group: 'Administration', title: 'Sauvegarde ou compte Google en panne', detail: 'Après deux jours sans sauvegarde, ou si Google refuse l’accès à un compte lié ; puis chaque semaine.', concerns: admin },
  account_created: { group: 'Administration', title: 'Nouveau compte', detail: 'Quand une personne invitée a créé son compte.', concerns: admin },
};

/** « debt:12:3 » names 12 and 3. */
const idsIn = (subject) => subject.split(':').slice(1).map(Number);

const LISTED = 3;
/** The first of [items], and how many more: a push service refuses a message over 4 kB. */
export const someOf = (items, separator) => {
  const more = items.length - LISTED;
  return `${items.slice(0, LISTED).join(separator)}${more > 0 ? ` et ${more} ${more === 1 ? 'autre' : 'autres'}` : ''}`;
};

/**
 * What the app tells its members. Each notification is kept for the app's own list, which no
 * setting turns off and where one that asks for something stays only until it is done; [push]
 * (push.js) shows it on the devices too, unless the member turned its type off in Mon compte.
 */
export function createNotifications(db, push) {
  const keep = db.prepare('INSERT INTO notifications (user_id, type, title, body, url, subject, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const muted = db.prepare('SELECT user_id FROM notification_mutes WHERE type = ?');

  /**
   * Tells the accounts [userIds], but the one [by] whom it comes. [url] is the page it opens,
   * [subject] what it asks for, if anything ([requests], below), and [pushed] what a locked screen
   * may show in place of [body]. Resolves once the devices were told, for whoever waits for them.
   */
  function tell(type, userIds, { title, body, url, subject = null, pushed = body, by = null }) {
    const told = [...new Set(userIds)].filter((id) => id !== by);
    for (const id of told) keep.run(id, type, title, body, url, subject, Date.now());
    const off = new Set(muted.all(type).map((m) => m.user_id));
    return push.notify(told.filter((id) => !off.has(id)), { title, body: pushed, url });
  }

  /** What [subject] asked for is done: no one has it to read any more. Undone, it is to do again. */
  const markRead = (subject) => db.prepare('UPDATE notifications SET read_at = ? WHERE subject = ? AND read_at IS NULL').run(Date.now(), subject);

  /** [subject] is asked of no one it was told to any more, even if it is still to do. */
  const settle = (subject) => {
    markRead(subject);
    db.prepare('UPDATE notifications SET subject = NULL WHERE subject = ?').run(subject);
  };

  /** Whether [key] is still to be told, on [day]; it then counts as told. */
  const due = (key, day) => db.prepare('INSERT INTO notices (key, day) VALUES (?, ?) ON CONFLICT DO NOTHING').run(key, day).changes > 0;

  /** The last day [key], to be told again some days later, was; null before the first. */
  const lastTold = (key) => db.prepare('SELECT day FROM notices WHERE key = ?').get(key)?.day ?? null;
  const toldOn = (key, day) => db.prepare('INSERT INTO notices (key, day) VALUES (?, ?) ON CONFLICT (key) DO UPDATE SET day = excluded.day').run(key, day);

  const forget = () => db.prepare('DELETE FROM notifications WHERE created_at < ?').run(Date.now() - DAYS_KEPT * 86_400_000);

  /** Those of [type] leave the list of everyone once [over] says so of what their subject names, by the ids in it. */
  const forgetOver = (type, over) => {
    const told = db.prepare('SELECT DISTINCT subject FROM notifications WHERE type = ? AND subject IS NOT NULL').all(type);
    const gone = db.prepare('DELETE FROM notifications WHERE type = ? AND subject = ?');
    for (const { subject } of told) if (over(idsIn(subject))) gone.run(type, subject);
  };

  return { tell, markRead, settle, due, lastTold, toldOn, forget, forgetOver };
}

/**
 * [requests]: for each type that asks for something, whether what a subject names is still to do,
 * by the ids in it (« debt:12:3 ») and the subject itself.
 */
export function addNotificationRoutes(r, db, requests) {
  const typesOf = (user) => {
    const who = { isAdmin: !!user.is_admin, led: sectionsLed(db, user.id), decides: roomRights(db, user).decides, person: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(user.id) };
    return Object.entries(TYPES).filter(([, type]) => type.concerns(who));
  };
  /** The ids of those whose request is still to do, only the last of those told of the same one. */
  const toDoOf = (user) => {
    const asking = typesOf(user).map(([id]) => id).filter((id) => Object.hasOwn(requests, id));
    return db
      .prepare(
        // SQLite takes the type from the row of the MAX.
        `SELECT MAX(id) AS id, type, subject FROM notifications
         WHERE user_id = ? AND subject IS NOT NULL AND type IN (SELECT value FROM json_each(?)) GROUP BY subject`,
      )
      .all(user.id, JSON.stringify(asking))
      .filter((n) => requests[n.type](idsIn(n.subject), n.subject))
      .map((n) => n.id);
  };
  // Once done, « 7 ventes à valider » would still read as if they were to validate.
  const IN_LIST = `FROM notifications WHERE user_id = :userId AND (type NOT IN (SELECT value FROM json_each(:asking)) OR id IN (SELECT value FROM json_each(:toDo)))`;
  const inList = (user, toDo) => ({ userId: user.id, asking: JSON.stringify(Object.keys(requests)), toDo: JSON.stringify(toDo) });
  const countsOf = (user) => {
    const toDo = toDoOf(user);
    return { unread: db.prepare(`SELECT COUNT(*) AS n ${IN_LIST} AND read_at IS NULL`).get(inList(user, toDo)).n, toDo: toDo.length };
  };

  r.add('GET', '/api/notifications', (ctx) => {
    const toDo = toDoOf(ctx.user);
    return {
      notifications: db
        .prepare(
          `SELECT id, title, body, url, created_at, read_at FROM notifications
           WHERE id IN (SELECT id ${IN_LIST} ORDER BY id DESC LIMIT :shown) OR id IN (SELECT value FROM json_each(:toDo)) ORDER BY id DESC`,
        )
        .all({ ...inList(ctx.user, toDo), shown: SHOWN })
        .map((n) => ({ id: n.id, title: n.title, body: n.body, url: n.url, at: n.created_at, read: n.read_at !== null, toDo: toDo.includes(n.id) })),
    };
  });
  r.add('GET', '/api/notifications/unread', (ctx) => countsOf(ctx.user));
  // Up to the last one the member was shown: another may have come since.
  r.add('POST', '/api/notifications/read', (ctx) => {
    refuseImpersonated(ctx.user);
    db.prepare('UPDATE notifications SET read_at = ? WHERE user_id = ? AND id <= ? AND read_at IS NULL').run(
      Date.now(),
      ctx.user.id,
      int(ctx.body.upTo, 1, Number.MAX_SAFE_INTEGER, 'upTo'),
    );
    return countsOf(ctx.user);
  });

  r.add('GET', '/api/notifications/types', (ctx) => {
    const off = new Set(db.prepare('SELECT type FROM notification_mutes WHERE user_id = ?').all(ctx.user.id).map((m) => m.type));
    return { types: typesOf(ctx.user).map(([id, { group, title, detail }]) => ({ id, group, title, detail, on: !off.has(id) })) };
  });
  r.add('PATCH', '/api/notifications/types/:type', (ctx) => {
    refuseImpersonated(ctx.user);
    const { type } = ctx.params;
    const { on } = ctx.body;
    if (!Object.hasOwn(TYPES, type)) throw new HttpError(404, 'not_found');
    if (typeof on !== 'boolean') throw new HttpError(400, 'invalid', { field: 'on' });
    if (on) db.prepare('DELETE FROM notification_mutes WHERE user_id = ? AND type = ?').run(ctx.user.id, type);
    else db.prepare('INSERT OR IGNORE INTO notification_mutes (user_id, type) VALUES (?, ?)').run(ctx.user.id, type);
    return { ok: true };
  });
}
