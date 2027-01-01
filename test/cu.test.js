import { test, describe, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit, UNIT } from './unit.js';
import { csv, kaa, line } from './desk-file.js';
import { fakeGoogle, googleConfig } from './fake-google.js';
import { addDays, belgianNow, frDay } from '../server/calendar.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

const MEETINGS = 'openid email https://www.googleapis.com/auth/calendar.calendarlist.readonly https://www.googleapis.com/auth/calendar.events';
const TODAY = belgianNow().slice(0, 10);
const day = (n) => addDays(TODAY, n);
const scoutYear = (on) => Number(on.slice(0, 4)) - (on.slice(5, 7) < '09' ? 1 : 0);
const THIS_YEAR = scoutYear(TODAY);
const wholeDay = (summary, on, more = {}) => ({ summary, start: { date: on }, end: { date: addDays(on, 1) }, ...more });
const lines = (text) => [{ insert: `${text}\n` }];

/**
 * The unit with its Drive linked and, with [events], the calendar of its meetings holding them.
 * Hathi and Bagheera are the unit staff, Baloo, Raksha and Kaa animateurs, Mowgli a cub.
 */
async function withCu({ driveLinked = true, events = null } = {}) {
  const google = fakeGoogle({
    drive: { email: 'unite@gmail.com', refreshToken: 'lasting-1' },
    other: { email: 'autre@gmail.com', refreshToken: 'lasting-3' },
    agenda: { email: 'agenda@gmail.com', refreshToken: 'lasting-2', scope: MEETINGS },
  });
  const s = await startUnit(servers, googleConfig(google));
  const { call, admin, tokens } = s;
  if (driveLinked) await call('/api/admin/drive', { method: 'POST', token: admin, body: { code: 'drive' } });
  if (events) {
    google.calendars.set('reunions', { email: 'agenda@gmail.com', summary: 'Réunions', events: new Map(events.map((e, i) => [String(i), e])) });
    await call('/api/admin/meetings', { method: 'POST', token: admin, body: { code: 'agenda' } });
    await call('/api/admin/meetings', { method: 'PATCH', token: admin, body: { calendarId: 'reunions' } });
  }
  const root = (await call('/api/admin/drive', { token: admin })).data.drive?.folderId;
  // What the Drive shows in the folder at the end of [path], from the app's, by name.
  const drive = (...path) => google.listed('unite@gmail.com', google.folderAt('unite@gmail.com', root, ...path)).sort();
  const as = (who, method, path, body) => call(path, { method, token: tokens[who], body });
  // As the app sends it: the PDF, and the text it read in it.
  const upload = (fields = {}, who = 'Hathi') =>
    as(who, 'POST', '/api/cu/documents', {
      day: '2025-11-12',
      title: 'Rapport',
      text: 'Présents : Hathi, Bagheera, Baloo.',
      pdf: Buffer.from(`%PDF-1.7\n${fields.title ?? 'Rapport'}`).toString('base64'),
      ...fields,
    });
  const page = async (who = 'Baloo') => (await as(who, 'GET', '/api/cu')).data;
  const year = async (y, who = 'Baloo') => (await as(who, 'GET', `/api/cu/years/${y}`)).data.cus;
  const search = async (q, who = 'Baloo') => (await as(who, 'GET', `/api/cu/search?q=${encodeURIComponent(q)}`)).data.found;
  const pdf = async (id, who = 'Baloo') => {
    const res = await fetch(`${s.base}/api/cu/documents/${id}/pdf`, { headers: { Authorization: `Bearer ${tokens[who]}` } });
    return { status: res.status, type: res.headers.get('content-type'), text: await res.text() };
  };
  const heard = async (who) => (await as(who, 'GET', '/api/notifications')).data.notifications.map((n) => `${n.title} | ${n.body}`);
  const agenda = (on, text, published, who = 'Hathi') => as(who, 'PATCH', `/api/cu/meetings/${on}/agenda`, { agenda: text === null ? null : lines(text), published });
  return { ...s, google, as, drive, upload, page, year, search, pdf, heard, agenda };
}

const titles = (cus) => cus.map((c) => [c.day, ...c.documents.map((d) => d.title)]);
const marked = (found) => found.excerpt.map((part) => (part.found ? `[${part.text}]` : part.text)).join('');

