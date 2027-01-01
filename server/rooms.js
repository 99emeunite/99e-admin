import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { adminsOf, BRANCHES, sectionJson } from './admin.js';
import { comptaRights, isDate } from './compta.js';
import { leadersOf } from './desk.js';
import { addDays, belgianNow, belgianTime, dayNumber, EVE_FROM, EVENT_COLORS, frDay, TIME_ZONE } from './calendar.js';

const isTime = (v) => typeof v === 'string' && /T([01]\d|2[0-3]):[0-5]\d$/.test(v) && isDate(v.slice(0, -6));

// Two years: a planning is made for a scout year, or the next one with it.
const MAX_DAYS = 731;

/** Refuses what is not a period from a day to another, both included. */
export function checkPeriod(fromDay, toDay) {
  if (!isDate(fromDay)) throw new HttpError(400, 'invalid', { field: 'fromDay' });
  if (!isDate(toDay) || toDay < fromDay || dayNumber(toDay) - dayNumber(fromDay) >= MAX_DAYS) throw new HttpError(400, 'invalid', { field: 'toDay' });
}

/** The period a calendar asks for. */
export function periodAsked(ctx) {
  const fromDay = ctx.query.get('fromDay');
  const toDay = ctx.query.get('toDay');
  checkPeriod(fromDay, toDay);
  return { fromDay, toDay };
}

// The first to start first; [where] on b, a booking.
const bookingsOf = (db, where, ...args) =>
  db
    .prepare(
      `SELECT b.id, b.room_id, b.section_id, b.title, b.starts_at, b.ends_at, b.status, b.calendar_due, b.created_at, r.name AS room, s.name AS section, u.name AS booked_by
       FROM bookings b JOIN rooms r ON r.id = b.room_id JOIN sections s ON s.id = b.section_id LEFT JOIN users u ON u.id = b.booked_by
       WHERE ${where} ORDER BY b.starts_at, b.id`,
    )
    .all(...args);

// Not over yet nor cancelled.
const bookingsToCome = (db, where, ...args) => bookingsOf(db, `b.status <> 'cancelled' AND b.ends_at > ? AND ${where}`, belgianNow(), ...args);

/** Those that hold their room, one that waits for its approval too. */
export const upcomingBookings = (db, where, ...args) => bookingsToCome(db, `b.status <> 'refused' AND ${where}`, ...args);

/** The bookings as the calendar shows them (calendar.js): those confirmed, each in its room's colour. */
export function bookingEvents(db) {
  const due = db.prepare(
    `SELECT b.id, b.title, b.starts_at, b.ends_at, b.status, b.calendar_due, r.name AS room, r.color, s.name AS section
     FROM bookings b JOIN rooms r ON r.id = b.room_id JOIN sections s ON s.id = b.section_id
     WHERE b.calendar_due > 0 ORDER BY b.id LIMIT 1`,
  );
  return {
    next() {
      const b = due.get();
      return (
        b && {
          id: `booking${b.id}`,
          event:
            b.status === 'confirmed'
              ? {
                  summary: `${b.room} · ${b.section} : ${b.title}`,
                  location: b.room,
                  colorId: String(b.color),
                  start: { dateTime: `${b.starts_at}:00`, timeZone: TIME_ZONE },
                  end: { dateTime: `${b.ends_at}:00`, timeZone: TIME_ZONE },
                }
              : null,
          // Changed again meanwhile, it is still due.
          received: () => db.prepare('UPDATE bookings SET calendar_due = 0 WHERE id = ? AND calendar_due = ?').run(b.id, b.calendar_due),
        }
      );
    },
    count: () => db.prepare('SELECT COUNT(*) AS due FROM bookings WHERE calendar_due > 0').get().due,
    renew({ found }) {
      if (!found) db.exec(`UPDATE bookings SET calendar_due = 0 WHERE status <> 'confirmed'`);
      db.prepare(`UPDATE bookings SET calendar_due = calendar_due + 1 WHERE (status = 'confirmed' OR (status = 'cancelled' AND ?)) AND ends_at > ?`).run(found ? 1 : 0, belgianNow());
    },
  };
}

/**
 * The animateurs book, and do the tasks, for the sections they lead; the unit staff and the
 * administrators define the rooms, decide on the bookings to approve, and plan the tasks. They all
 * read both.
 */
export function roomRights(db, user) {
  const { leads, unitStaff } = comptaRights(db, user.id);
  const decides = unitStaff || !!user.is_admin;
  return { leads, decides, reads: decides || sectionsByBranch(db).some((s) => leads(s.id)) };
}

