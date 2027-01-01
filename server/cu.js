import { HttpError, fileBytes, int, startsWith, str } from './http.js';
import { tx } from './db.js';
import { isDate } from './compta.js';
import { leadersOf } from './desk.js';
import { inFileName } from './drive.js';
import { addDays, belgianNow, belgianTime, frDay } from './calendar.js';
import { councilEventId, eventTimes, takeAway } from './meetings.js';
import { someOf } from './notifications.js';
import { scoutYearOf } from './receipts.js';
import { readRichText, richTextJson } from './rich-text.js';
import { roomRights, sectionsByBranch } from './rooms.js';
import { CORRECTING_MS, isHour } from './tasks.js';

// A report of some tens of pages with its pictures. The body carries it in base64, with its text.
const MAX_PDF = 10 * 1024 * 1024;
const MAX_TEXT = 2_000_000;
const BODY_LIMIT = 20 * 1024 * 1024;
// A year ahead: a planning of the meetings is made for a scout year.
const AHEAD_DAYS = 366;
const FOUND = 100;
// Around the words found in an excerpt; a text keeps neither.
const [FOUND_FROM, FOUND_TO] = ['\u0001', '\u0002'];

const today = () => belgianNow().slice(0, 10);
/** « 2026-11-12 CU Rapport.pdf », as the Drive lists it: by date. */
const fileName = (day, title) => inFileName(`${day} CU ${title}.pdf`);
// A PDF may draw « fi » as one letter, or an accent apart from its own (NFKC).
const searchable = (text) => text.normalize('NFKC').replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, ' ');
/** The text of a rich text as the database keeps it, without its layout. */
const plainText = (kept) =>
  JSON.parse(kept)
    .map((op) => op.insert)
    .join('');

/** The animateurs, the Route and the unit staff: those who read the councils. */
const readersOf = (db) => sectionsByBranch(db).flatMap((s) => leadersOf(db, s.id));

/** The councils added in the CU as the meetings' calendar shows them (meetings.js), for the animateurs. */
export function councilEvents(db) {
  const due = db.prepare('SELECT id, day, starts_at, ends_at, place, calendar_due FROM cu_meetings WHERE added AND calendar_due > 0 ORDER BY id LIMIT 1');
  return {
    next() {
      const c = due.get();
      if (!c) return undefined;
      const id = councilEventId(c.id);
      return {
        id,
        ownId: id,
        event: { summary: 'Pour les staffs, CU', ...(c.place ? { location: c.place } : {}), ...eventTimes({ fromDay: c.day, toDay: c.day, startsAt: c.starts_at, endsAt: c.ends_at }) },
        // Changed again meanwhile, it is still due.
        received: () => db.prepare('UPDATE cu_meetings SET calendar_due = 0 WHERE id = ? AND calendar_due = ?').run(c.id, c.calendar_due),
      };
    },
    count: () => db.prepare('SELECT COUNT(*) AS due FROM cu_meetings WHERE added AND calendar_due > 0').get().due,
    // The calendar of the drafts holds no council.
    renew(draft) {
      if (!draft) db.prepare('UPDATE cu_meetings SET calendar_due = calendar_due + 1 WHERE added AND day >= ?').run(today());
    },
  };
}

/**
 * The unit's councils (CU), each known by its day: those the meetings' calendar has, and those the
 * unit staff adds here, which that calendar then shows. Before one, its agenda; after it, its reports, PDFs kept in the linked
 * Drive, whose words are searched. The animateurs, the Route and the unit staff read them; the unit
 * staff and the administrators write.
 */
