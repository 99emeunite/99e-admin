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

/** Each kind of notification as Mon compte lists it, for those it is for. [until]: what one that asks for something stays in the list for, as the list says it. */
const TYPES = {
  turn_reminder: { group: 'Tâches', title: 'Tour à faire', detail: 'La veille à 18 h et le jour même à 8 h, tant que le tour n’est pas coché.', concerns: leader, until: 'Jusqu’à ce que le tour soit coché' },
  turn_late: { group: 'Tâches', title: 'Tour en retard', detail: 'Le lendemain d’un tour qui n’est pas coché ; trois jours après, le staff d’unité le reçoit aussi.', concerns: leader, until: 'Jusqu’à ce que le tour soit coché' },
  turns_changed: { group: 'Tâches', title: 'Changement dans les tours', detail: 'Quand ta section reçoit des tours, ou que l’un des siens est déplacé, confié à une autre ou supprimé : une demi-heure après la dernière correction du staff d’unité.', concerns: leader },
  turn_offered: { group: 'Tâches', title: 'Tour proposé en échange', detail: 'Quand une autre section propose un de ses tours à la tienne.', concerns: leader, until: 'Jusqu’à ce qu’une section le reprenne' },
  offer_taken: { group: 'Tâches', title: 'Échange accepté', detail: 'Quand une section reprend un tour que la tienne propose, et qui l’a accepté.', concerns: leader },
  booking_request: { group: 'Locaux', title: 'Réservation à approuver', detail: 'Quand une section demande un local qui attend ton accord.', concerns: decider, until: 'Jusqu’à ce que quelqu’un réponde' },
  booking_answer: { group: 'Locaux', title: 'Réponse à une réservation', detail: 'Quand une réservation de ta section est acceptée, refusée ou annulée.', concerns: leader },
  room_booked: { group: 'Locaux', title: 'Local réservé par une autre section', detail: 'Quand la réservation d’une autre section est confirmée, d’office ou une fois approuvée.', concerns: leader },
  booking_reminder: { group: 'Locaux', title: 'Réservation du lendemain', detail: 'La veille à 18 h, pour les locaux que ta section a réservés.', concerns: leader },
  cu_agenda: { group: 'CU', title: 'Ordre du jour du CU', detail: 'Quand le staff d’unité publie l’ordre du jour d’un CU à venir.', concerns: leader },
  cu_report: { group: 'CU', title: 'Nouveau rapport de CU', detail: 'Quand le rapport d’un CU de l’année est importé : une demi-heure après le dernier import.', concerns: leader },
  explo_planned: { group: 'Explos π', title: 'Pionnier en explo dans ta section', detail: 'Quand un pionnier est attendu en explo dans ta section, que ses dates changent ou que l’explo est annulée.', concerns: leader },
  explo_feedback: { group: 'Explos π', title: 'Retour sur une explo', detail: 'Quand la section qui l’a accueilli écrit son retour sur l’explo d’un de tes pionniers.', concerns: leader },
  debt: { group: 'Argent', title: 'Argent à payer', detail: 'Quand tu dois de l’argent à une section : le lendemain, puis toutes les deux semaines jusqu’au paiement. Le montant ne s’affiche que dans l’application.', concerns: linked, until: 'Jusqu’à ce que tout soit payé' },
  repaid: { group: 'Argent', title: 'Dépense remboursée', detail: 'Quand une section te rembourse une dépense que tu as avancée.', concerns: linked },
  invoice: { group: 'Argent', title: 'Facture à payer', detail: 'Trois jours avant l’échéance d’une facture de ta section, puis si elle est dépassée.', concerns: treasurer, until: 'Jusqu’au paiement' },
  sales_to_validate: { group: 'Argent', title: 'Ventes à valider', detail: 'Le lundi, s’il reste des ventes payées ou à crédit à mettre dans la Compta de ta section.', concerns: treasurer, until: 'Jusqu’à leur validation' },
  upkeep: { group: 'Administration', title: 'Sauvegarde ou compte Google en panne', detail: 'Après deux jours sans sauvegarde, ou si Google refuse l’accès à un compte lié ; puis chaque semaine.', concerns: admin, until: 'Jusqu’à ce que ce soit réparé' },
  account_created: { group: 'Administration', title: 'Nouveau compte', detail: 'Quand une personne invitée a créé son compte.', concerns: admin },
};

const LISTED = 3;
/** The first of [items], and how many more: a push service refuses a message over 4 kB. */
export const someOf = (items, separator) => {
  const more = items.length - LISTED;
  return `${items.slice(0, LISTED).join(separator)}${more > 0 ? ` et ${more} ${more === 1 ? 'autre' : 'autres'}` : ''}`;
};