export const unitStaffOf = (db) => db.prepare(`SELECT id FROM sections WHERE branch = 'staff'`).all().flatMap((s) => leadersOf(db, s.id));
/** The accounts [roomRights] lets decide. */
const decidersOf = (db) => [...unitStaffOf(db), ...adminsOf(db)];

/** « le 05/01/2099, de 14:00 à 16:00 ». */
const whenOf = (b) => {
  const [[fromDay, from], [toDay, to]] = [b.starts_at, b.ends_at].map((at) => at.split('T'));
  return fromDay === toDay ? `le ${frDay(fromDay)}, de ${from} à ${to}` : `du ${frDay(fromDay)} à ${from} au ${frDay(toDay)} à ${to}`;
};
const bookingSubject = (id) => `booking:${id}`;

/** What the notifications of the rooms ask for, for addNotificationRoutes. */
export const roomRequests = (db) => ({
  booking_request: ([id]) => upcomingBookings(db, `b.id = ? AND b.status = 'pending'`, id).length > 0,
});

/** Whether what those that only inform tell of a booking still holds, for addNotificationRoutes. */
export const roomNews = (db) => {
  const held = ([id], _subject, toldAt) => upcomingBookings(db, `b.id = ? AND b.created_at <= ? AND b.status = 'confirmed'`, id, toldAt).length > 0;
  return {
    room_booked: held,
    booking_reminder: held,
    // One refused or cancelled is read until the hours it was for.
    booking_answer: ([id], _subject, toldAt) => bookingsOf(db, 'b.id = ? AND b.created_at <= ? AND b.ends_at > ?', id, toldAt, belgianNow()).length > 0,
  };
};

/** Tells a section, the evening before, of the rooms it booked. */
export function createRoomReminders(db, notifications) {
  return async function remind(now) {
    const eve = `${now.slice(0, 10)}T${EVE_FROM}`;
    if (now < eve) return;
    const tomorrow = addDays(now.slice(0, 10), 1);
    for (const b of bookingsToCome(db, `b.status = 'confirmed' AND substr(b.starts_at, 1, 10) = ?`, tomorrow)) {
      // Booked that very evening, it is fresh in mind.
      if (belgianTime(new Date(b.created_at)) >= eve || !notifications.due(`booking:${b.id}`, tomorrow)) continue;
      await notifications.tell('booking_reminder', leadersOf(db, b.section_id), { title: `Demain : ${b.room}`, body: `« ${b.title} » (${b.section}), ${whenOf(b)}.`, url: '/rooms', subject: bookingSubject(b.id) });
    }
  };
}

/** The sections, the youngest branch first. */
export const sectionsByBranch = (db) =>
  db
    .prepare('SELECT id, name, branch, desk_code, desk_name FROM sections ORDER BY name COLLATE NOCASE')
    .all()
    .sort((a, b) => BRANCHES.indexOf(a.branch) - BRANCHES.indexOf(b.branch));

