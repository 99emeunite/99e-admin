import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { scoutYearJson, sectionJson } from './admin.js';
import { comptaRights, insertMemberIncomes, isAmount, isDate, readActivityId, readIncomeCategoryId } from './compta.js';
import { DEFAULT_TEMPLATES, duesEmail, showsDuesQr, unknownFields } from './dues-email.js';
import { ADDRESS } from './smtp.js';
import { LED, byPerson, cubTotem, sectionsLed } from './desk.js';

// The unit's amounts, in cents, for a year before any was entered.
const DEFAULT_RATES = { one: 12000, two: 11000, three: 10000, leader: 5000, route: 2500, solidarity: 1000 };
const RATES = ['one', 'two', 'three', 'leader', 'route', 'solidarity'];

/**
 * What a member owes for the year: an animateur and a member of the Route the same, any other animé
 * less the more such animés their family has.
 */
const amountOf = (rates, m, animes) => {
  if (m.leader) return rates.leader;
  if (m.route) return rates.route;
  return [rates.one, rates.two, rates.three][Math.min(animes, 3) - 1];
};

const yearLabel = (year) => `${year.start_year}-${year.start_year + 1}`;

/** « Cotisation 2026-2027 : 2 animés de la famille », as the books and the debtor read it. */
const describe = (year, m, animes) => {
  const label = `Cotisation ${yearLabel(year)}`;
  if (m.leader) return `${label} : animateur`;
  if (m.route) return `${label} : Route`;
  return animes > 1 ? `${label} : ${animes} animés de la famille` : label;
};

/**
 * Whom the e-mail for a member's dues goes to: an animé's parents, and the member themself when they
 * are an animateur or of the Route, or when Desk gives no parent's address.
 */
const recipientsOf = (m, own, parents) => {
  const reachable = parents.filter((c) => c.email && ADDRESS.test(c.email));
  const to = !m.leader && !m.route && reachable.length ? reachable.map((c) => c.email) : own && ADDRESS.test(own) ? [own] : [];
  return [...new Map(to.map((email) => [email.toLowerCase(), email])).values()];
};