/**
 * What the app tells its members. Each notification is kept for the app's own list, which no
 * setting turns off and where one stays only while what it says holds: one that asks for something
 * until it is done, one that informs until what it tells of is over or gone; [push] (push.js)
 * shows it on the devices too, unless the member turned its type off in Mon compte.
 */
export function createNotifications(db, push) {
  const keep = db.prepare('INSERT INTO notifications (user_id, type, title, body, url, subject, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)');
  const muted = db.prepare('SELECT user_id FROM notification_mutes WHERE type = ?');

  /**
   * Tells the accounts [userIds], but the one [by] whom it comes. [url] is the page it opens,
   * [subject] what it is about ([requests] and [news], below), and [pushed] what a locked screen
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

  /** What was told of [subject] is in no one's list any more, even if it still holds. */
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

  return { tell, markRead, settle, due, lastTold, toldOn, forget };
}

/**
 * [requests]: for each type that asks for something, whether what a subject names is still to do,
 * by the ids in it (« debt:12:3 »), the subject itself and when it was told: what is deleted leaves
 * its id to the next one made, which it did not tell of. [news]: the same for each type that only
 * informs, whether what it tells of still holds.
 */
export function addNotificationRoutes(r, db, requests, news) {
  const typesOf = (user) => {
    const who = { isAdmin: !!user.is_admin, led: sectionsLed(db, user.id), decides: roomRights(db, user).decides, person: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(user.id) };
    return Object.entries(TYPES).filter(([, type]) => type.concerns(who));
  };
  /** The ids of those still to do, and of those that still hold: of each, only the last of those told of the same thing. */
  const heldOf = (user) => {
    const concerned = typesOf(user).map(([id]) => id);
    const last = (rules) =>
      db
        .prepare(
          // SQLite takes the other columns from the row of the MAX.
          `SELECT MAX(id) AS id, type, subject, created_at FROM notifications
           WHERE user_id = ? AND subject IS NOT NULL AND type IN (SELECT value FROM json_each(?)) GROUP BY subject`,
        )
        .all(user.id, JSON.stringify(concerned.filter((id) => Object.hasOwn(rules, id))))
        .filter((n) => rules[n.type](n.subject.split(':').slice(1).map(Number), n.subject, n.created_at))
        .map((n) => n.id);
    return { toDo: last(requests), known: last(news) };
  };
  // Once done, « 7 ventes à valider » would still read as if they were to validate.
  const IN_LIST = `FROM notifications WHERE user_id = :userId AND dismissed_at IS NULL AND (type NOT IN (SELECT value FROM json_each(:ruled)) OR id IN (SELECT value FROM json_each(:held)))`;
  const RULED = JSON.stringify([...Object.keys(requests), ...Object.keys(news)]);
  const inList = (user, { toDo, known }) => ({ userId: user.id, ruled: RULED, held: JSON.stringify([...toDo, ...known]) });
  const countsOf = (user) => {
    const held = heldOf(user);
    return { unread: db.prepare(`SELECT COUNT(*) AS n ${IN_LIST} AND read_at IS NULL`).get(inList(user, held)).n, toDo: held.toDo.length };
  };

  r.add('GET', '/api/notifications', (ctx) => {
    const held = heldOf(ctx.user);
    const { toDo } = held;
    return {
      notifications: db
        .prepare(
          `SELECT id, type, title, body, url, created_at, read_at FROM notifications
           WHERE id IN (SELECT id ${IN_LIST} ORDER BY id DESC LIMIT :shown) OR id IN (SELECT value FROM json_each(:toDo)) ORDER BY id DESC`,
        )
        .all({ ...inList(ctx.user, held), toDo: JSON.stringify(toDo), shown: SHOWN })
        .map((n) => {
          const asks = toDo.includes(n.id);
          return { id: n.id, title: n.title, body: n.body, url: n.url, at: n.created_at, read: n.read_at !== null, toDo: asks, until: asks ? TYPES[n.type].until : null };
        }),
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

  // The member has dealt with those that only inform, or takes that back. What asks for something
  // stays until it is done.
  r.add('POST', '/api/notifications/dismissed', (ctx) => {
    refuseImpersonated(ctx.user);
    const { ids, dismissed } = ctx.body;
    if (!Array.isArray(ids) || !ids.every(Number.isInteger)) throw new HttpError(400, 'invalid', { field: 'ids' });
    if (typeof dismissed !== 'boolean') throw new HttpError(400, 'invalid', { field: 'dismissed' });
    db.prepare(
      `UPDATE notifications SET dismissed_at = ?
       WHERE user_id = ? AND id IN (SELECT value FROM json_each(?)) AND type NOT IN (SELECT value FROM json_each(?))`,
    ).run(dismissed ? Date.now() : null, ctx.user.id, JSON.stringify(ids), JSON.stringify(Object.keys(requests)));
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