export function addRoomRoutes(r, db, calendar, meetings, notifications) {
  const admin = { auth: 'admin' };
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');
  const roomJson = (room) => ({ id: room.id, name: room.name, needsApproval: !!room.needs_approval, color: room.color });
  const rooms = () => db.prepare('SELECT id, name, needs_approval, color FROM rooms ORDER BY name COLLATE NOCASE').all().map(roomJson);
  const rightsOf = (user) => roomRights(db, user);
  const bookingJson = (b, { leads, decides }) => ({
    id: b.id,
    roomId: b.room_id,
    section: b.section,
    title: b.title,
    startsAt: b.starts_at,
    endsAt: b.ends_at,
    status: b.status,
    // Null for one the calendar does not show.
    inCalendar: b.status === 'confirmed' && calendar.receives() ? b.calendar_due === 0 : null,
    bookedBy: b.booked_by,
    canCancel: b.ends_at > belgianNow() && (decides || leads(b.section_id)),
  });
  const bookingOf = (ctx) => {
    const [booking] = bookingsToCome(db, 'b.id = ?', readId(ctx));
    if (!booking) throw new HttpError(404, 'not_found');
    return booking;
  };

  r.add('GET', '/api/rooms', (ctx) => {
    const rights = rightsOf(ctx.user);
    const sections = sectionsByBranch(db).filter((s) => rights.leads(s.id));
    return {
      reads: rights.reads,
      decides: rights.decides,
      sections: sections.map(sectionJson),
      rooms: rights.reads ? rooms() : [],
      // A refusal is for the section that asked.
      bookings: rights.reads
        ? bookingsToCome(db, 'TRUE')
            .filter((b) => b.status !== 'refused' || rights.leads(b.section_id))
            .map((b) => bookingJson(b, rights))
        : [],
      today: belgianNow().slice(0, 10),
      calendarLinked: calendar.receives(),
      meetingsLinked: !!meetings.linked()?.calendar_id,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  // Those over too, which the page above does not list: for a calendar to show any month. A request
  // no one answered in time is not one of them.
  r.add('GET', '/api/rooms/bookings', (ctx) => {
    const rights = rightsOf(ctx.user);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    const { fromDay, toDay } = periodAsked(ctx);
    const listed = bookingsOf(
      db,
      `(b.status = 'confirmed' OR b.status = 'pending' AND b.ends_at > ?) AND b.starts_at < ? AND b.ends_at > ?`,
      belgianNow(),
      `${addDays(toDay, 1)}T00:00`,
      `${fromDay}T00:00`,
    );
    return { bookings: listed.map((b) => bookingJson(b, rights)) };
  });

  /** The animateurs of the sections other than the one whose booking is confirmed know the room is taken. */
  const tellOtherSections = (booking, by) => {
    const own = leadersOf(db, booking.section_id);
    const others = sectionsByBranch(db).flatMap((s) => leadersOf(db, s.id)).filter((id) => !own.includes(id));
    notifications.tell('room_booked', others, {
      title: `Local réservé : ${booking.room}`,
      body: `${booking.section}, pour « ${booking.title} », ${whenOf(booking)}.`,
      url: '/rooms',
      subject: bookingSubject(booking.id),
      by,
    });
  };
  r.add('POST', '/api/rooms/:id/bookings', (ctx) => {
    const { sectionId, title: given, startsAt, endsAt } = ctx.body ?? {};
    const room = db.prepare('SELECT id, needs_approval FROM rooms WHERE id = ?').get(readId(ctx));
    if (!room) throw new HttpError(404, 'not_found');
    const rights = rightsOf(ctx.user);
    if (!rights.leads(sectionId)) throw new HttpError(403, 'forbidden');
    const title = str(given, { min: 1, max: 80, field: 'title' });
    if (!isTime(startsAt)) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (!isTime(endsAt) || endsAt <= startsAt || endsAt <= belgianNow()) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    // Whoever decides needs no one's approval.
    const confirmed = !room.needs_approval || rights.decides;
    const id = tx(db, () => {
      const [taken] = upcomingBookings(db, 'b.room_id = ? AND b.starts_at < ? AND b.ends_at > ?', room.id, endsAt, startsAt);
      if (taken) throw new HttpError(409, 'room_taken', { section: taken.section, startsAt: taken.starts_at, endsAt: taken.ends_at });
      return db
        .prepare(
          `INSERT INTO bookings (room_id, section_id, title, starts_at, ends_at, status, booked_by, calendar_due, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) RETURNING id`,
        )
        .get(room.id, sectionId, title, startsAt, endsAt, confirmed ? 'confirmed' : 'pending', ctx.user.id, confirmed ? 1 : 0, Date.now()).id;
    });
    calendar.sendLater();
    const [booking] = upcomingBookings(db, 'b.id = ?', id);
    if (!confirmed) {
      notifications.tell('booking_request', decidersOf(db), {
        title: `À approuver : ${booking.room}`,
        body: `${booking.section} demande ce local pour « ${title} », ${whenOf(booking)}.`,
        url: '/rooms',
        subject: bookingSubject(id),
        by: ctx.user.id,
      });
    } else {
      tellOtherSections(booking, ctx.user.id);
    }
    return { status: 201, body: bookingJson(booking, rights) };
  });

  const answered = (booking, answer, by) => {
    notifications.settle(bookingSubject(booking.id));
    notifications.tell('booking_answer', leadersOf(db, booking.section_id), {
      title: `Réservation ${answer} : ${booking.room}`,
      body: `« ${booking.title} » (${booking.section}), ${whenOf(booking)}.`,
      url: '/rooms',
      subject: bookingSubject(booking.id),
      by,
    });
  };
  r.add('POST', '/api/rooms/bookings/:id/decision', (ctx) => {
    if (!rightsOf(ctx.user).decides) throw new HttpError(403, 'forbidden');
    const { accept } = ctx.body ?? {};
    if (typeof accept !== 'boolean') throw new HttpError(400, 'invalid', { field: 'accept' });
    const booking = bookingOf(ctx);
    const { id, status } = booking;
    if (status !== 'pending') throw new HttpError(409, 'booking_decided');
    if (accept) db.prepare(`UPDATE bookings SET status = 'confirmed', calendar_due = calendar_due + 1 WHERE id = ?`).run(id);
    else db.prepare(`UPDATE bookings SET status = 'refused' WHERE id = ?`).run(id);
    calendar.sendLater();
    answered(booking, accept ? 'acceptée' : 'refusée', ctx.user.id);
    if (accept) tellOtherSections(booking, ctx.user.id);
    return { ok: true };
  });

  r.add('DELETE', '/api/rooms/bookings/:id', (ctx) => {
    const booking = bookingOf(ctx);
    const { leads, decides } = rightsOf(ctx.user);
    if (!decides && !leads(booking.section_id)) throw new HttpError(403, 'forbidden');
    db.prepare(`UPDATE bookings SET calendar_due = calendar_due + (status = 'confirmed'), status = 'cancelled' WHERE id = ?`).run(booking.id);
    calendar.sendLater();
    // One refused holds no room: whoever takes it away only clears their list.
    if (booking.status !== 'refused') answered(booking, 'annulée', ctx.user.id);
    return { ok: true };
  });

  const mustDecide = (ctx) => {
    if (!rightsOf(ctx.user).decides) throw new HttpError(403, 'forbidden');
  };
  const readRoom = (body, id = 0) => {
    const { name: given, needsApproval, color } = body ?? {};
    const name = str(given, { min: 1, max: 60, field: 'name' });
    if (typeof needsApproval !== 'boolean') throw new HttpError(400, 'invalid', { field: 'needsApproval' });
    if (!EVENT_COLORS.includes(color)) throw new HttpError(400, 'invalid', { field: 'color' });
    if (db.prepare('SELECT 1 FROM rooms WHERE name = ? AND id <> ?').get(name, id)) throw new HttpError(409, 'room_name_taken');
    return { name, needsApproval: needsApproval ? 1 : 0, color };
  };
  r.add('POST', '/api/rooms', (ctx) => {
    mustDecide(ctx);
    const { name, needsApproval, color } = readRoom(ctx.body);
    const room = db.prepare('INSERT INTO rooms (name, needs_approval, color, created_at) VALUES (?, ?, ?, ?) RETURNING id, name, needs_approval, color').get(name, needsApproval, color, Date.now());
    return { status: 201, body: roomJson(room) };
  });
  r.add('PATCH', '/api/rooms/:id', (ctx) => {
    mustDecide(ctx);
    const id = readId(ctx);
    const { name, needsApproval, color } = readRoom(ctx.body, id);
    const before = db.prepare('SELECT name, color FROM rooms WHERE id = ?').get(id);
    if (!before) throw new HttpError(404, 'not_found');
    const room = db.prepare('UPDATE rooms SET name = ?, needs_approval = ?, color = ? WHERE id = ? RETURNING id, name, needs_approval, color').get(name, needsApproval, color, id);
    if (name !== before.name || color !== before.color) {
      db.prepare(`UPDATE bookings SET calendar_due = calendar_due + 1 WHERE room_id = ? AND status = 'confirmed' AND ends_at > ?`).run(id, belgianNow());
      calendar.sendLater();
    }
    return roomJson(room);
  });
  r.add('DELETE', '/api/rooms/:id', async (ctx) => {
    mustDecide(ctx);
    const id = readId(ctx);
    if (upcomingBookings(db, 'b.room_id = ?', id).length) throw new HttpError(409, 'room_has_bookings');
    // The bookings go with the room: one cancelled a moment ago leaves the calendar first.
    if (calendar.receives()) await calendar.send();
    if (!db.prepare('DELETE FROM rooms WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
    return { ok: true };
  });

  // [accessLost] is asked of Google by the page alone: an account just linked, or written to, gives access.
  const calendarJson = (accessLost = false) => {
    const c = calendar.linked();
    return c ? { email: c.email, calendarId: c.calendar_id, calendarName: calendar.name, linkedAt: c.linked_at, due: calendar.due(), accessLost } : null;
  };
  r.add('GET', '/api/admin/calendar', async () => ({ calendar: calendarJson(await calendar.accessLost()) }), admin);
  r.add(
    'POST',
    '/api/admin/calendar',
    async (ctx) => {
      await calendar.link(ctx.body.code);
      calendar.sendLater();
      return { calendar: calendarJson() };
    },
    admin,
  );
  r.add('GET', '/api/admin/calendar/calendars', async () => ({ calendars: await calendar.calendars() }), admin);
  r.add(
    'PATCH',
    '/api/admin/calendar',
    async (ctx) => {
      const { calendarId } = ctx.body;
      await calendar.choose(calendarId === null ? null : str(calendarId, { min: 1, max: 1024, field: 'calendarId' }));
      calendar.sendLater();
      return { calendar: calendarJson() };
    },
    admin,
  );
  r.add(
    'POST',
    '/api/admin/calendar/send',
    async () => {
      await calendar.send();
      return { calendar: calendarJson() };
    },
    admin,
  );
  r.add(
    'DELETE',
    '/api/admin/calendar',
    async () => {
      await calendar.unlink();
      return { ok: true };
    },
    admin,
  );
}