export function addDuesRoutes(r, db, mailer) {
  const readId = (ctx, key = 'id') => int(ctx.params[key], 1, Number.MAX_SAFE_INTEGER, key);
  const yearOf = (ctx) => {
    const year = db.prepare('SELECT id, start_year, is_current FROM scout_years WHERE id = ?').get(readId(ctx, 'yearId'));
    if (!year) throw new HttpError(404, 'not_found');
    return year;
  };
  const unitStaff = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitStaff) throw new HttpError(403, 'forbidden');
  };
  // The dues go into the books the unit treasurer keeps.
  const booksOf = (userId) => {
    const kept = sectionsLed(db, userId).find((l) => l.branch === 'staff' && l.treasurer);
    return kept && db.prepare('SELECT id, name, branch, desk_code, desk_name FROM sections WHERE id = ?').get(kept.section_id);
  };

  const ratesOf = (year) => {
    const row = db
      .prepare(
        `SELECT y.start_year, ${RATES.map((k) => `r.${k}`).join(', ')} FROM dues_rates r JOIN scout_years y ON y.id = r.scout_year_id
         WHERE y.start_year <= ? ORDER BY y.start_year DESC LIMIT 1`,
      )
      .get(year.start_year);
    if (!row) return { rates: DEFAULT_RATES, ratesFrom: null };
    const { start_year: from, ...rates } = row;
    return { rates, ratesFrom: from };
  };

  const saveRates = (year, rates) =>
    db
      .prepare(
        `INSERT INTO dues_rates (scout_year_id, ${RATES.join(', ')}, updated_at) VALUES (?, ${RATES.map(() => '?').join(', ')}, ?)
         ON CONFLICT (scout_year_id) DO UPDATE SET ${RATES.map((k) => `${k} = excluded.${k}`).join(', ')}, updated_at = excluded.updated_at`,
      )
      .run(year.id, ...RATES.map((k) => rates[k]), Date.now());

  /** What was paid in solidarity for [year], even by someone who has left the unit since. */
  const solidarityOf = (year) =>
    db
      .prepare(
        `SELECT s.person_id, e.id, e.amount, e.repaid_on FROM dues_solidarity s JOIN entries e ON e.id = s.entry_id
         JOIN activities a ON a.id = e.activity_id WHERE a.scout_year_id = ? AND e.repaid_on IS NOT NULL ORDER BY e.id`,
      )
      .all(year.id);

  /** Every member of the unit by family, a member alone as a family of their own, with what they owe for [year] and the dues they have. */
  const familiesOf = (year, rates) => {
    const dues = Map.groupBy(
      db
        .prepare(
          `SELECT d.person_id, e.id, e.amount, e.repaid_on FROM dues d JOIN entries e ON e.id = d.entry_id
           JOIN activities a ON a.id = e.activity_id WHERE a.scout_year_id = ? ORDER BY e.id`,
        )
        .all(year.id),
      (d) => d.person_id,
    );
    const held = Map.groupBy(
      db.prepare('SELECT m.person_id, m.function, s.branch FROM memberships m JOIN sections s ON s.id = m.section_id').all(),
      (m) => m.person_id,
    );
    const parents = Map.groupBy(
      db.prepare("SELECT person_id, email FROM contacts WHERE kind IN ('Père', 'Mère') ORDER BY id").all(),
      (c) => c.person_id,
    );
    const emailed = Object.fromEntries(
      Object.keys(DEFAULT_TEMPLATES).map((kind) => [
        kind,
        new Map(
          db
            .prepare(
              `SELECT d.person_id, MAX(e.sent_at) AS sent_at FROM dues_emails d JOIN emails e ON e.id = d.email_id
               WHERE d.scout_year_id = ? AND e.kind = ? GROUP BY d.person_id`,
            )
            .all(year.id, kind)
            .map((d) => [d.person_id, d.sent_at]),
        ),
      ]),
    );
    const solidarity = Map.groupBy(solidarityOf(year), (e) => e.person_id);
    const own = new Map(
      db.prepare('SELECT person_id, amount FROM dues_amounts WHERE scout_year_id = ?').all(year.id).map((a) => [a.person_id, a.amount]),
    );
    const members = db
      .prepare(
        `SELECT p.id, p.first_name, p.last_name, p.totem, p.cub_totem, p.email, p.family, json_group_array(DISTINCT s.name) AS sections,
                -- The unit's Route is Desk's « Clan Iama »; its members' functions there, « Iama local » or
                -- « Animateur », are not « Scout », though they lead nobody.
                MAX(m.function <> ? AND s.branch NOT IN ('route', 'iama')) AS leader,
                MAX(s.branch IN ('route', 'iama')) AS route
         FROM people p JOIN memberships m ON m.person_id = p.id JOIN sections s ON s.id = m.section_id GROUP BY p.id`,
      )
      .all(LED)
      .map((p) => ({
        family: p.family,
        email: p.email,
        id: p.id,
        firstName: p.first_name,
        lastName: p.last_name,
        totem: p.totem,
        cubTotem: cubTotem(held.get(p.id), p.cub_totem)?.name ?? null,
        sections: JSON.parse(p.sections),
        leader: p.leader === 1,
        route: p.leader === 0 && p.route === 1,
        dues: (dues.get(p.id) ?? []).map((d) => ({ entryId: d.id, amount: d.amount, repaidOn: d.repaid_on })),
        solidarity: (solidarity.get(p.id) ?? []).map((e) => ({ entryId: e.id, amount: e.amount, paidOn: e.repaid_on })),
      }))
      .sort(byPerson);
    return [...Map.groupBy(members, (m) => m.family ?? m.id).values()].map((family) => {
      const animes = family.filter((m) => !m.leader && !m.route).length;
      return {
        key: family[0].family,
        animes,
        members: family.map(({ family: _, email, ...m }) => ({
          ...m,
          amount: amountOf(rates, m, animes),
          ownAmount: own.get(m.id) ?? null,
          emailTo: recipientsOf(m, email, parents.get(m.id) ?? []),
          emailedAt: emailed.dues.get(m.id) ?? null,
          remindedAt: emailed.dues_reminder.get(m.id) ?? null,
        })),
      };
    });
  };

  const dues = (ctx, year) => {
    const { rates, ratesFrom } = ratesOf(year);
    const { unitTreasurer } = comptaRights(db, ctx.user.id);
    const books = unitTreasurer && booksOf(ctx.user.id);
    return {
      year: scoutYearJson(year),
      rates,
      ratesFrom,
      canEdit: unitTreasurer,
      mail: mailer.setup !== null,
      books: books ? sectionJson(books) : null,
      activities: books
        ? db
            .prepare(
              `SELECT a.id, a.name FROM activities a JOIN activity_sections s ON s.activity_id = a.id
               WHERE s.section_id = ? AND a.scout_year_id = ? AND s.closed = 0 ORDER BY a.name COLLATE NOCASE, a.id`,
            )
            .all(books.id, year.id)
        : [],
      categories: db.prepare(`SELECT id, kind, name FROM categories WHERE kind = 'income' ORDER BY name, id`).all(),
      families: familiesOf(year, rates),
      solidarityPaid: solidarityOf(year).reduce((sum, e) => sum + e.amount, 0),
    };
  };

  r.add('GET', '/api/dues', (ctx) => {
    const rights = comptaRights(db, ctx.user.id);
    return {
      years: db.prepare('SELECT id, start_year, is_current FROM scout_years ORDER BY start_year DESC').all().map(scoutYearJson),
      unitStaff: rights.unitStaff,
      linked: !!db.prepare('SELECT 1 FROM people WHERE user_id = ?').get(ctx.user.id),
    };
  });

  const unitTreasurer = (ctx) => {
    if (!comptaRights(db, ctx.user.id).unitTreasurer) throw new HttpError(403, 'forbidden');
  };

  r.add('GET', '/api/dues/years/:yearId', (ctx) => {
    unitStaff(ctx);
    return dues(ctx, yearOf(ctx));
  });

  r.add('PATCH', '/api/dues/years/:yearId/rates', (ctx) => {
    unitTreasurer(ctx);
    const year = yearOf(ctx);
    const rates = Object.fromEntries(RATES.map((k) => [k, ctx.body?.[k]]));
    for (const k of RATES) if (!isAmount(rates[k])) throw new HttpError(400, 'invalid', { field: k });
    saveRates(year, rates);
    return dues(ctx, year);
  });

  // An income for each member chosen who has no due for the year yet, of their own amount or else the
  // one the rule gives, unless they owe nothing; the year keeps the amounts it was generated with.
  r.add('POST', '/api/dues/years/:yearId/generate', (ctx) => {
    unitTreasurer(ctx);
    const year = yearOf(ctx);
    const books = booksOf(ctx.user.id);
    const { date, activityId, categoryId, personIds } = ctx.body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    readActivityId(db, activityId, books.id);
    if (!db.prepare('SELECT 1 FROM activities WHERE id = ? AND scout_year_id = ?').get(activityId, year.id)) {
      throw new HttpError(400, 'invalid', { field: 'activityId' });
    }
    readIncomeCategoryId(db, categoryId);
    const { rates, ratesFrom } = ratesOf(year);
    const due = new Map(
      familiesOf(year, rates).flatMap((f) =>
        f.members
          .filter((m) => !m.dues.length && m.ownAmount !== 0)
          .map((m) => [m.id, { amount: m.ownAmount ?? m.amount, description: describe(year, m, f.animes) }]),
      ),
    );
    const chosen =
      Array.isArray(personIds) && personIds.length > 0 && new Set(personIds).size === personIds.length && personIds.every((id) => due.has(id));
    if (!chosen) throw new HttpError(400, 'invalid', { field: 'personIds' });
    const account = db.prepare('SELECT id FROM bank_accounts WHERE section_id = ? AND is_default').get(books.id);
    tx(db, () => {
      if (ratesFrom !== year.start_year) saveRates(year, rates);
      const incomes = personIds.map((personId) => {
        const { amount, description } = due.get(personId);
        return {
          personId,
          date,
          amount,
          activityId,
          categories: [{ categoryId, amount }],
          description,
          repaidOn: null,
          bankAccountId: account?.id ?? null,
        };
      });
      const record = db.prepare('INSERT INTO dues (entry_id, person_id) VALUES (?, ?)');
      insertMemberIncomes(db, books.id, incomes).forEach((entryId, i) => record.run(entryId, personIds[i]));
    });
    return { status: 201, body: dues(ctx, year) };
  });

  const memberOf = (ctx, year, rates) => {
    const personId = readId(ctx, 'personId');
    const member = familiesOf(year, rates)
      .flatMap((f) => f.members)
      .find((m) => m.id === personId);
    if (!member) throw new HttpError(404, 'not_found');
    return member;
  };

  // What one member owes for the year, whatever the rule gives; the rule's amount is the way back to
  // it. The income already generated follows until it is paid, and goes when nothing is owed any more.
  r.add('PATCH', '/api/dues/years/:yearId/members/:personId/amount', (ctx) => {
    unitTreasurer(ctx);
    const year = yearOf(ctx);
    const member = memberOf(ctx, year, ratesOf(year).rates);
    const { amount } = ctx.body ?? {};
    if (amount !== 0 && !isAmount(amount)) throw new HttpError(400, 'invalid', { field: 'amount' });
    const unpaid = member.dues.find((d) => d.repaidOn === null);
    if (member.dues.length && !unpaid) throw new HttpError(409, 'dues_paid');
    if (unpaid) {
      const due = db.prepare('SELECT section_id, activity_id FROM entries WHERE id = ?').get(unpaid.entryId);
      readActivityId(db, due.activity_id, due.section_id);
      // The treasurer split it in the Compta: how to split another amount is theirs to say.
      const { n } = db.prepare('SELECT COUNT(*) AS n FROM entry_categories WHERE entry_id = ?').get(unpaid.entryId);
      if (n > 1 && amount > 0) throw new HttpError(409, 'dues_split');
    }
    tx(db, () => {
      if (amount === member.amount) {
        db.prepare('DELETE FROM dues_amounts WHERE scout_year_id = ? AND person_id = ?').run(year.id, member.id);
      } else {
        db.prepare(
          `INSERT INTO dues_amounts (scout_year_id, person_id, amount) VALUES (?, ?, ?)
           ON CONFLICT (scout_year_id, person_id) DO UPDATE SET amount = excluded.amount`,
        ).run(year.id, member.id, amount);
      }
      if (unpaid && amount === 0) {
        db.prepare('DELETE FROM entries WHERE id = ?').run(unpaid.entryId);
      } else if (unpaid) {
        db.prepare('UPDATE entries SET amount = ? WHERE id = ?').run(amount, unpaid.entryId);
        db.prepare('UPDATE entry_categories SET amount = ? WHERE entry_id = ?').run(amount, unpaid.entryId);
      }
    });
    return dues(ctx, year);
  });

  // A solidarity amount received from a member: an income already paid, in the activity, the
  // category and the bank account of their dues.
  r.add('POST', '/api/dues/years/:yearId/members/:personId/solidarity', (ctx) => {
    unitTreasurer(ctx);
    const year = yearOf(ctx);
    const member = memberOf(ctx, year, ratesOf(year).rates);
    const { date, amount } = ctx.body ?? {};
    if (!isDate(date)) throw new HttpError(400, 'invalid', { field: 'date' });
    if (!isAmount(amount)) throw new HttpError(400, 'invalid', { field: 'amount' });
    if (!member.dues.length) throw new HttpError(409, 'dues_not_generated');
    const due = db.prepare('SELECT id, section_id, activity_id, bank_account_id FROM entries WHERE id = ?').get(member.dues[0].entryId);
    readActivityId(db, due.activity_id, due.section_id);
    const { category_id: categoryId } = db.prepare('SELECT category_id FROM entry_categories WHERE entry_id = ? ORDER BY rowid').get(due.id);
    tx(db, () => {
      const [entryId] = insertMemberIncomes(db, due.section_id, [
        {
          personId: member.id,
          date,
          amount,
          activityId: due.activity_id,
          categories: [{ categoryId, amount }],
          description: `Solidarité ${yearLabel(year)}`,
          repaidOn: date,
          bankAccountId: due.bank_account_id,
        },
      ]);
      db.prepare('INSERT INTO dues_solidarity (entry_id, person_id) VALUES (?, ?)').run(entryId, member.id);
    });
    return { status: 201, body: dues(ctx, year) };
  });

  const readKind = (ctx) => {
    if (!Object.hasOwn(DEFAULT_TEMPLATES, ctx.params.kind)) throw new HttpError(404, 'not_found');
    return ctx.params.kind;
  };
  const template = (kind) => db.prepare('SELECT subject, body FROM dues_templates WHERE kind = ?').get(kind) ?? DEFAULT_TEMPLATES[kind];
  const templateJson = (kind) => ({ ...template(kind), default: DEFAULT_TEMPLATES[kind] });

  r.add('GET', '/api/dues/templates/:kind', (ctx) => {
    unitTreasurer(ctx);
    return templateJson(readKind(ctx));
  });

  r.add('PATCH', '/api/dues/templates/:kind', (ctx) => {
    unitTreasurer(ctx);
    const kind = readKind(ctx);
    // An accent typed on some keyboards is a character of its own, which no field's name has.
    const read = (field, max) => str(ctx.body?.[field], { min: 1, max, field }).normalize('NFC').replace(/\r\n?/g, '\n');
    const written = { subject: read('subject', 200), body: read('body', 20_000) };
    const fields = unknownFields(written);
    if (fields.length) throw new HttpError(400, 'dues_template_fields', { fields });
    if (!showsDuesQr(written)) throw new HttpError(400, 'dues_template_qr');
    db.prepare(
      `INSERT INTO dues_templates (kind, subject, body, updated_at) VALUES (?, ?, ?, ?)
       ON CONFLICT (kind) DO UPDATE SET subject = excluded.subject, body = excluded.body, updated_at = excluded.updated_at`,
    ).run(kind, written.subject, written.body, Date.now());
    return templateJson(kind);
  });

  // The e-mail for a member's dues: those generated and not paid yet, so that what they pay settles
  // incomes of the books.
  const emailOf = (ctx) => {
    unitTreasurer(ctx);
    const kind = readKind(ctx);
    const year = yearOf(ctx);
    const { rates } = ratesOf(year);
    const member = memberOf(ctx, year, rates);
    const amount = member.dues.filter((d) => d.repaidOn === null).reduce((sum, d) => sum + d.amount, 0);
    if (!amount) throw new HttpError(409, 'dues_nothing_due');
    const account = db.prepare('SELECT holder, iban FROM bank_accounts WHERE section_id = ? AND is_default AND holder IS NOT NULL').get(booksOf(ctx.user.id).id);
    if (!account) throw new HttpError(409, 'dues_no_account');
    return {
      kind,
      year,
      member,
      email: duesEmail(template(kind), { member, year: yearLabel(year), amount, solidarity: rates.solidarity, account, treasurer: ctx.user.name }),
    };
  };
  const EMAIL = '/api/dues/years/:yearId/members/:personId/emails/:kind';
  r.add('GET', EMAIL, (ctx) => {
    const { member, email } = emailOf(ctx);
    // The QR codes as their texts: the application draws them.
    return { to: member.emailTo, subject: email.subject, text: email.text, qrs: email.qrs };
  });
  r.add('POST', EMAIL, async (ctx) => {
    const { kind, year, member, email } = emailOf(ctx);
    if (!member.emailTo.length) throw new HttpError(409, 'dues_no_address');
    const { subject, text, html, images } = email;
    const sent = await mailer.send({
      kind,
      to: member.emailTo,
      replyTo: { name: ctx.user.name, address: ctx.user.email },
      subject,
      text,
      html,
      images,
      sentBy: ctx.user.id,
    });
    db.prepare('INSERT INTO dues_emails (email_id, scout_year_id, person_id) VALUES (?, ?, ?)').run(sent.id, year.id, member.id);
    return { status: 201, body: { to: sent.to, sentAt: sent.sentAt } };
  });
}