export function addCuRoutes(r, db, { drive, meetings, notifications }) {
  const rightsOf = (ctx) => roomRights(db, ctx.user);
  const reader = (ctx) => {
    const rights = rightsOf(ctx);
    if (!rights.reads) throw new HttpError(403, 'forbidden');
    return rights;
  };
  const writer = (ctx) => {
    if (!rightsOf(ctx).decides) throw new HttpError(403, 'forbidden');
  };
  const readDay = (v, field = 'day') => {
    if (!isDate(v)) throw new HttpError(400, 'invalid', { field });
    return v;
  };
  const dayOf = (ctx) => {
    if (!isDate(ctx.params.day)) throw new HttpError(404, 'not_found');
    return ctx.params.day;
  };
  // A council may end after midnight.
  const readTyped = ({ startsAt, endsAt, place }) => {
    if (startsAt !== null && !isHour(startsAt)) throw new HttpError(400, 'invalid', { field: 'startsAt' });
    if (startsAt === null ? endsAt !== null : !isHour(endsAt)) throw new HttpError(400, 'invalid', { field: 'endsAt' });
    return [startsAt, endsAt, str(place, { max: 200, field: 'place' }) || null];
  };

  const keptOn = (day) => db.prepare('SELECT id, day, added, agenda, agenda_published_at FROM cu_meetings WHERE day = ?').get(day);
  const documents = (where, ...args) =>
    db
      .prepare(
        `SELECT d.id, d.day, d.title, d.drive_file_id, d.readable, d.imported_at, u.name AS imported_by
         FROM cu_documents d LEFT JOIN users u ON u.id = d.imported_by WHERE ${where} ORDER BY d.day, d.imported_at, d.id`,
      )
      .all(...args);
  const documentJson = (d) => ({ id: d.id, day: d.day, title: d.title, readable: d.readable === 1, importedAt: d.imported_at, importedBy: d.imported_by });
  const documentOf = (ctx) => {
    const [found] = documents('d.id = ?', int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id'));
    if (!found) throw new HttpError(404, 'not_found');
    return found;
  };

  const indexAgenda = (day) => {
    const { id, agenda } = db.prepare('SELECT id, agenda FROM cu_meetings WHERE day = ?').get(day);
    db.prepare('DELETE FROM cu_agenda_search WHERE rowid = ?').run(id);
    if (agenda !== null) db.prepare('INSERT INTO cu_agenda_search (rowid, body) VALUES (?, ?)').run(id, searchable(plainText(agenda)));
  };
  const forget = (day) => {
    const { id, added } = keptOn(day);
    tx(db, () => {
      if (added) takeAway(db, councilEventId(id));
      db.prepare('DELETE FROM cu_agenda_search WHERE rowid = ?').run(id);
      db.prepare('DELETE FROM cu_meetings WHERE id = ?').run(id);
    });
    meetings.sendLater();
  };

  // Without the calendar, or without Google's answer, the councils are those the app holds.
  async function inCalendar(fromDay, toDay) {
    if (!meetings.linked()?.calendar_id) return { held: [], failed: false };
    try {
      return { held: (await meetings.inCalendar(fromDay, toDay)).filter((m) => m.cu), failed: false };
    } catch (err) {
      if (!(err instanceof HttpError)) console.error(`The councils were not read from the calendar: ${err.message}`);
      return { held: [], failed: true };
    }
  }

  /**
   * The councils from [fromDay] to [toDay], the first one first: those of the calendar, those added
   * here, and those an agenda or a document is kept for. An agenda not published yet is for those
   * who write it.
   */
  async function councils(fromDay, toDay, { decides }) {
    const { held, failed } = await inCalendar(fromDay, toDay);
    // The first of a day in the calendar is the day's council.
    const calendar = new Map(held.reverse().map((m) => [m.fromDay, m]));
    const kept = new Map(
      db
        .prepare('SELECT day, added, starts_at, ends_at, place, agenda, agenda_published_at FROM cu_meetings WHERE day BETWEEN ? AND ?')
        .all(fromDay, toDay)
        .map((c) => [c.day, c]),
    );
    const imported = Map.groupBy(documents('d.day BETWEEN ? AND ?', fromDay, toDay), (d) => d.day);
    const days = [...new Set([...calendar.keys(), ...kept.keys(), ...imported.keys()])].filter((day) => day >= fromDay).sort();
    return {
      failed,
      cus: days.map((day) => {
        const meeting = calendar.get(day);
        const c = kept.get(day);
        const published = c !== undefined && c.agenda_published_at !== null;
        return {
          day,
          title: meeting?.title ?? null,
          startsAt: meeting ? meeting.startsAt : (c?.starts_at ?? null),
          endsAt: meeting ? meeting.endsAt : (c?.ends_at ?? null),
          place: meeting ? meeting.place : (c?.place ?? null),
          inCalendar: meeting !== undefined,
          added: c?.added === 1,
          agenda: c !== undefined && (decides || published) ? richTextJson(c.agenda) : null,
          agendaPublished: published,
          documents: (imported.get(day) ?? []).map(documentJson),
        };
      }),
    };
  }

  r.add('GET', '/api/cu', async (ctx) => {
    const rights = rightsOf(ctx);
    const day = today();
    const { cus, failed } = rights.reads ? await councils(day, addDays(day, AHEAD_DAYS), rights) : { cus: [], failed: false };
    const past = db.prepare('SELECT day FROM cu_documents WHERE day < ? UNION SELECT day FROM cu_meetings WHERE day < ?').all(day, day);
    return {
      reads: rights.reads,
      writes: rights.decides,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
      driveLinked: !!drive.linked(),
      meetingsLinked: !!meetings.linked()?.calendar_id,
      calendarFailed: failed,
      today: day,
      upcoming: cus,
      years: rights.reads ? [...new Set([day, ...past.map((p) => p.day)].map(scoutYearOf))].sort((a, b) => b - a) : [],
    };
  });

  // The councils over of a scout year, the last one first.
  r.add('GET', '/api/cu/years/:year', async (ctx) => {
    const rights = reader(ctx);
    const year = int(ctx.params.year, 1900, 2100, 'year');
    const yesterday = addDays(today(), -1);
    const [fromDay, last] = [`${year}-09-01`, `${year + 1}-08-31`];
    const toDay = last < yesterday ? last : yesterday;
    const { cus, failed } = toDay < fromDay ? { cus: [], failed: false } : await councils(fromDay, toDay, rights);
    return { year, calendarFailed: failed, cus: cus.reverse() };
  });

  // Every word asked for, or a word that starts with it, whatever the accents and the case.
  r.add('GET', '/api/cu/search', (ctx) => {
    const { decides } = reader(ctx);
    const words = str(ctx.query.get('q'), { max: 200, field: 'q' }).normalize('NFKC').match(/[\p{L}\p{N}]+/gu) ?? [];
    if (!words.length) return { found: [] };
    const asked = words.map((w) => `"${w}"*`).join(' ');
    const excerptOf = (marked) =>
      marked
        .replace(/\s+/g, ' ')
        .split(FOUND_FROM)
        .flatMap((piece, i) => {
          const [found, rest] = i === 0 ? ['', piece] : piece.split(FOUND_TO);
          return [...(found ? [{ text: found, found: true }] : []), ...(rest ? [{ text: rest, found: false }] : [])];
        });
    const inDocuments = db
      .prepare(
        `SELECT d.id, d.day, d.title, snippet(cu_document_search, 1, ?, ?, '…', 24) AS excerpt
         FROM cu_document_search JOIN cu_documents d ON d.id = cu_document_search.rowid
         WHERE cu_document_search MATCH ? ORDER BY d.day DESC, d.id LIMIT ?`,
      )
      .all(FOUND_FROM, FOUND_TO, asked, FOUND)
      .map((d) => ({ day: d.day, document: { id: d.id, title: d.title }, agenda: null, excerpt: excerptOf(d.excerpt) }));
    const inAgendas = db
      .prepare(
        `SELECT m.day, m.agenda, snippet(cu_agenda_search, 0, ?, ?, '…', 24) AS excerpt
         FROM cu_agenda_search JOIN cu_meetings m ON m.id = cu_agenda_search.rowid
         WHERE cu_agenda_search MATCH ? AND (? OR m.agenda_published_at IS NOT NULL) ORDER BY m.day DESC LIMIT ?`,
      )
      .all(FOUND_FROM, FOUND_TO, asked, decides ? 1 : 0, FOUND)
      .map((m) => ({ day: m.day, document: null, agenda: richTextJson(m.agenda), excerpt: excerptOf(m.excerpt) }));
    return { found: [...inDocuments, ...inAgendas].sort((a, b) => (a.day < b.day ? 1 : a.day > b.day ? -1 : 0)).slice(0, FOUND) };
  });

  r.add('POST', '/api/cu/meetings', (ctx) => {
    writer(ctx);
    const day = readDay(ctx.body.day);
    const typed = readTyped(ctx.body);
    if (keptOn(day)?.added) throw new HttpError(409, 'cu_exists');
    db.prepare(
      `INSERT INTO cu_meetings (day, added, starts_at, ends_at, place, calendar_due) VALUES (?, 1, ?, ?, ?, 1)
       ON CONFLICT (day) DO UPDATE SET added = 1, starts_at = excluded.starts_at, ends_at = excluded.ends_at, place = excluded.place, calendar_due = calendar_due + 1`,
    ).run(day, ...typed);
    meetings.sendLater();
    return { status: 201, body: { ok: true } };
  });

  // Another day for a council, and for all the app holds of it; for one added here, its hours and
  // its place too.
  r.add('PATCH', '/api/cu/meetings/:day', async (ctx) => {
    writer(ctx);
    const from = dayOf(ctx);
    const to = readDay(ctx.body.day);
    const kept = keptOn(from);
    const moved = to === from ? [] : documents('d.day = ?', from);
    if (!kept && !moved.length) throw new HttpError(404, 'not_found');
    const typed = kept?.added ? readTyped(ctx.body) : null;
    if (kept && to !== from && keptOn(to)) throw new HttpError(409, 'cu_exists');
    // The Drive first: when it does not answer, nothing has changed, and it may be asked again.
    for (const d of moved) await drive.placeCuDocument(d.drive_file_id, scoutYearOf(to), fileName(to, d.title));
    tx(db, () => {
      db.prepare('UPDATE cu_meetings SET day = ? WHERE day = ?').run(to, from);
      if (typed) db.prepare('UPDATE cu_meetings SET starts_at = ?, ends_at = ?, place = ?, calendar_due = calendar_due + 1 WHERE day = ?').run(...typed, to);
      db.prepare('UPDATE cu_documents SET day = ? WHERE day = ?').run(to, from);
    });
    meetings.sendLater();
    return { ok: true };
  });

  // What the app holds of a council but its documents: one added here is no longer held.
  r.add('DELETE', '/api/cu/meetings/:day', (ctx) => {
    writer(ctx);
    const day = dayOf(ctx);
    if (!keptOn(day)) throw new HttpError(404, 'not_found');
    forget(day);
    return { ok: true };
  });

  r.add('PATCH', '/api/cu/meetings/:day/agenda', async (ctx) => {
    writer(ctx);
    const day = dayOf(ctx);
    const agenda = readRichText(ctx.body.agenda, 'agenda');
    const { published } = ctx.body;
    if (typeof published !== 'boolean') throw new HttpError(400, 'invalid', { field: 'published' });
    const before = keptOn(day);
    if (agenda === null && !before?.added) {
      if (before) forget(day);
      return { ok: true };
    }
    const publishedAt = agenda !== null && published ? (before?.agenda_published_at ?? Date.now()) : null;
    db.prepare(
      `INSERT INTO cu_meetings (day, agenda, agenda_published_at) VALUES (?, ?, ?)
       ON CONFLICT (day) DO UPDATE SET agenda = excluded.agenda, agenda_published_at = excluded.agenda_published_at`,
    ).run(day, agenda, publishedAt);
    indexAgenda(day);
    // The agenda of a council over is written for the record.
    if (publishedAt !== null && before?.agenda_published_at == null && day >= today()) {
      await notifications.tell('cu_agenda', readersOf(db), {
        title: `Ordre du jour du CU du ${frDay(day)}`,
        body: 'Le staff d’unité a publié l’ordre du jour.',
        url: '/cu',
        subject: `agenda:${keptOn(day).id}`,
        by: ctx.user.id,
      });
    }
    return { ok: true };
  });

  // A report as the app reads it: the PDF, and its text for the search, null when it found none (a
  // scan). Only the reports of the scout year under way are told of.
  r.add(
    'POST',
    '/api/cu/documents',
    async (ctx) => {
      writer(ctx);
      const b = ctx.body;
      const day = readDay(b.day);
      const title = str(b.title, { min: 1, max: 100, field: 'title' });
      if (b.text !== null && !(typeof b.text === 'string' && b.text.trim() !== '' && b.text.length <= MAX_TEXT)) throw new HttpError(400, 'invalid', { field: 'text' });
      const pdf = fileBytes(b.pdf);
      if (!startsWith(pdf, Buffer.from('%PDF-'))) throw new HttpError(400, 'invalid', { field: 'pdf' });
      if (pdf.length > MAX_PDF) throw new HttpError(413, 'too_large');
      const fileId = await drive.putCuDocument(scoutYearOf(day), { name: fileName(day, title), type: 'application/pdf', bytes: pdf });
      const id = tx(db, () => {
        const made = db
          .prepare('INSERT INTO cu_documents (day, title, drive_file_id, readable, told, imported_by, imported_at) VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id')
          .get(day, title, fileId, b.text === null ? 0 : 1, scoutYearOf(day) === scoutYearOf(today()) ? 0 : 1, ctx.user.id, Date.now());
        db.prepare('INSERT INTO cu_document_search (rowid, title, body) VALUES (?, ?, ?)').run(made.id, title, searchable(b.text ?? ''));
        return made.id;
      });
      return { status: 201, body: documentJson(documents('d.id = ?', id)[0]) };
    },
    { bodyLimit: BODY_LIMIT },
  );

  r.add('PATCH', '/api/cu/documents/:id', async (ctx) => {
    writer(ctx);
    const d = documentOf(ctx);
    const day = readDay(ctx.body.day);
    const title = str(ctx.body.title, { min: 1, max: 100, field: 'title' });
    await drive.placeCuDocument(d.drive_file_id, scoutYearOf(day), fileName(day, title));
    tx(db, () => {
      db.prepare('UPDATE cu_documents SET day = ?, title = ? WHERE id = ?').run(day, title, d.id);
      db.prepare('UPDATE cu_document_search SET title = ? WHERE rowid = ?').run(title, d.id);
    });
    return documentJson(documents('d.id = ?', d.id)[0]);
  });

  r.add('GET', '/api/cu/documents/:id/pdf', async (ctx) => {
    reader(ctx);
    const bytes = await drive.read(documentOf(ctx).drive_file_id);
    if (!bytes) throw new HttpError(404, 'cu_file_gone');
    return { bytes, type: 'application/pdf' };
  });

  r.add('DELETE', '/api/cu/documents/:id', async (ctx) => {
    writer(ctx);
    const d = documentOf(ctx);
    await drive.trash(d.drive_file_id);
    tx(db, () => {
      db.prepare('DELETE FROM cu_document_search WHERE rowid = ?').run(d.id);
      db.prepare('DELETE FROM cu_documents WHERE id = ?').run(d.id);
    });
    return { ok: true };
  });
}

/** Whether what is told of a council still holds, for addNotificationRoutes. */
export const cuNews = (db) => ({
  cu_agenda: ([id], _subject, toldAt) => !!db.prepare('SELECT 1 FROM cu_meetings WHERE id = ? AND agenda_published_at <= ? AND day >= ?').get(id, toldAt, today()),
  cu_report: (ids, _subject, toldAt) => !!db.prepare('SELECT 1 FROM cu_documents WHERE id IN (SELECT value FROM json_each(?)) AND imported_at <= ?').get(JSON.stringify(ids), toldAt),
});

/**
 * Tells the readers of the reports imported, once none was for CORRECTING_MS: several come one
 * after the other, and one imported by mistake is deleted before anyone hears of it.
 */
export function createCuReminders(db, notifications) {
  return async function remind(now) {
    const due = db.prepare('SELECT id, day, title, imported_by, imported_at FROM cu_documents WHERE told = 0 ORDER BY day, id').all();
    if (!due.length || belgianTime(new Date(Math.max(...due.map((d) => d.imported_at)) + CORRECTING_MS)) > now) return;
    db.exec('UPDATE cu_documents SET told = 1 WHERE told = 0');
    const days = [...new Set(due.map((d) => d.day))];
    const importers = [...new Set(due.map((d) => d.imported_by))];
    const message =
      days.length > 1
        ? { title: 'Nouveaux rapports de CU', body: `Ceux des CU du ${someOf(days.map(frDay), ', ')} sont dans le module CU.` }
        : { title: `Rapport du CU du ${frDay(days[0])}`, body: due.length === 1 ? `« ${due[0].title} » est dans le module CU.` : `${due.length} documents sont dans le module CU.` };
    await notifications.tell('cu_report', readersOf(db), { ...message, url: '/cu', subject: `reports:${due.map((d) => d.id).join(':')}`, by: importers.length === 1 ? importers[0] : null });
  };
}
