import { addDays, belgianNow, belgianTime, weekdayOf } from './calendar.js';

const PAGE = 'https://arc-en-ciel.be/recoltes/';
const today = () => belgianNow().slice(0, 10);

/**
 * The Saturday of the Opération Arc-en-Ciel of [year] as the association's [page] tells it (« le
 * week-end des 20 et 21 mars », with or without the year), or null when it tells none, or two.
 */
export function saturdayIn(page, year) {
  const text = page.replace(/<[^>]*>/g, ' ').replace(/(?:&nbsp;|\s)+/g, ' ');
  const found = new Set();
  for (const [, first, second, stated] of text.matchAll(/(\d{1,2}) et (\d{1,2}) mars(?: (\d{4}))?/gi)) {
    const saturday = `${year}-03-${first.padStart(2, '0')}`;
    // The page tells last year's weekend too, without its year: the same two days of March are a
    // Saturday and a Sunday in one only of two years that follow each other.
    if ((stated ?? `${year}`) === `${year}` && Number(second) === Number(first) + 1 && weekdayOf(saturday) === 6) found.add(saturday);
  }
  return found.size === 1 ? [...found][0] : null;
}

/** The days of the operation to come or under way: the home page dresses for them. */
export const arcEnCielDaysOf = (db) =>
  db
    .prepare('SELECT saturday FROM arc_en_ciel_weekends WHERE saturday IS NOT NULL ORDER BY year')
    .all()
    .flatMap(({ saturday }) => [saturday, addDays(saturday, 1)])
    .filter((day) => day >= today());

/**
 * Asks the association's page for the weekend of the year's operation: once a day from 20 February
 * to the end of March, in Belgium, until the page tells it.
 */
export function createArcEnCielLookup(db, fetchPage) {
  return async function findArcEnCiel(now = new Date()) {
    const day = belgianTime(now).slice(0, 10);
    const year = Number(day.slice(0, 4));
    if (day < `${year}-02-20` || day > `${year}-03-31`) return;
    const known = db.prepare('SELECT saturday, looked_on FROM arc_en_ciel_weekends WHERE year = ?').get(year);
    if (known?.saturday || known?.looked_on === day) return;
    db.prepare('INSERT INTO arc_en_ciel_weekends (year, looked_on) VALUES (?, ?) ON CONFLICT (year) DO UPDATE SET looked_on = excluded.looked_on').run(year, day);
    const res = await fetchPage(PAGE, { signal: AbortSignal.timeout(10_000) });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const saturday = saturdayIn(await res.text(), year);
    if (saturday) db.prepare('UPDATE arc_en_ciel_weekends SET saturday = ? WHERE year = ?').run(saturday, year);
  };
}