describe('CU: the reports of the unit’s councils', () => {
  test('the unit staff imports the reports of a council as PDFs; the animateurs read them by scout year, the last council first, and open them; a cub reads nothing', async () => {
    const { upload, page, year, pdf, as } = await withCu();
    const { status, data: report } = await upload();
    assert.equal(status, 201);
    assert.deepEqual([report.day, report.title, report.readable, report.importedBy], ['2025-11-12', 'Rapport', true, 'Hathi']);
    await upload({ title: 'Annexe budget' });
    await upload({ day: '2026-02-03' });
    await upload({ day: '2025-08-31' });

    const baloo = await page();
    assert.deepEqual([baloo.reads, baloo.writes, baloo.driveLinked], [true, false, true]);
    assert.deepEqual(baloo.years, [...new Set([THIS_YEAR, 2025, 2024])]);
    assert.deepEqual(titles(await year(2025)), [
      ['2026-02-03', 'Rapport'],
      ['2025-11-12', 'Rapport', 'Annexe budget'],
    ]);
    assert.deepEqual(titles(await year(2024)), [['2025-08-31', 'Rapport']]);
    assert.deepEqual(await pdf(report.id), { status: 200, type: 'application/pdf', text: '%PDF-1.7\nRapport' });
    assert.equal((await page('Hathi')).writes, true);

    assert.equal((await upload({}, 'Baloo')).status, 403);
    assert.equal((await as('Baloo', 'DELETE', `/api/cu/documents/${report.id}`)).status, 403);
    const cub = await page('Mowgli');
    assert.deepEqual([cub.reads, cub.writes, cub.years, cub.upcoming], [false, false, [], []]);
    assert.equal((await as('Mowgli', 'GET', '/api/cu/years/2025')).status, 403);
    assert.equal((await as('Mowgli', 'GET', '/api/cu/search?q=budget')).status, 403);
    assert.equal((await pdf(report.id, 'Mowgli')).status, 403);
  });

  test('a member of the Route who leads no section reads the reports too', async () => {
    const { importDesk, upload, year } = await withCu();
    await importDesk(csv(...UNIT.filter((l) => !l.includes('Kaa')), line(kaa, 'iama', 'Iama local')));
    await upload();
    assert.deepEqual(titles(await year(2025, 'Kaa')), [['2025-11-12', 'Rapport']]);
  });

  test('a report is a file of the Drive, under « CU » then its scout year, named by its date; another date or title renames and moves it, and deleting it puts it in the Drive’s bin', async () => {
    const { upload, drive, year, pdf, as, google } = await withCu();
    const { data: report } = await upload();
    assert.deepEqual(drive('CU', '2025-2026'), ['2025-11-12 CU Rapport.pdf']);

    const changed = await as('Hathi', 'PATCH', `/api/cu/documents/${report.id}`, { day: '2024-10-01', title: 'PV / décisions' });
    assert.deepEqual([changed.data.day, changed.data.title], ['2024-10-01', 'PV / décisions']);
    assert.deepEqual([drive('CU', '2025-2026'), drive('CU', '2024-2025')], [[], ['2024-10-01 CU PV   décisions.pdf']]);
    assert.deepEqual(titles(await year(2024)), [['2024-10-01', 'PV / décisions']]);
    assert.equal((await as('Baloo', 'PATCH', `/api/cu/documents/${report.id}`, { day: '2024-10-01', title: 'x' })).status, 403);

    // Google does not answer: the report stays as it was, to try again.
    google.enabled = false;
    assert.notEqual((await as('Hathi', 'PATCH', `/api/cu/documents/${report.id}`, { day: '2025-11-12', title: 'Rapport' })).status, 200);
    google.enabled = true;
    assert.deepEqual(titles(await year(2024)), [['2024-10-01', 'PV / décisions']]);

    assert.equal((await as('Hathi', 'DELETE', `/api/cu/documents/${report.id}`)).status, 200);
    assert.deepEqual([drive('CU', '2024-2025'), await year(2024)], [[], []]);
    assert.equal((await pdf(report.id)).status, 404);
  });

  test('another account’s Drive is not linked while the reports are in the one linked', async () => {
    const { call, admin, upload } = await withCu();
    await upload();
    const other = await call('/api/admin/drive', { method: 'POST', token: admin, body: { code: 'other' } });
    assert.deepEqual([other.status, other.data.error], [409, 'drive_in_use']);
  });

  test('nothing is imported without a Drive linked, nor what is not a PDF, a PDF over 10 MB, or a report without a date or a title', async () => {
    const without = await withCu({ driveLinked: false });
    assert.equal((await without.page()).driveLinked, false);
    assert.deepEqual([(await without.upload()).status, (await without.upload()).data.error], [409, 'drive_not_linked']);
    assert.deepEqual(await without.year(2025), []);

    const { upload } = await withCu();
    const refused = async (fields) => {
      const { status, data } = await upload(fields);
      return [status, data.field ?? data.error];
    };
    assert.deepEqual(await refused({ pdf: Buffer.from('PK\u0003\u0004').toString('base64') }), [400, 'pdf']);
    assert.deepEqual(await refused({ pdf: Buffer.concat([Buffer.from('%PDF-'), Buffer.alloc(10 * 1024 * 1024)]).toString('base64') }), [413, 'too_large']);
    assert.deepEqual(await refused({ day: '12/11/2025' }), [400, 'day']);
    assert.deepEqual(await refused({ title: ' ' }), [400, 'title']);
    assert.deepEqual(await refused({ text: '' }), [400, 'text']);
  });

  test('the search finds the reports that hold every word asked for, or a word starting with it, whatever the accents and the case, with the words around them, the last council first; a scan is found by its title alone', async () => {
    const { upload, search, as } = await withCu();
    await upload({ text: 'Présents : Hathi, Baloo.\nLe budget du camp d’été est approuvé à l’unanimité.' });
    await upload({ day: '2026-02-03', text: 'Fête d’unité : la Meute prépare le BUDGET des boissons.' });
    const { data: scan } = await upload({ day: '2026-03-10', title: 'Budget scanné', text: null });
    assert.equal(scan.readable, false);

    const found = await search('budg');
    assert.deepEqual(found.map((f) => [f.day, f.document.title, f.agenda]), [
      ['2026-03-10', 'Budget scanné', null],
      ['2026-02-03', 'Rapport', null],
      ['2025-11-12', 'Rapport', null],
    ]);
    assert.equal(found[0].document.id, scan.id);
    assert.equal(marked(found[1]), 'Fête d’unité : la Meute prépare le [BUDGET] des boissons.');
    assert.deepEqual((await search('ete BUDGET')).map(marked), ['Présents : Hathi, Baloo. Le [budget] du camp d’[été] est approuvé à l’unanimité.']);
    assert.deepEqual((await search('fete unite')).map((f) => f.day), ['2026-02-03']);
    assert.deepEqual(await search('budget louveteaux'), []);
    assert.deepEqual(await search('"* ('), []);

    // As a PDF may draw them: « fi » in one letter, the accent of « é » apart.
    await upload({ day: '2026-04-01', text: 'La \ufb01che santé de\u0301taillée' });
    assert.deepEqual((await search('fiche detaillee')).map((f) => f.day), ['2026-04-01']);

    const [report] = await search('camp');
    await as('Hathi', 'DELETE', `/api/cu/documents/${report.document.id}`);
    assert.deepEqual(await search('camp'), []);
  });

  test('the councils over of a year are those of the meetings’ calendar whose title says « CU » or « Conseil d’unité », with their hours in Belgium and their place, and those a report is kept for', async () => {
    const { upload, year } = await withCu({
      events: [
        { summary: 'Pour les staff, CU de rentrée', location: 'Local du SU', start: { dateTime: '2025-09-17T18:00:00Z' }, end: { dateTime: '2025-09-17T20:30:00Z' } },
        wholeDay('Conseil d’Unité', '2025-11-12'),
        wholeDay('Réunion', '2025-11-15'),
        wholeDay('Souper des écus', '2025-12-06'),
      ],
    });
    await upload();
    await upload({ day: '2026-01-07' });
    assert.deepEqual(
      (await year(2025)).map((c) => [c.day, c.title, c.startsAt, c.endsAt, c.place, c.inCalendar, c.documents.length]),
      [
        ['2026-01-07', null, null, null, null, false, 1],
        ['2025-11-12', 'Conseil d’Unité', null, null, null, true, 1],
        ['2025-09-17', 'CU de rentrée', '20:00', '22:30', 'Local du SU', true, 0],
      ],
    );
  });

  test('the next councils are those of the calendar and those the unit staff adds, with their hours and their place, the first one first; one added on a day the calendar has one counts once, in the plannings too', async () => {
    const { page, as } = await withCu({ events: [wholeDay('CU', day(30)), wholeDay('Réunion', day(31)), wholeDay('CU', day(-3))] });
    const add = (fields, who = 'Hathi') => as(who, 'POST', '/api/cu/meetings', { day: day(9), startsAt: '20:00', endsAt: '22:30', place: 'Local du SU', ...fields });
    assert.equal((await add({})).status, 201);
    assert.equal((await add({ day: day(30), startsAt: null, endsAt: null, place: '' })).status, 201);
    assert.deepEqual([(await add({})).status, (await add({})).data.error], [409, 'cu_exists']);
    assert.equal((await add({ day: day(12) }, 'Baloo')).status, 403);
    assert.equal((await add({ day: day(12), startsAt: '25:00' })).data.field, 'startsAt');
    assert.equal((await add({ day: day(12), startsAt: null })).data.field, 'endsAt');
    assert.equal((await add({ day: day(12), endsAt: null })).data.field, 'endsAt');

    const { upcoming, today, meetingsLinked, calendarFailed } = await page();
    assert.deepEqual([today, meetingsLinked, calendarFailed], [TODAY, true, false]);
    assert.deepEqual(
      upcoming.map((c) => [c.day, c.startsAt, c.endsAt, c.place, c.inCalendar, c.added]),
      [
        [day(9), '20:00', '22:30', 'Local du SU', false, true],
        [day(30), null, null, null, true, true],
      ],
    );
    const planned = (await as('Baloo', 'GET', `/api/tasks/meetings?fromDay=${day(0)}&toDay=${day(40)}`)).data.meetings;
    assert.deepEqual(
      planned.map((m) => [m.title, m.fromDay, m.startsAt, m.endsAt, m.forLeaders]),
      [
        ['CU', day(9), '20:00', '22:30', true],
        ['CU', day(30), null, null, false],
        ['Réunion', day(31), null, null, false],
      ],
    );
  });

  test('the unit staff moves a council added to another day, with its hours, its place, its agenda and its reports, or removes it; its reports stay', async () => {
    const { page, as, upload, agenda, drive } = await withCu();
    await as('Hathi', 'POST', '/api/cu/meetings', { day: day(9), startsAt: '20:00', endsAt: '22:30', place: '' });
    await agenda(day(9), 'Camp', false);
    await upload({ day: day(9) });
    const move = (from, body, who = 'Hathi') => as(who, 'PATCH', `/api/cu/meetings/${from}`, body);
    assert.equal((await move(day(9), { day: day(16), startsAt: '19:30', endsAt: '22:00', place: 'Chez Hathi' }, 'Baloo')).status, 403);
    assert.equal((await move(day(9), { day: day(16), startsAt: '19:30', endsAt: '22:00', place: 'Chez Hathi' })).status, 200);
    const shown = async () => (await page('Hathi')).upcoming.map((c) => [c.day, c.startsAt, c.endsAt, c.place, c.added, c.agenda?.[0].insert ?? null, c.documents.length]);
    assert.deepEqual(await shown(), [[day(16), '19:30', '22:00', 'Chez Hathi', true, 'Camp\n', 1]]);
    const movedTo = scoutYear(day(16));
    assert.deepEqual(drive('CU', `${movedTo}-${movedTo + 1}`), [`${day(16)} CU Rapport.pdf`]);
    assert.equal((await move(day(9), { day: day(20) })).status, 404);

    await as('Hathi', 'POST', '/api/cu/meetings', { day: day(23), startsAt: null, endsAt: null, place: '' });
    assert.equal((await move(day(16), { day: day(23), startsAt: null, endsAt: null, place: '' })).data.error, 'cu_exists');

    assert.equal((await as('Baloo', 'DELETE', `/api/cu/meetings/${day(16)}`)).status, 403);
    assert.equal((await as('Hathi', 'DELETE', `/api/cu/meetings/${day(16)}`)).status, 200);
    assert.deepEqual(await shown(), [
      [day(16), null, null, null, false, null, 1],
      [day(23), null, null, null, true, null, 0],
    ]);
  });

  test('the unit staff writes the agenda of a council; the others read it, find its words and are told of it once it is published, never who published it nor a cub', async () => {
    const { page, agenda, search, heard, as } = await withCu({ events: [wholeDay('CU', day(30))] });
    const read = async (who) => (await page(who)).upcoming.map((c) => [c.day, c.agenda?.[0].insert ?? null, c.agendaPublished]);

    assert.equal((await agenda(day(30), 'Budget du camp', false)).status, 200);
    assert.deepEqual(await read('Hathi'), [[day(30), 'Budget du camp\n', false]]);
    assert.deepEqual(await read('Baloo'), [[day(30), null, false]]);
    assert.deepEqual([(await search('camp', 'Hathi')).map((f) => f.agenda), await search('camp', 'Baloo')], [[lines('Budget du camp')], []]);
    assert.deepEqual(await heard('Baloo'), []);
    assert.equal((await agenda(day(30), 'Budget', true, 'Baloo')).status, 403);
    assert.equal((await as('Hathi', 'PATCH', `/api/cu/meetings/${day(30)}/agenda`, { agenda: [{ insert: 'x\n', attributes: { color: 'red' } }], published: false })).data.field, 'agenda');

    await agenda(day(30), 'Budget du camp d’été', true);
    assert.deepEqual(await read('Baloo'), [[day(30), 'Budget du camp d’été\n', true]]);
    assert.deepEqual((await search('ete', 'Baloo')).map((f) => [f.document, f.day, marked(f)]), [[null, day(30), 'Budget du camp d’[été] ']]);
    const told = [`Ordre du jour du CU du ${frDay(day(30))} | Le staff d’unité a publié l’ordre du jour.`];
    assert.deepEqual([await heard('Baloo'), await heard('Kaa'), await heard('Bagheera'), await heard('Hathi'), await heard('Mowgli')], [told, told, told, [], []]);

    // Corrected once published, it is not told again.
    await agenda(day(30), 'Budget du camp d’été, tentes', true);
    assert.deepEqual(await heard('Baloo'), told);

    // Its council put off in the calendar: the agenda follows to the day the unit staff says.
    assert.equal((await as('Hathi', 'PATCH', `/api/cu/meetings/${day(30)}`, { day: day(37) })).status, 200);
    assert.deepEqual(await read('Baloo'), [
      [day(30), null, false],
      [day(37), 'Budget du camp d’été, tentes\n', true],
    ]);

    // The agenda told is still that council's; taken back, it is no longer to read, and published again it is told again.
    assert.deepEqual(await heard('Baloo'), told);
    await agenda(day(37), 'Budget du camp d’été, tentes', false);
    assert.deepEqual(await heard('Baloo'), []);
    await agenda(day(37), 'Budget du camp d’été, tentes', true);
    assert.deepEqual(await heard('Baloo'), [`Ordre du jour du CU du ${frDay(day(37))} | Le staff d’unité a publié l’ordre du jour.`]);

    await agenda(day(37), null, false);
    assert.deepEqual([await read('Baloo'), await search('tentes', 'Hathi'), await heard('Baloo')], [[[day(30), null, false]], [], []]);
  });

  test('the agenda told is no longer to read once its council is over', async () => {
    const { db, heard, agenda } = await withCu({ events: [wholeDay('CU', day(30))] });
    await agenda(day(30), 'Budget', true);
    assert.equal((await heard('Baloo')).length, 1);
    // Time passes.
    db.prepare(`UPDATE cu_meetings SET day = '2020-01-06'`).run();
    assert.deepEqual(await heard('Baloo'), []);
  });

  test('the readers are told of the reports of the scout year under way half an hour after the last one imported, in one notification, never who imported them, until none of them is left; a report deleted meanwhile, or of a year over, is not told', async () => {
    const { upload, heard, as, app, db } = await withCu();
    const { data: mistake } = await upload({ day: TODAY, title: 'Brouillon' });
    const { data: report } = await upload({ day: TODAY });
    const { data: annex } = await upload({ day: TODAY, title: 'Annexe' });
    await upload({ day: '2019-11-12' });
    await as('Hathi', 'DELETE', `/api/cu/documents/${mistake.id}`);
    await app.remind(belgianNow());
    assert.deepEqual(await heard('Baloo'), []);

    db.prepare('UPDATE cu_documents SET imported_at = imported_at - 30 * 60000').run();
    await app.remind(belgianNow());
    const told = [`Rapport du CU du ${frDay(TODAY)} | 2 documents sont dans le module CU.`];
    assert.deepEqual([await heard('Baloo'), await heard('Bagheera'), await heard('Hathi'), await heard('Mowgli')], [told, told, [], []]);
    await app.remind(belgianNow());
    assert.deepEqual(await heard('Baloo'), told);
    await as('Hathi', 'DELETE', `/api/cu/documents/${annex.id}`);
    assert.deepEqual(await heard('Baloo'), told);
    await as('Hathi', 'DELETE', `/api/cu/documents/${report.id}`);
    assert.deepEqual(await heard('Baloo'), []);
  });

  test('without Google’s answer, the councils are those the app holds, and the page says the calendar was not read', async () => {
    const { page, as, google } = await withCu({ events: [wholeDay('CU', day(30))] });
    await as('Hathi', 'POST', '/api/cu/meetings', { day: day(9), startsAt: null, endsAt: null, place: '' });
    google.calendars.delete('reunions');
    const { upcoming, calendarFailed } = await page();
    assert.deepEqual([upcoming.map((c) => c.day), calendarFailed], [[day(9)], true]);
  });
});
