import { test, after } from 'node:test';
import assert from 'node:assert/strict';
import { startUnit } from './unit.js';
import { addDays, belgianNow, weekdayOf } from '../server/calendar.js';

const servers = [];
after(() => servers.forEach((s) => s.close()));

// Next year's, for its weekend to be to come whenever the tests run.
const YEAR = Number(belgianNow().slice(0, 4)) + 1;
const SATURDAY = addDays(`${YEAR}-03-14`, 6 - weekdayOf(`${YEAR}-03-14`));
const SUNDAY = addDays(SATURDAY, 1);
const dayOf = (day) => Number(day.slice(8));
const at = (monthDay) => new Date(`${YEAR}-${monthDay}T10:00:00Z`);

/** The association's page, with what it says of the weekends in its own words. */
const page = (said) => `<html><body><h2>Opération Arc-en-Ciel</h2><p>Depuis 1954, chaque année, à la mi-mars.</p><p>${said}</p><p>Dans les magasins du 13 au 27 mars ${YEAR}.</p></body></html>`;
const lastYear = `En ${YEAR - 1}, l’Opération s’est organisée le week-end des ${dayOf(SATURDAY) + 1} et ${dayOf(SATURDAY) + 2} mars.`;

async function withSite() {
  const site = { asked: [], answer: () => new Response(page(lastYear)) };
  const s = await startUnit(servers, { arcEnCiel: async (url) => (site.asked.push(url), site.answer()) });
  const weekend = async () => (await s.call('/api/me', { token: s.tokens.Baloo })).data.user.arcEnCielDays.filter((day) => day.startsWith(`${YEAR}-`));
  return { ...s, site, weekend };
}

test('from 20 February to the end of March the association’s site is asked once a day for the weekend of the year’s Opération Arc-en-Ciel, until it tells it: every account then has its two days', async () => {
  const { app, site, weekend } = await withSite();
  await app.findArcEnCiel(at('02-19'));
  assert.deepEqual(site.asked, []);

  // The page still tells last year's weekend alone.
  await app.findArcEnCiel(at('02-20'));
  await app.findArcEnCiel(new Date(`${YEAR}-02-20T20:00:00Z`));
  assert.deepEqual(site.asked, ['https://arc-en-ciel.be/recoltes/']);
  assert.deepEqual(await weekend(), []);

  site.answer = () => new Response(page(`${lastYear} Et en ${YEAR}, l’Opération Arc-en-Ciel se tiendra le week-end&nbsp;des ${dayOf(SATURDAY)} et <strong>${dayOf(SUNDAY)} mars</strong>. Bloquez déjà la date !`));
  await app.findArcEnCiel(at('02-21'));
  assert.equal(site.asked.length, 2);
  assert.deepEqual(await weekend(), [SATURDAY, SUNDAY]);

  await app.findArcEnCiel(at('02-22'));
  assert.equal(site.asked.length, 2);
});

test('the weekend is read with its year after it too, and not when the page tells two weekends of the year', async () => {
  const { app, site, weekend } = await withSite();
  site.answer = () => new Response(page(`Le week-end des ${dayOf(SATURDAY)} et ${dayOf(SUNDAY)} mars ${YEAR}, ou celui des ${dayOf(SATURDAY) + 7} et ${dayOf(SUNDAY) + 7} mars.`));
  await app.findArcEnCiel(at('03-01'));
  assert.deepEqual(await weekend(), []);

  site.answer = () => new Response(page(`Rendez-vous pour la prochaine édition : le week-end des ${dayOf(SATURDAY)} et ${dayOf(SUNDAY)} mars ${YEAR}.`));
  await app.findArcEnCiel(at('03-02'));
  assert.deepEqual(await weekend(), [SATURDAY, SUNDAY]);
});

test('a site that does not answer is asked again the next day, and no more after the end of March', async () => {
  const { app, site, weekend } = await withSite();
  site.answer = () => new Response('', { status: 503 });
  await assert.rejects(app.findArcEnCiel(at('03-30')), /HTTP 503/);
  site.answer = () => Promise.reject(new Error('no network'));
  await assert.rejects(app.findArcEnCiel(at('03-31')), /no network/);
  assert.equal(site.asked.length, 2);

  await app.findArcEnCiel(at('04-01'));
  assert.equal(site.asked.length, 2);
  assert.deepEqual(await weekend(), []);
});

test('the weekend of 2027, which the association had announced, is known without asking: 20 and 21 March', async () => {
  const { db } = await withSite();
  assert.deepEqual({ ...db.prepare('SELECT saturday FROM arc_en_ciel_weekends WHERE year = 2027').get() }, { saturday: '2027-03-20' });
});
