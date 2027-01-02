import { DatabaseSync } from 'node:sqlite';
import fs from 'node:fs';
import path from 'node:path';

// One entry per schema version, never edited once deployed: a change is a new entry.
const MIGRATIONS = [
  // v1. An account created through Google has password_hash = ''.
  `
  CREATE TABLE users (
    id INTEGER PRIMARY KEY,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    name TEXT NOT NULL,
    password_hash TEXT NOT NULL,
    is_admin INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
  );
  CREATE TABLE sessions (
    token_hash TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL
  );
  CREATE INDEX sessions_user ON sessions(user_id);
  CREATE TABLE invites (
    code TEXT PRIMARY KEY,
    created_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    used_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    used_at INTEGER
  );
  CREATE TABLE google_identities (
    sub TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    linked_at INTEGER NOT NULL
  );
  `,
  // v2. The branch keys are those of BRANCHES (admin.js).
  `
  CREATE TABLE sections (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    branch TEXT NOT NULL CHECK (branch IN ('baladins', 'louveteaux', 'eclaireurs', 'pionniers', 'route', 'staff')),
    created_at INTEGER NOT NULL
  );
  `,
  // v3. The members from Desk, and the Iama branch that Desk has. sections is rebuilt for its CHECK;
  // desk_code is Desk's own code for the section (its « Section » column), or the unit's code for
  // the unit staff, whom Desk lists without a section.
  `
  CREATE TABLE sections_v3 (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    branch TEXT NOT NULL CHECK (branch IN ('baladins', 'louveteaux', 'eclaireurs', 'pionniers', 'route', 'iama', 'staff')),
    desk_code TEXT UNIQUE,
    created_at INTEGER NOT NULL
  );
  INSERT INTO sections_v3 (id, name, branch, created_at) SELECT id, name, branch, created_at FROM sections;
  DROP TABLE sections;
  ALTER TABLE sections_v3 RENAME TO sections;
  CREATE TABLE people (
    id INTEGER PRIMARY KEY,
    desk_id TEXT NOT NULL UNIQUE,
    last_name TEXT NOT NULL,
    first_name TEXT NOT NULL,
    gender TEXT,
    birth_date TEXT,
    email TEXT,
    phone TEXT,
    mobile TEXT,
    street TEXT,
    number TEXT,
    box TEXT,
    postal_code TEXT,
    city TEXT,
    totem TEXT,
    user_id INTEGER UNIQUE REFERENCES users(id) ON DELETE SET NULL
  );
  CREATE TABLE memberships (
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    function TEXT NOT NULL,
    PRIMARY KEY (person_id, section_id, function)
  );
  CREATE INDEX memberships_section ON memberships(section_id);
  CREATE TABLE desk_imports (
    id INTEGER PRIMARY KEY,
    imported_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    imported_at INTEGER NOT NULL,
    people INTEGER NOT NULL
  );
  `,
  // v4. Desk's own name for the section (its « SECTION » column), read again at each import: the
  // section's name here is the administrators'. Before, an imported section was named as in Desk;
  // the unit staff has no name in Desk.
  `
  ALTER TABLE sections ADD COLUMN desk_name TEXT;
  UPDATE sections SET desk_name = name WHERE desk_code IS NOT NULL AND branch <> 'staff';
  `,
  // Entered here: Desk has no column for it, so an import leaves it as it is.
  `
  ALTER TABLE people ADD COLUMN cub_totem TEXT;
  `,
  // v6. The Compta. A treasurer is an animateur of the section, designated by an administrator; an
  // import that no longer lists them leading it removes the designation (desk.js).
  `
  CREATE TABLE treasurers (
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    PRIMARY KEY (person_id, section_id)
  );
  CREATE TABLE bank_accounts (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    iban TEXT NOT NULL UNIQUE,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX bank_accounts_section ON bank_accounts(section_id);
  `,
  // v7. A scout year runs from one September to the next: 2026 is 2026-2027.
  `
  CREATE TABLE scout_years (
    id INTEGER PRIMARY KEY,
    start_year INTEGER NOT NULL UNIQUE,
    created_at INTEGER NOT NULL
  );
  `,
  // v8. An activity belongs to one scout year and to the sections it is listed in: a section's own
  // has one, a common one (entered by the unit staff's treasurers) those they chose. A year with
  // activities is not deleted (admin.js); a section's are deleted with it.
  `
  CREATE TABLE activities (
    id INTEGER PRIMARY KEY,
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id),
    name TEXT NOT NULL,
    common INTEGER NOT NULL,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX activities_year ON activities(scout_year_id);
  CREATE TABLE activity_sections (
    activity_id INTEGER NOT NULL REFERENCES activities(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    PRIMARY KEY (activity_id, section_id)
  );
  CREATE INDEX activity_sections_section ON activity_sections(section_id);
  `,
  // v9. Desk's « Délégué » and « Suppléant délégué » are roles some animateurs hold, listed by Desk in
  // the unit staff's lines but no place in it: out of the memberships, with Desk's own words for them.
  // Matched as isDelegate does (desk.js); LIKE knows no accents.
  `
  CREATE TABLE delegates (
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    function TEXT NOT NULL,
    PRIMARY KEY (person_id, function)
  );
  INSERT INTO delegates (person_id, function) SELECT DISTINCT person_id, function FROM memberships WHERE function LIKE '%d_l_gu%';
  DELETE FROM memberships WHERE function LIKE '%d_l_gu%';
  `,
  // v10. An invite may be for an animateur: the account it opens is linked to them (app.js). It goes
  // with them when an import no longer lists them.
  `
  ALTER TABLE invites ADD COLUMN person_id INTEGER REFERENCES people(id) ON DELETE CASCADE;
  `,
  // v11. The unit's categories of expenses and of income, kept by the unit staff's treasurers for
  // every section and every scout year. A name may be in both lists.
  `
  CREATE TABLE categories (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
    name TEXT NOT NULL COLLATE NOCASE,
    created_at INTEGER NOT NULL,
    UNIQUE (kind, name)
  );
  `,
  // v12. A section's expenses and income, each for one of its activities. Amounts in cents; dates as
  // 2026-09-14. An entry is split among its categories (category_id null: « Autre », none of them),
  // their amounts adding up to its own. An activity or category an entry has is not deleted
  // (compta.js), nor a section with entries (admin.js).
  `
  CREATE TABLE entries (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id),
    activity_id INTEGER NOT NULL REFERENCES activities(id),
    kind TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
    date TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount > 0),
    description TEXT NOT NULL,
    debtor TEXT,
    repaid_on TEXT,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX entries_section ON entries(section_id);
  CREATE INDEX entries_activity ON entries(activity_id);
  CREATE TABLE entry_categories (
    entry_id INTEGER NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
    category_id INTEGER REFERENCES categories(id),
    amount INTEGER NOT NULL CHECK (amount > 0)
  );
  CREATE INDEX entry_categories_entry ON entry_categories(entry_id);
  CREATE INDEX entry_categories_category ON entry_categories(category_id);
  `,
  // v13. A section has one default bank account, its first until another is chosen. An entry was paid,
  // or received, in cash (bank_account_id null) or through one of its section's accounts; those
  // entered before in cash. An expense's creditor advanced it in the section's stead and is repaid:
  // one of the unit's members or someone from outside, kept with an e-mail address and an IBAN to
  // repay them by. The « débiteur » of an expense, until now a name, becomes a creditor of that name;
  // an income has none, so its « débiteur » goes into its description.
  `
  ALTER TABLE bank_accounts ADD COLUMN is_default INTEGER NOT NULL DEFAULT 0;
  UPDATE bank_accounts SET is_default = 1 WHERE id IN (SELECT MIN(id) FROM bank_accounts GROUP BY section_id);
  CREATE UNIQUE INDEX bank_accounts_default ON bank_accounts(section_id) WHERE is_default;
  CREATE TABLE creditors (
    id INTEGER PRIMARY KEY,
    person_id INTEGER UNIQUE REFERENCES people(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    email TEXT,
    iban TEXT,
    created_at INTEGER NOT NULL
  );
  ALTER TABLE entries ADD COLUMN creditor_id INTEGER REFERENCES creditors(id);
  ALTER TABLE entries ADD COLUMN bank_account_id INTEGER REFERENCES bank_accounts(id);
  CREATE INDEX entries_creditor ON entries(creditor_id);
  CREATE INDEX entries_bank_account ON entries(bank_account_id);
  INSERT INTO creditors (name, created_at)
    SELECT DISTINCT debtor, CAST(strftime('%s', 'now') AS INTEGER) * 1000 FROM entries WHERE debtor IS NOT NULL AND kind = 'expense';
  UPDATE entries SET creditor_id = (SELECT MIN(c.id) FROM creditors c WHERE c.name = entries.debtor)
    WHERE debtor IS NOT NULL AND kind = 'expense';
  UPDATE entries SET description = description || ' (débiteur : ' || debtor || ')', repaid_on = NULL
    WHERE debtor IS NOT NULL AND kind = 'income';
  ALTER TABLE entries DROP COLUMN debtor;
  `,
  // v14. A creditor of an expense and a debtor of an income are kept alike, as the entry's
  // counterparty. The index entries_creditor keeps its name: a DROP would run this migration without
  // foreign keys, and the renaming would then leave entries' reference to the old table.
  `
  ALTER TABLE creditors RENAME TO counterparties;
  ALTER TABLE entries RENAME COLUMN creditor_id TO counterparty_id;
  `,
  // v15. Creditors and debtors are two lists, a member once in each: a counterparty is of an expense
  // or of an income. One that only incomes have is a debtor, any other a creditor; one that both
  // have stays a creditor, and a copy of it after every other one becomes its incomes' debtor.
  `
  CREATE TABLE counterparties_v15 (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
    person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    email TEXT,
    iban TEXT,
    created_at INTEGER NOT NULL,
    UNIQUE (kind, person_id)
  );
  INSERT INTO counterparties_v15 (id, kind, person_id, name, email, iban, created_at)
    SELECT id,
      CASE WHEN EXISTS (SELECT 1 FROM entries e WHERE e.counterparty_id = c.id AND e.kind = 'income')
        AND NOT EXISTS (SELECT 1 FROM entries e WHERE e.counterparty_id = c.id AND e.kind = 'expense')
        THEN 'income' ELSE 'expense' END,
      person_id, name, email, iban, created_at
    FROM counterparties c;
  INSERT INTO counterparties_v15 (id, kind, person_id, name, email, iban, created_at)
    SELECT c.id + (SELECT MAX(id) FROM counterparties), 'income', person_id, name, email, iban, created_at
    FROM counterparties_v15 c
    WHERE c.kind = 'expense' AND EXISTS (SELECT 1 FROM entries e WHERE e.counterparty_id = c.id AND e.kind = 'income');
  UPDATE entries SET counterparty_id = counterparty_id + (SELECT MAX(id) FROM counterparties)
    WHERE kind = 'income' AND counterparty_id IN (SELECT id FROM counterparties_v15 WHERE kind = 'expense');
  DROP TABLE counterparties;
  ALTER TABLE counterparties_v15 RENAME TO counterparties;
  `,
  // v16. A section moves money between its cash (account null) and its bank accounts: a deposit, a
  // withdrawal or a transfer from one account to another. It is in the scout year its date falls in.
  // An account or a section with transfers is not deleted (compta.js, admin.js).
  `
  CREATE TABLE transfers (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id),
    date TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount > 0),
    from_account_id INTEGER REFERENCES bank_accounts(id),
    to_account_id INTEGER REFERENCES bank_accounts(id),
    description TEXT,
    created_at INTEGER NOT NULL,
    CHECK (from_account_id IS NOT to_account_id)
  );
  CREATE INDEX transfers_section_date ON transfers(section_id, date);
  CREATE INDEX transfers_from_account ON transfers(from_account_id);
  CREATE INDEX transfers_to_account ON transfers(to_account_id);
  `,
  // v17. The incomes charged at once to members of a section share the id of the first of them,
  // for the books to show them together; null for any other entry.
  `
  ALTER TABLE entries ADD COLUMN batch_id INTEGER;
  `,
  // v18. What a section's cash and each of its accounts held before its first operation recorded, in
  // cents, below zero for an overdraft; the unit staff's treasurers keep them (compta.js).
  `
  ALTER TABLE bank_accounts ADD COLUMN opening_balance INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE sections ADD COLUMN opening_cash INTEGER NOT NULL DEFAULT 0;
  `,
  // v19. The Google Drive an administrator linked, one at most, where the receipts go: the account's
  // lasting grant (drive.file: the files this app made there, nothing else) and the folder made in it.
  `
  CREATE TABLE drive (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    email TEXT NOT NULL,
    refresh_token TEXT NOT NULL,
    folder_id TEXT NOT NULL,
    linked_at INTEGER NOT NULL
  );
  `,
  // v20. A section's receipts: the photo is a file of the linked Drive; the name of the place, the
  // date and the amount (in cents) are null until entered. A section with receipts is not deleted
  // (admin.js), nor another account's Drive linked while there are some (drive.js).
  `
  CREATE TABLE receipts (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id),
    name TEXT,
    date TEXT,
    amount INTEGER CHECK (amount > 0),
    drive_file_id TEXT NOT NULL,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX receipts_section ON receipts(section_id);
  `,
  // v21. A receipt proves expenses of its section, one or several (shared between activities), and
  // an expense may have several receipts.
  `
  CREATE TABLE entry_receipts (
    entry_id INTEGER NOT NULL REFERENCES entries(id) ON DELETE CASCADE,
    receipt_id INTEGER NOT NULL REFERENCES receipts(id) ON DELETE CASCADE,
    PRIMARY KEY (entry_id, receipt_id)
  );
  CREATE INDEX entry_receipts_receipt ON entry_receipts(receipt_id);
  `,
  // v22. What the treasurer's device read on a receipt's photo waits for them to check it:
  // other_amounts are those the receipt may be of instead, as a JSON list of cents.
  `
  ALTER TABLE receipts ADD COLUMN to_review INTEGER NOT NULL DEFAULT 0 CHECK (to_review IN (0, 1));
  ALTER TABLE receipts ADD COLUMN other_amounts TEXT NOT NULL DEFAULT '[]';
  `,
  // v23. A receipt is a photo or, an invoice received by e-mail, a PDF.
  `
  ALTER TABLE receipts ADD COLUMN media_type TEXT NOT NULL DEFAULT 'image/jpeg' CHECK (media_type IN ('image/jpeg', 'application/pdf'));
  `,
  // v24. The contacts Desk lists for a member beside the member themself, each import's anew:
  // kind is Desk's word for one (« Père », « Mère », « Autre »).
  `
  CREATE TABLE contacts (
    id INTEGER PRIMARY KEY,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    last_name TEXT,
    first_name TEXT,
    email TEXT,
    phone TEXT,
    mobile TEXT
  );
  CREATE INDEX contacts_person ON contacts(person_id);
  `,
  // v25. The members of one family, as each import works them out from what they share, hold the
  // same value: the Desk number of one of them. A member alone has none, as everyone until the
  // next import.
  `
  ALTER TABLE people ADD COLUMN family TEXT;
  `,
  // v26. The folder of the Drive the receipts go in may be one an administrator chose: its name, as
  // the Drive gave it then. Those linked before take prod's name: qa's shows its own once chosen,
  // or once the account is linked again.
  `
  ALTER TABLE drive ADD COLUMN folder_name TEXT NOT NULL DEFAULT '99e Admin';
  `,
  // v27. The name of a bank account's holder, which a bank checks the IBAN of a transfer against:
  // a payment QR code gives it. Null for the accounts recorded before, until a treasurer enters it.
  `
  ALTER TABLE bank_accounts ADD COLUMN holder TEXT;
  `,
  // v28. The Ventes. A section's animateurs list the articles it sells, and sell them: a sale's
  // lines keep the name and the price (in cents) of each article as they were, an article deleted
  // or changed since. A sale waits to be paid, by a transfer to the bank account its QR code gave
  // or, its account then null, in cash; paid, it waits for a treasurer to make it an income of the
  // section, entry_id, which goes back to null with the entry. A section or an account with sales
  // is not deleted (admin.js, compta.js).
  `
  CREATE TABLE articles (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    name TEXT NOT NULL COLLATE NOCASE,
    price INTEGER NOT NULL CHECK (price > 0),
    created_at INTEGER NOT NULL,
    UNIQUE (section_id, name)
  );
  CREATE TABLE sales (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id),
    date TEXT NOT NULL,
    bank_account_id INTEGER REFERENCES bank_accounts(id),
    paid INTEGER NOT NULL DEFAULT 0 CHECK (paid IN (0, 1)),
    sold_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    entry_id INTEGER UNIQUE REFERENCES entries(id) ON DELETE SET NULL,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX sales_section ON sales(section_id);
  CREATE INDEX sales_bank_account ON sales(bank_account_id);
  CREATE TABLE sale_lines (
    sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    article_id INTEGER REFERENCES articles(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    price INTEGER NOT NULL CHECK (price > 0),
    quantity INTEGER NOT NULL CHECK (quantity > 0)
  );
  CREATE INDEX sale_lines_sale ON sale_lines(sale_id);
  CREATE INDEX sale_lines_article ON sale_lines(article_id);
  `,
  // v29. A treasurer closes an activity once its books are done: no entry of it is entered, changed
  // or deleted any more, but for the day its debtors and creditors are repaid (compta.js).
  `
  ALTER TABLE activities ADD COLUMN closed INTEGER NOT NULL DEFAULT 0 CHECK (closed IN (0, 1));
  `,
  // v30. A common activity is only the same activity entered in each of its sections at once: each
  // section's treasurer closes it in their section, the others' staying open. One closed before is
  // closed in each of its sections.
  `
  ALTER TABLE activity_sections ADD COLUMN closed INTEGER NOT NULL DEFAULT 0 CHECK (closed IN (0, 1));
  UPDATE activity_sections SET closed = 1 WHERE activity_id IN (SELECT id FROM activities WHERE closed = 1);
  ALTER TABLE activities DROP COLUMN closed;
  `,
  // v31. One scout year is the current one, which administrators choose (admin.js): until now the
  // one today falls in, else the latest before it, else the first.
  `
  ALTER TABLE scout_years ADD COLUMN is_current INTEGER NOT NULL DEFAULT 0 CHECK (is_current IN (0, 1));
  CREATE UNIQUE INDEX scout_years_current ON scout_years(is_current) WHERE is_current;
  WITH today(start_year) AS (SELECT CAST(strftime('%Y', 'now') AS INTEGER) - (strftime('%m', 'now') < '09'))
  UPDATE scout_years SET is_current = 1 WHERE id = (
    SELECT y.id FROM scout_years y, today t ORDER BY y.start_year <= t.start_year DESC, ABS(y.start_year - t.start_year) LIMIT 1
  );
  `,
  // v32. The income a sale became is its lines': a line has an id, and entry_id goes from the sale to
  // each of its lines, null again with the entry.
  `
  CREATE TABLE sale_lines_v31 (
    id INTEGER PRIMARY KEY,
    sale_id INTEGER NOT NULL REFERENCES sales(id) ON DELETE CASCADE,
    article_id INTEGER REFERENCES articles(id) ON DELETE SET NULL,
    name TEXT NOT NULL,
    price INTEGER NOT NULL CHECK (price > 0),
    quantity INTEGER NOT NULL CHECK (quantity > 0),
    entry_id INTEGER REFERENCES entries(id) ON DELETE SET NULL
  );
  INSERT INTO sale_lines_v31 (sale_id, article_id, name, price, quantity, entry_id)
    SELECT l.sale_id, l.article_id, l.name, l.price, l.quantity, s.entry_id FROM sale_lines l JOIN sales s ON s.id = l.sale_id ORDER BY l.rowid;
  DROP TABLE sale_lines;
  ALTER TABLE sale_lines_v31 RENAME TO sale_lines;
  CREATE INDEX sale_lines_sale ON sale_lines(sale_id);
  CREATE INDEX sale_lines_article ON sale_lines(article_id);
  CREATE INDEX sale_lines_entry ON sale_lines(entry_id);
  CREATE TABLE sales_v31 (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id),
    date TEXT NOT NULL,
    bank_account_id INTEGER REFERENCES bank_accounts(id),
    paid INTEGER NOT NULL DEFAULT 0 CHECK (paid IN (0, 1)),
    sold_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    created_at INTEGER NOT NULL
  );
  INSERT INTO sales_v31 (id, section_id, date, bank_account_id, paid, sold_by, created_at)
    SELECT id, section_id, date, bank_account_id, paid, sold_by, created_at FROM sales;
  DROP TABLE sales;
  ALTER TABLE sales_v31 RENAME TO sales;
  CREATE INDEX sales_section ON sales(section_id);
  CREATE INDEX sales_bank_account ON sales(bank_account_id);
  `,
  // v33. An article may have an activity and an income category, which each line of a sale takes
  // when it is made, for a treasurer to validate it into by default: an activity of the article's
  // section, open, of the current year (sales.js). category_id null is « Autre ».
  `
  ALTER TABLE articles ADD COLUMN activity_id INTEGER REFERENCES activities(id) ON DELETE SET NULL;
  ALTER TABLE articles ADD COLUMN category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL;
  CREATE INDEX articles_activity ON articles(activity_id);
  CREATE INDEX articles_category ON articles(category_id);
  ALTER TABLE sale_lines ADD COLUMN activity_id INTEGER REFERENCES activities(id) ON DELETE SET NULL;
  ALTER TABLE sale_lines ADD COLUMN category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL;
  CREATE INDEX sale_lines_activity ON sale_lines(activity_id);
  CREATE INDEX sale_lines_category ON sale_lines(category_id);
  `,
  // v34. The Cotisations. A scout year's amounts, in cents, by how many animés a family has in the
  // unit (three and more: three), and for an animateur; until entered, those of the latest year
  // before it (dues.js). A due is an income of the unit staff's books that a member owes for the
  // year of its activity; it goes with its entry, the member then due again.
  `
  CREATE TABLE dues_rates (
    scout_year_id INTEGER PRIMARY KEY REFERENCES scout_years(id) ON DELETE CASCADE,
    one INTEGER NOT NULL CHECK (one > 0),
    two INTEGER NOT NULL CHECK (two > 0),
    three INTEGER NOT NULL CHECK (three > 0),
    leader INTEGER NOT NULL CHECK (leader > 0),
    updated_at INTEGER NOT NULL
  );
  CREATE TABLE dues (
    entry_id INTEGER PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
    person_id INTEGER REFERENCES people(id) ON DELETE SET NULL
  );
  CREATE INDEX dues_person ON dues(person_id);
  `,
  // v35. Every e-mail the server was asked to send, to its recipients (a JSON list of addresses):
  // error is what the SMTP server answered, null once it took the message.
  `
  CREATE TABLE emails (
    id INTEGER PRIMARY KEY,
    kind TEXT NOT NULL,
    recipients TEXT NOT NULL,
    subject TEXT NOT NULL,
    sent_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    sent_at INTEGER NOT NULL,
    error TEXT
  );
  CREATE INDEX emails_sent_by ON emails(sent_by);
  `,
  // v36. The reminders: the e-mails that told a debtor what they still owed a section for a scout
  // year, those the SMTP server took.
  `
  CREATE TABLE reminders (
    email_id INTEGER PRIMARY KEY REFERENCES emails(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    counterparty_id INTEGER NOT NULL REFERENCES counterparties(id) ON DELETE CASCADE
  );
  CREATE INDEX reminders_section ON reminders(section_id);
  CREATE INDEX reminders_scout_year ON reminders(scout_year_id);
  CREATE INDEX reminders_counterparty ON reminders(counterparty_id);
  `,
  // v37. The dues of a member of the Route, an animé of a route section who leads nowhere, in cents:
  // one amount, whatever their family (dues.js). The years entered before have the unit's.
  `
  ALTER TABLE dues_rates ADD COLUMN route INTEGER NOT NULL DEFAULT 2500 CHECK (route > 0);
  `,
  // v38. The e-mails of the Cotisations (dues-email.js): what a family may add in solidarity, in
  // cents, the text the unit treasurer wrote in place of the default one, and those the SMTP server
  // took, each for a member's dues of a scout year.
  `
  ALTER TABLE dues_rates ADD COLUMN solidarity INTEGER NOT NULL DEFAULT 1000 CHECK (solidarity > 0);
  CREATE TABLE dues_template (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    subject TEXT NOT NULL,
    body TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  );
  CREATE TABLE dues_emails (
    email_id INTEGER PRIMARY KEY REFERENCES emails(id) ON DELETE CASCADE,
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE
  );
  CREATE INDEX dues_emails_scout_year ON dues_emails(scout_year_id);
  CREATE INDEX dues_emails_person ON dues_emails(person_id);
  `,
  // v39. The reminder of the dues has a text of its own (kind is that of the e-mail, dues-email.js).
  // What a member paid in solidarity for the year of its activity: an income of the unit staff's
  // books beside their dues, gone with its entry.
  `
  CREATE TABLE dues_templates (
    kind TEXT PRIMARY KEY CHECK (kind IN ('dues', 'dues_reminder')),
    subject TEXT NOT NULL,
    body TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  );
  INSERT INTO dues_templates (kind, subject, body, updated_at) SELECT 'dues', subject, body, updated_at FROM dues_template;
  DROP TABLE dues_template;
  CREATE TABLE dues_solidarity (
    entry_id INTEGER PRIMARY KEY REFERENCES entries(id) ON DELETE CASCADE,
    person_id INTEGER REFERENCES people(id) ON DELETE SET NULL
  );
  CREATE INDEX dues_solidarity_person ON dues_solidarity(person_id);
  `,
  // v40. What the app enters without a connection and sends later. A write it sends again, not
  // knowing whether the first try arrived, is done once: its key, and what it was answered then
  // (app.js). A sale made without a connection is called by the reference its payment QR code showed
  // the buyer, in place of its number.
  `
  CREATE TABLE answered_writes (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    key TEXT NOT NULL,
    status INTEGER NOT NULL,
    body TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, key)
  );
  ALTER TABLE sales ADD COLUMN reference TEXT;
  CREATE UNIQUE INDEX sales_reference ON sales(reference) WHERE reference IS NOT NULL;
  `,
  // v41. What the unit treasurer decided a member owes for a scout year, in cents, in place of the
  // amount the rule gives (dues.js).
  `
  CREATE TABLE dues_amounts (
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    amount INTEGER NOT NULL CHECK (amount > 0),
    PRIMARY KEY (scout_year_id, person_id)
  );
  CREATE INDEX dues_amounts_person ON dues_amounts(person_id);
  `,
  // v42. A member may owe nothing for a year.
  `
  CREATE TABLE dues_amounts_new (
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    amount INTEGER NOT NULL CHECK (amount >= 0),
    PRIMARY KEY (scout_year_id, person_id)
  );
  INSERT INTO dues_amounts_new (scout_year_id, person_id, amount) SELECT scout_year_id, person_id, amount FROM dues_amounts;
  DROP TABLE dues_amounts;
  ALTER TABLE dues_amounts_new RENAME TO dues_amounts;
  CREATE INDEX dues_amounts_person ON dues_amounts(person_id);
  `,
  // v43. An invoice the section received is an expense whose creditor is the supplier: due_on is the
  // day it is to be paid by, null for any other entry, and repaid_on the day it was paid.
  `
  ALTER TABLE entries ADD COLUMN due_on TEXT;
  `,
  // v44. The links e-mailed to members who lost their password.
  `
  CREATE TABLE password_resets (
    token_hash TEXT PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at INTEGER NOT NULL
  );
  CREATE INDEX password_resets_user ON password_resets(user_id);
  `,
  // v45. The unit's premises, which the sections book: starts_at and ends_at are the time in Belgium,
  // « 2027-01-16T14:00 ». The Google Calendar an administrator linked, one at most: the account's
  // lasting grant and the calendar made there. calendar_due counts the changes of a booking that
  // calendar has not received (calendar.js).
  `
  CREATE TABLE rooms (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    needs_approval INTEGER NOT NULL,
    created_at INTEGER NOT NULL
  );
  CREATE TABLE bookings (
    id INTEGER PRIMARY KEY,
    room_id INTEGER NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    starts_at TEXT NOT NULL,
    ends_at TEXT NOT NULL CHECK (ends_at > starts_at),
    status TEXT NOT NULL CHECK (status IN ('pending', 'confirmed', 'refused', 'cancelled')),
    booked_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    calendar_due INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX bookings_room ON bookings(room_id, ends_at);
  CREATE INDEX bookings_section ON bookings(section_id);
  CREATE INDEX bookings_booked_by ON bookings(booked_by);
  CREATE TABLE calendar (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    email TEXT NOT NULL,
    refresh_token TEXT NOT NULL,
    calendar_id TEXT NOT NULL,
    linked_at INTEGER NOT NULL
  );
  `,
  // v46. A room's colour, by its number among those of Google Calendar's events (rooms.js). The
  // rooms there already take one each while there are some left, and the calendar receives it.
  `
  ALTER TABLE rooms ADD COLUMN color INTEGER NOT NULL DEFAULT 11;
  UPDATE rooms SET color = json_extract('[11,2,5,3,1,8,6]', '$[' || ((SELECT COUNT(*) FROM rooms o WHERE o.id < rooms.id) % 7) || ']');
  UPDATE bookings SET calendar_due = calendar_due + 1 WHERE status = 'confirmed' AND ends_at > strftime('%Y-%m-%dT%H:%M', 'now');
  `,
  // v47. The tasks of the premises, which the unit staff plans: a section does a task once in each
  // of its turns, on one of the days from from_day to to_day, a week apart for a task of one weekday
  // (1 for a Monday, 7 for a Sunday), any of them for a task of any day; starts_at and ends_at are
  // its hours (« 18:00 »), if it has some. A turn removed stays, for the calendar to lose its event
  // (calendar_due, as for a booking). offer is the secret of the link by which its section proposes
  // the turn to another: kept as it is, for the section to pass the same link on again.
  `
  CREATE TABLE tasks (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    weekday INTEGER CHECK (weekday BETWEEN 1 AND 7),
    starts_at TEXT,
    ends_at TEXT,
    created_at INTEGER NOT NULL,
    CHECK ((starts_at IS NULL) = (ends_at IS NULL))
  );
  CREATE TABLE task_turns (
    id INTEGER PRIMARY KEY,
    task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    from_day TEXT NOT NULL,
    to_day TEXT NOT NULL CHECK (to_day >= from_day),
    done_on TEXT,
    done_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    removed INTEGER NOT NULL DEFAULT 0,
    offer TEXT UNIQUE,
    calendar_due INTEGER NOT NULL DEFAULT 0
  );
  CREATE INDEX task_turns_task ON task_turns(task_id);
  CREATE INDEX task_turns_section ON task_turns(section_id);
  CREATE INDEX task_turns_done_by ON task_turns(done_by);
  `,
  // v48. The notifications of the tasks. push_devices: the browsers that asked for them, each by
  // its subscription to its push service: the address the server posts to, and the keys only that
  // browser reads a message with. push_keys: the key pair by which the push services know the
  // server, made at the first use. task_reminders: what a section was already told about a turn,
  // for a day it may be done on, that day or the day before (eve).
  `
  CREATE TABLE push_devices (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    endpoint TEXT NOT NULL UNIQUE,
    p256dh TEXT NOT NULL,
    auth TEXT NOT NULL,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX push_devices_user ON push_devices(user_id);
  CREATE TABLE push_keys (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    public_key TEXT NOT NULL,
    private_key TEXT NOT NULL
  );
  CREATE TABLE task_reminders (
    turn_id INTEGER NOT NULL REFERENCES task_turns(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    day TEXT NOT NULL,
    eve INTEGER NOT NULL,
    sent_at INTEGER NOT NULL,
    PRIMARY KEY (turn_id, section_id, day, eve)
  );
  CREATE INDEX task_reminders_section ON task_reminders(section_id);
  `,
  // v49. The days of its period a task is not done on, a JSON array of dates: a turn's from_day and
  // to_day are never among them, those between may be.
  `
  ALTER TABLE tasks ADD COLUMN skipped_days TEXT NOT NULL DEFAULT '[]';
  `,
  // v50. The Google Calendar of the unit's meetings, one at most: the lasting grant of the account an
  // administrator linked, and the calendar they chose among those it reads, null until they do.
  `
  CREATE TABLE meetings_calendar (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    email TEXT NOT NULL,
    refresh_token TEXT NOT NULL,
    calendar_id TEXT,
    calendar_name TEXT,
    linked_at INTEGER NOT NULL,
    CHECK ((calendar_id IS NULL) = (calendar_name IS NULL))
  );
  `,
  // v51. The Attestations: each child's fiscal attestation for a year of expenses, its PDF as the
  // app cut it from the federation's, and its name, birth date and number as the app read them
  // there. person_id is the member the unit staff chose for it, null while it goes to the one its
  // name finds (attestations.js). attestation_emails: those the SMTP server took.
  `
  CREATE TABLE attestations (
    id INTEGER PRIMARY KEY,
    year INTEGER NOT NULL,
    number TEXT,
    name TEXT NOT NULL,
    last_name TEXT,
    first_name TEXT,
    birth_date TEXT,
    person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
    pdf BLOB NOT NULL,
    imported_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    imported_at INTEGER NOT NULL
  );
  CREATE UNIQUE INDEX attestations_number ON attestations(year, number);
  CREATE INDEX attestations_person ON attestations(person_id);
  CREATE INDEX attestations_imported_by ON attestations(imported_by);
  CREATE TABLE attestation_emails (
    email_id INTEGER PRIMARY KEY REFERENCES emails(id) ON DELETE CASCADE,
    attestation_id INTEGER NOT NULL REFERENCES attestations(id) ON DELETE CASCADE
  );
  CREATE INDEX attestation_emails_attestation ON attestation_emails(attestation_id);
  `,
  // v52. The Android apps that asked for the notifications, each by its token at Firebase.
  `
  CREATE TABLE push_apps (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token TEXT NOT NULL UNIQUE,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX push_apps_user ON push_apps(user_id);
  `,
  // v53. An attestation's PDF is a file of the linked Drive, as a receipt's photo is; those imported
  // before keep theirs here until they are imported again.
  `
  CREATE TABLE attestations_v53 (
    id INTEGER PRIMARY KEY,
    year INTEGER NOT NULL,
    number TEXT,
    name TEXT NOT NULL,
    last_name TEXT,
    first_name TEXT,
    birth_date TEXT,
    person_id INTEGER REFERENCES people(id) ON DELETE SET NULL,
    pdf BLOB,
    drive_file_id TEXT,
    imported_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    imported_at INTEGER NOT NULL,
    CHECK ((pdf IS NULL) <> (drive_file_id IS NULL))
  );
  INSERT INTO attestations_v53 (id, year, number, name, last_name, first_name, birth_date, person_id, pdf, imported_by, imported_at)
    SELECT id, year, number, name, last_name, first_name, birth_date, person_id, pdf, imported_by, imported_at FROM attestations;
  DROP TABLE attestations;
  ALTER TABLE attestations_v53 RENAME TO attestations;
  CREATE UNIQUE INDEX attestations_number ON attestations(year, number);
  CREATE INDEX attestations_person ON attestations(person_id);
  CREATE INDEX attestations_imported_by ON attestations(imported_by);
  `,
  // v54. The addresses the unit staff typed for an attestation Desk gives none for: a JSON list.
  `
  ALTER TABLE attestations ADD COLUMN typed_emails TEXT;
  `,
  // v55. An import of Desk is of one scout year: registrations are the people Desk lists in it, with
  // their family there, and what they are in it hangs on them. Someone who left stays in the years
  // they were in. The registry until now is the current year's; without any year, the one the last
  // import falls in is made, for it to be of one.
  `
  INSERT INTO scout_years (start_year, is_current, created_at)
    SELECT CAST(strftime('%Y', day) AS INTEGER) - (strftime('%m', day) < '09'), 1, CAST(strftime('%s', 'now') AS INTEGER) * 1000
    FROM (SELECT COALESCE(date(MAX(imported_at) / 1000, 'unixepoch'), date('now')) AS day FROM desk_imports)
    WHERE EXISTS (SELECT 1 FROM people) AND NOT EXISTS (SELECT 1 FROM scout_years);
  CREATE TABLE registrations (
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id),
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    family TEXT,
    PRIMARY KEY (scout_year_id, person_id)
  );
  CREATE INDEX registrations_person ON registrations(person_id);
  INSERT INTO registrations (scout_year_id, person_id, family)
    SELECT y.id, p.id, p.family FROM people p JOIN scout_years y ON y.is_current;
  ALTER TABLE people DROP COLUMN family;
  CREATE TABLE memberships_v55 (
    scout_year_id INTEGER NOT NULL,
    person_id INTEGER NOT NULL,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    function TEXT NOT NULL,
    PRIMARY KEY (scout_year_id, person_id, section_id, function),
    FOREIGN KEY (scout_year_id, person_id) REFERENCES registrations(scout_year_id, person_id) ON DELETE CASCADE
  );
  INSERT INTO memberships_v55 (scout_year_id, person_id, section_id, function)
    SELECT y.id, m.person_id, m.section_id, m.function FROM memberships m JOIN scout_years y ON y.is_current;
  DROP TABLE memberships;
  ALTER TABLE memberships_v55 RENAME TO memberships;
  CREATE INDEX memberships_section ON memberships(section_id, scout_year_id);
  CREATE TABLE delegates_v55 (
    scout_year_id INTEGER NOT NULL,
    person_id INTEGER NOT NULL,
    function TEXT NOT NULL,
    PRIMARY KEY (scout_year_id, person_id, function),
    FOREIGN KEY (scout_year_id, person_id) REFERENCES registrations(scout_year_id, person_id) ON DELETE CASCADE
  );
  INSERT INTO delegates_v55 (scout_year_id, person_id, function)
    SELECT y.id, d.person_id, d.function FROM delegates d JOIN scout_years y ON y.is_current;
  DROP TABLE delegates;
  ALTER TABLE delegates_v55 RENAME TO delegates;
  CREATE TABLE desk_imports_v55 (
    id INTEGER PRIMARY KEY,
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    imported_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    imported_at INTEGER NOT NULL,
    people INTEGER NOT NULL
  );
  INSERT INTO desk_imports_v55 (id, scout_year_id, imported_by, imported_at, people)
    SELECT d.id, y.id, d.imported_by, d.imported_at, d.people FROM desk_imports d JOIN scout_years y ON y.is_current;
  DROP TABLE desk_imports;
  ALTER TABLE desk_imports_v55 RENAME TO desk_imports;
  CREATE INDEX desk_imports_year ON desk_imports(scout_year_id);
  `,
  // v56. When the database was last copied to this Drive (backup.js); null: not yet.
  `
  ALTER TABLE drive ADD COLUMN backed_up_at INTEGER;
  `,
  // v57. The session of an administrator signed in as a member hangs on their own, and ends with it.
  `
  ALTER TABLE sessions ADD COLUMN opened_from TEXT REFERENCES sessions(token_hash) ON DELETE CASCADE;
  CREATE INDEX sessions_opened_from ON sessions(opened_from);
  `,
  // v58. The texts written in place of the default ones, for any kind of e-mail (email-template.js).
  `
  CREATE TABLE email_templates (
    kind TEXT PRIMARY KEY,
    subject TEXT NOT NULL,
    body TEXT NOT NULL,
    updated_at INTEGER NOT NULL
  );
  INSERT INTO email_templates (kind, subject, body, updated_at) SELECT kind, subject, body, updated_at FROM dues_templates;
  DROP TABLE dues_templates;
  `,
  // v59. When the e-mail of an invite last left; null: none did, or before this was kept.
  `
  ALTER TABLE invites ADD COLUMN emailed_at INTEGER;
  `,
  // v60. The tasks an administrator defines once, for whoever plans one to pick it: icon is a name
  // the app draws (fixed-tasks.js), color Google Calendar's number, as for a room. A task planned
  // from one keeps its name in tasks.name, for the name to stay once the fixed one is deleted.
  `
  CREATE TABLE fixed_tasks (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    icon TEXT NOT NULL,
    color INTEGER NOT NULL,
    created_at INTEGER NOT NULL
  );
  ALTER TABLE tasks ADD COLUMN fixed_task_id INTEGER REFERENCES fixed_tasks(id) ON DELETE SET NULL;
  CREATE INDEX tasks_fixed_task ON tasks(fixed_task_id);
  `,
  // v61. How a task is done, a rich text (rich-text.js); null without one. A task planned from a
  // fixed one has a copy of its description, for the same reason as its name.
  `
  ALTER TABLE fixed_tasks ADD COLUMN description TEXT;
  ALTER TABLE tasks ADD COLUMN description TEXT;
  `,
  // v62. The days a turn may be done on are its own: the weekday (null for any) and, between its
  // from_day and its to_day, the days skipped. tasks has those the task was planned with.
  `
  ALTER TABLE task_turns ADD COLUMN weekday INTEGER CHECK (weekday BETWEEN 1 AND 7);
  ALTER TABLE task_turns ADD COLUMN skipped_days TEXT NOT NULL DEFAULT '[]';
  UPDATE task_turns SET
    weekday = (SELECT weekday FROM tasks WHERE id = task_id),
    skipped_days = (SELECT json_group_array(value) FROM tasks k, json_each(k.skipped_days) WHERE k.id = task_id AND value BETWEEN from_day AND to_day);
  `,
  // v63. The lines of the statements a treasurer imports for one of their section's bank accounts,
  // amount below zero for what leaves it. The bank numbers its lines: an import of a period already
  // imported in part adds the others only. A line is matched with operations of the books, those
  // that add up to it once it is wholly explained (bank-lines.js); settled: the match noted the
  // entry paid, and undoing it takes that back. ignored: it stays out of the books.
  `
  CREATE TABLE bank_lines (
    id INTEGER PRIMARY KEY,
    bank_account_id INTEGER NOT NULL REFERENCES bank_accounts(id) ON DELETE CASCADE,
    reference TEXT NOT NULL,
    date TEXT NOT NULL,
    amount INTEGER NOT NULL CHECK (amount <> 0),
    label TEXT NOT NULL,
    counterparty_name TEXT,
    counterparty_iban TEXT,
    communication TEXT,
    ignored INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL,
    UNIQUE (bank_account_id, reference, date, amount)
  );
  CREATE INDEX bank_lines_date ON bank_lines(bank_account_id, date);
  CREATE TABLE bank_line_operations (
    line_id INTEGER NOT NULL REFERENCES bank_lines(id) ON DELETE CASCADE,
    entry_id INTEGER REFERENCES entries(id) ON DELETE CASCADE,
    transfer_id INTEGER REFERENCES transfers(id) ON DELETE CASCADE,
    settled INTEGER NOT NULL DEFAULT 0,
    CHECK ((entry_id IS NULL) <> (transfer_id IS NULL)),
    UNIQUE (line_id, entry_id),
    UNIQUE (line_id, transfer_id)
  );
  CREATE INDEX bank_line_operations_entry ON bank_line_operations(entry_id);
  CREATE INDEX bank_line_operations_transfer ON bank_line_operations(transfer_id);
  `,
  // v64. What the app told each account (notifications.js): subject is what it asks for, if anything,
  // for the notification to be read once someone has done it. notification_mutes: the types an
  // account does not want on its devices; every other one is shown there.
  `
  CREATE TABLE notifications (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type TEXT NOT NULL,
    title TEXT NOT NULL,
    body TEXT NOT NULL,
    url TEXT NOT NULL,
    subject TEXT,
    created_at INTEGER NOT NULL,
    read_at INTEGER
  );
  CREATE INDEX notifications_user ON notifications(user_id);
  CREATE INDEX notifications_subject ON notifications(subject) WHERE subject IS NOT NULL;
  CREATE TABLE notification_mutes (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type TEXT NOT NULL,
    PRIMARY KEY (user_id, type)
  );
  `,
  // v65. The last day each thing to tell once, or again after some days, was told (notifications.js).
  `
  CREATE TABLE notices (
    key TEXT PRIMARY KEY,
    day TEXT NOT NULL
  );
  `,
  // v66. The turns changed since their sections were last told of them (tasks.js): known is the turn
  // as its section knows it, a JSON object; null for a new one. changed_by: who changed it last.
  `
  CREATE TABLE turn_changes (
    turn_id INTEGER PRIMARY KEY REFERENCES task_turns(id) ON DELETE CASCADE,
    known TEXT,
    changed_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    changed_at INTEGER NOT NULL
  );
  CREATE INDEX turn_changes_changed_by ON turn_changes(changed_by);
  `,
  // v67. An article may be prepared, or kept, without being on sale.
  `
  ALTER TABLE articles ADD COLUMN on_sale INTEGER NOT NULL DEFAULT 1 CHECK (on_sale IN (0, 1));
  `,
  // v68. An article's image, kept here and not in the Drive, which a unit may not have linked: the
  // app shrinks it to some tens of kB. An id is never given twice (AUTOINCREMENT): the app keeps an
  // image under its id for good, and another image is another id.
  `
  CREATE TABLE article_images (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    article_id INTEGER NOT NULL UNIQUE REFERENCES articles(id) ON DELETE CASCADE,
    jpeg BLOB NOT NULL
  );
  `,
  // v69. An article's image is a file of the linked Drive, as a receipt's photo is; those imported
  // before stay here until they are replaced. The ids go on from the last one given: the app keeps
  // the image of each.
  `
  CREATE TABLE article_images_v69 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    article_id INTEGER NOT NULL UNIQUE REFERENCES articles(id) ON DELETE CASCADE,
    jpeg BLOB,
    drive_file_id TEXT,
    CHECK ((jpeg IS NULL) <> (drive_file_id IS NULL))
  );
  INSERT INTO article_images_v69 (id, article_id, jpeg) SELECT id, article_id, jpeg FROM article_images;
  DELETE FROM sqlite_sequence WHERE name = 'article_images_v69';
  INSERT INTO sqlite_sequence (name, seq) SELECT 'article_images_v69', seq FROM sqlite_sequence WHERE name = 'article_images';
  DROP TABLE article_images;
  ALTER TABLE article_images_v69 RENAME TO article_images;
  `,
  // v70. No article's image is kept here any more: those imported before v69 are deleted. The ids go
  // on, as in v69.
  `
  CREATE TABLE article_images_v70 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    article_id INTEGER NOT NULL UNIQUE REFERENCES articles(id) ON DELETE CASCADE,
    drive_file_id TEXT NOT NULL
  );
  INSERT INTO article_images_v70 (id, article_id, drive_file_id)
    SELECT id, article_id, drive_file_id FROM article_images WHERE drive_file_id IS NOT NULL;
  DELETE FROM sqlite_sequence WHERE name = 'article_images_v70';
  INSERT INTO sqlite_sequence (name, seq) SELECT 'article_images_v70', seq FROM sqlite_sequence WHERE name = 'article_images';
  DROP TABLE article_images;
  ALTER TABLE article_images_v70 RENAME TO article_images;
  `,
  // v71. The unit's councils (CU, cu.js), each known by its day. cu_meetings: what the app holds of
  // one: added, with its hours and its place, when the meetings' calendar does not have it; its
  // agenda, a rich text (rich-text.js), that everyone reads once it is published. cu_documents: the
  // PDFs imported for a council, files of the linked Drive; readable: the app read a text in it;
  // told: its readers were told of it, or never will be. The two search tables hold the words of
  // the documents and of the agendas, each under its id: a rowid that is no column would change in
  // a backup (VACUUM INTO).
  `
  CREATE TABLE cu_meetings (
    id INTEGER PRIMARY KEY,
    day TEXT NOT NULL UNIQUE,
    added INTEGER NOT NULL DEFAULT 0,
    starts_at TEXT,
    ends_at TEXT,
    place TEXT,
    agenda TEXT,
    agenda_published_at INTEGER
  );
  CREATE TABLE cu_documents (
    id INTEGER PRIMARY KEY,
    day TEXT NOT NULL,
    title TEXT NOT NULL,
    drive_file_id TEXT NOT NULL,
    readable INTEGER NOT NULL,
    told INTEGER NOT NULL,
    imported_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    imported_at INTEGER NOT NULL
  );
  CREATE INDEX cu_documents_day ON cu_documents(day);
  CREATE INDEX cu_documents_imported_by ON cu_documents(imported_by);
  CREATE VIRTUAL TABLE cu_document_search USING fts5(title, body, tokenize = 'unicode61 remove_diacritics 2');
  CREATE VIRTUAL TABLE cu_agenda_search USING fts5(body, tokenize = 'unicode61 remove_diacritics 2');
  `,
  // v72. A sale made on credit to a member, never paid itself: a treasurer makes it incomes due by
  // that debtor. The debtor, not the person: it keeps its name when a Desk import removes the person.
  `
  ALTER TABLE sales ADD COLUMN counterparty_id INTEGER REFERENCES counterparties(id);
  CREATE INDEX sales_counterparty ON sales(counterparty_id);
  `,
  // v73. An article is in one of its section's lists, sold only while its list is on sale. Those a
  // section had go into a first one, « Articles », that its animateurs rename or split.
  `
  CREATE TABLE article_lists (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    name TEXT NOT NULL COLLATE NOCASE,
    on_sale INTEGER NOT NULL CHECK (on_sale IN (0, 1)),
    created_at INTEGER NOT NULL,
    UNIQUE (section_id, name)
  );
  INSERT INTO article_lists (section_id, name, on_sale, created_at)
    SELECT section_id, 'Articles', 1, MIN(created_at) FROM articles GROUP BY section_id;
  CREATE TABLE articles_v73 (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    list_id INTEGER NOT NULL REFERENCES article_lists(id),
    name TEXT NOT NULL COLLATE NOCASE,
    price INTEGER NOT NULL CHECK (price > 0),
    activity_id INTEGER REFERENCES activities(id) ON DELETE SET NULL,
    category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
    on_sale INTEGER NOT NULL DEFAULT 1 CHECK (on_sale IN (0, 1)),
    created_at INTEGER NOT NULL,
    UNIQUE (section_id, name)
  );
  INSERT INTO articles_v73 (id, section_id, list_id, name, price, activity_id, category_id, on_sale, created_at)
    SELECT a.id, a.section_id, l.id, a.name, a.price, a.activity_id, a.category_id, a.on_sale, a.created_at
    FROM articles a JOIN article_lists l ON l.section_id = a.section_id;
  DROP TABLE articles;
  ALTER TABLE articles_v73 RENAME TO articles;
  CREATE INDEX articles_list ON articles(list_id);
  CREATE INDEX articles_activity ON articles(activity_id);
  CREATE INDEX articles_category ON articles(category_id);
  `,
  // v74. An article may be in several of its section's lists, always in one at least (sales.js), and
  // is sold while one of them is on sale.
  `
  CREATE TABLE listed_articles (
    article_id INTEGER NOT NULL REFERENCES articles(id) ON DELETE CASCADE,
    list_id INTEGER NOT NULL REFERENCES article_lists(id) ON DELETE CASCADE,
    PRIMARY KEY (article_id, list_id)
  );
  CREATE INDEX listed_articles_list ON listed_articles(list_id);
  INSERT INTO listed_articles (article_id, list_id) SELECT id, list_id FROM articles;
  DROP INDEX articles_list;
  ALTER TABLE articles DROP COLUMN list_id;
  `,
  // v75. An article's name is its own in each of its lists (sales.js), no longer in its section: two
  // lists may each have a « Coca », at its own price.
  `
  CREATE TABLE articles_v75 (
    id INTEGER PRIMARY KEY,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    name TEXT NOT NULL COLLATE NOCASE,
    price INTEGER NOT NULL CHECK (price > 0),
    activity_id INTEGER REFERENCES activities(id) ON DELETE SET NULL,
    category_id INTEGER REFERENCES categories(id) ON DELETE SET NULL,
    on_sale INTEGER NOT NULL DEFAULT 1 CHECK (on_sale IN (0, 1)),
    created_at INTEGER NOT NULL
  );
  INSERT INTO articles_v75 (id, section_id, name, price, activity_id, category_id, on_sale, created_at)
    SELECT id, section_id, name, price, activity_id, category_id, on_sale, created_at FROM articles;
  DROP TABLE articles;
  ALTER TABLE articles_v75 RENAME TO articles;
  CREATE INDEX articles_section ON articles(section_id);
  CREATE INDEX articles_activity ON articles(activity_id);
  CREATE INDEX articles_category ON articles(category_id);
  `,
  // v76. The camps, each of one or several sections, whose animateurs plan it. camp_activities: what
  // is planned at an hour of one of its days, or of one of its day types, a timetable its animateurs
  // copy onto the days they choose; ends_at may be before starts_at, for an activity that ends after
  // midnight. description is a rich text (rich-text.js). camp_activity_leaders: the animateurs in
  // charge of an activity.
  `
  CREATE TABLE camps (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    place TEXT,
    from_day TEXT NOT NULL,
    to_day TEXT NOT NULL CHECK (to_day >= from_day),
    created_at INTEGER NOT NULL
  );
  CREATE TABLE camp_sections (
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    PRIMARY KEY (camp_id, section_id)
  );
  CREATE INDEX camp_sections_section ON camp_sections(section_id);
  CREATE TABLE camp_day_types (
    id INTEGER PRIMARY KEY,
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    name TEXT NOT NULL COLLATE NOCASE,
    UNIQUE (camp_id, name)
  );
  CREATE TABLE camp_activities (
    id INTEGER PRIMARY KEY,
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    day TEXT,
    day_type_id INTEGER REFERENCES camp_day_types(id) ON DELETE CASCADE,
    title TEXT NOT NULL,
    starts_at TEXT NOT NULL,
    ends_at TEXT,
    place TEXT,
    description TEXT,
    material TEXT,
    CHECK ((day IS NULL) <> (day_type_id IS NULL))
  );
  CREATE INDEX camp_activities_camp ON camp_activities(camp_id);
  CREATE INDEX camp_activities_day_type ON camp_activities(day_type_id);
  CREATE TABLE camp_activity_leaders (
    activity_id INTEGER NOT NULL REFERENCES camp_activities(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    PRIMARY KEY (activity_id, person_id)
  );
  CREATE INDEX camp_activity_leaders_person ON camp_activity_leaders(person_id);
  `,
  // v77. What a member did, or is to do, of the animateurs' training path (trainings.js): day is
  // the first day of a training, or the day a brevet or the bûchettes were received. days: how long
  // a camp lasted; title: what a training outside the path was.
  `
  CREATE TABLE training_steps (
    id INTEGER PRIMARY KEY,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('t1', 'pi_days', 'equivalence', 't2', 't3', 'tu', 'camp', 'brevet', 'buchettes', 'other')),
    day TEXT NOT NULL,
    days INTEGER,
    title TEXT,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX training_steps_person ON training_steps(person_id);
  `,
  // v78. Those who take part in a camp, from any section: they read the camp, and of its activities
  // the hours and the title of those published, no detail.
  `
  CREATE TABLE camp_participants (
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    PRIMARY KEY (camp_id, person_id)
  );
  CREATE INDEX camp_participants_person ON camp_participants(person_id);
  ALTER TABLE camp_activities ADD COLUMN published INTEGER NOT NULL DEFAULT 0;
  `,
  // v79. The unit staff has a path of its own (trainings.js): a « Bon to go » day, the JANU and the
  // relais. training_steps is rebuilt for its CHECK.
  `
  CREATE TABLE training_steps_v79 (
    id INTEGER PRIMARY KEY,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('t1', 'pi_days', 'equivalence', 't2', 't3', 'tu', 'camp', 'brevet', 'bon_to_go', 'janu', 'relais', 'buchettes', 'other')),
    day TEXT NOT NULL,
    days INTEGER,
    title TEXT,
    created_at INTEGER NOT NULL
  );
  INSERT INTO training_steps_v79 (id, person_id, kind, day, days, title, created_at)
    SELECT id, person_id, kind, day, days, title, created_at FROM training_steps;
  DROP TABLE training_steps;
  ALTER TABLE training_steps_v79 RENAME TO training_steps;
  CREATE INDEX training_steps_person ON training_steps(person_id);
  `,
  // v80. The sizaine or the patrouille of an animé in their section, for a scout year (desk.js).
  // patrol: the one they are in, null once taken out of Desk's; desk_patrol: Desk's at the last
  // import, by which the next one tells what changed in Desk from what was changed in the app.
  `
  CREATE TABLE patrol_members (
    scout_year_id INTEGER NOT NULL,
    person_id INTEGER NOT NULL,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    patrol TEXT,
    desk_patrol TEXT,
    PRIMARY KEY (scout_year_id, person_id, section_id),
    FOREIGN KEY (scout_year_id, person_id) REFERENCES registrations(scout_year_id, person_id) ON DELETE CASCADE
  );
  CREATE INDEX patrol_members_section ON patrol_members(section_id, scout_year_id);
  `,
  // v81. Where a camp is, in full, and how its participants get there (outward) and back (homeward),
  // on its first and its last day: mode: 'parents' when they are driven there or fetched by their
  // parents; meeting_place, meets_at: where and when to meet. A journey without a row is not settled.
  `
  ALTER TABLE camps ADD COLUMN address TEXT;
  CREATE TABLE camp_journeys (
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    way TEXT NOT NULL CHECK (way IN ('outward', 'homeward')),
    mode TEXT CHECK (mode IN ('parents', 'train', 'coach')),
    meeting_place TEXT,
    meets_at TEXT,
    note TEXT,
    PRIMARY KEY (camp_id, way)
  );
  `,
  // v82. The birth year an animé's year in their section is counted from, instead of their own, in
  // a scout year and those after it, until another row (desk.js); null: their own again. Of the
  // person, not of their registration, which each import of the scout year writes anew.
  `
  CREATE TABLE counted_birth_years (
    scout_year_id INTEGER NOT NULL REFERENCES scout_years(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    birth_year INTEGER,
    PRIMARY KEY (person_id, scout_year_id)
  );
  `,
  // v83. The PASS of a camp, Les Scouts' « Plan d'Animation de Section Scoute »: what its animateurs
  // intend for their scouts, a rich text, and for an activity the element of the scout method, the
  // aim of the educational ambition and the scout value it is tied to (camps.js). No CHECK on the
  // three: the words are Les Scouts', who may revise them.
  `
  ALTER TABLE camps ADD COLUMN intentions TEXT;
  ALTER TABLE camp_activities ADD COLUMN pass_method TEXT;
  ALTER TABLE camp_activities ADD COLUMN pass_ambition TEXT;
  ALTER TABLE camp_activities ADD COLUMN pass_value TEXT;
  `,
  // v84. leads: they are the sizenier or the chef de patrouille of the one they are in, alone or not.
  `
  ALTER TABLE patrol_members ADD COLUMN leads INTEGER NOT NULL DEFAULT 0 CHECK (leads IN (0, 1));
  `,
  // v85. The scout values a camp's activity is tied to, several of them now.
  `
  CREATE TABLE camp_activity_values (
    activity_id INTEGER NOT NULL REFERENCES camp_activities(id) ON DELETE CASCADE,
    value TEXT NOT NULL,
    PRIMARY KEY (activity_id, value)
  );
  INSERT INTO camp_activity_values (activity_id, value) SELECT id, pass_value FROM camp_activities WHERE pass_value IS NOT NULL;
  ALTER TABLE camp_activities DROP COLUMN pass_value;
  `,
  // v86. The calendar of the rooms is null until an administrator chooses it, in an account that has
  // some of its name already (calendar.js). The table is rebuilt for its NOT NULL.
  `
  CREATE TABLE calendar_v86 (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    email TEXT NOT NULL,
    refresh_token TEXT NOT NULL,
    calendar_id TEXT,
    linked_at INTEGER NOT NULL
  );
  INSERT INTO calendar_v86 (id, email, refresh_token, calendar_id, linked_at)
    SELECT id, email, refresh_token, calendar_id, linked_at FROM calendar;
  DROP TABLE calendar;
  ALTER TABLE calendar_v86 RENAME TO calendar;
  `,
  // v87. The unit's schedule (schedule.js): its activities, each for some sections, on its days, at
  // its hours when it has some, under the title the unit reads it by; and the meeting templates,
  // hours to plan meetings with. An activity is an event of the meetings' calendar (meetings.js):
  // event_id is the one it was taken from, null for one the app makes there under an id of its own,
  // never given twice (AUTOINCREMENT); calendar_due counts its changes the calendar has not received.
  // meetings_gone_events: the events to take away from that calendar. meetings_calendar.writes is 0
  // for an account linked when the app only read its calendar.
  `
  CREATE TABLE schedule_templates (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    starts_at TEXT NOT NULL,
    ends_at TEXT NOT NULL
  );
  CREATE TABLE schedule_activities (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL CHECK (kind IN ('meeting', 'weekend', 'camp', 'other')),
    from_day TEXT NOT NULL,
    to_day TEXT NOT NULL CHECK (to_day >= from_day),
    starts_at TEXT,
    ends_at TEXT,
    title TEXT NOT NULL,
    event_id TEXT UNIQUE,
    calendar_due INTEGER NOT NULL DEFAULT 1,
    CHECK ((starts_at IS NULL) = (ends_at IS NULL))
  );
  CREATE INDEX schedule_activities_day ON schedule_activities(from_day);
  CREATE TABLE schedule_activity_sections (
    activity_id INTEGER NOT NULL REFERENCES schedule_activities(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    PRIMARY KEY (activity_id, section_id)
  );
  CREATE INDEX schedule_activity_sections_section ON schedule_activity_sections(section_id);
  CREATE TABLE meetings_gone_events (event_id TEXT PRIMARY KEY);
  ALTER TABLE meetings_calendar ADD COLUMN writes INTEGER NOT NULL DEFAULT 0;
  `,
  // v88. A council added in the CU (cu.js) is an event of the meetings' calendar too: calendar_due
  // counts its changes the calendar has not received, and those to come are due from the start.
  `
  ALTER TABLE cu_meetings ADD COLUMN calendar_due INTEGER NOT NULL DEFAULT 0;
  UPDATE cu_meetings SET calendar_due = 1 WHERE added AND day >= date('now');
  `,
  // v89. An activity may be a souper or the « Veillée de Noël »; those there already are told by their
  // title. calendar_id is the calendar its event is in, null until one received it: what another
  // calendar holds, or does not, says nothing of it. The table is rebuilt for its CHECK, and its ids
  // go on from the last one given.
  `
  CREATE TABLE schedule_activities_v89 (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL CHECK (kind IN ('meeting', 'souper', 'christmas', 'weekend', 'camp', 'other')),
    from_day TEXT NOT NULL,
    to_day TEXT NOT NULL CHECK (to_day >= from_day),
    starts_at TEXT,
    ends_at TEXT,
    title TEXT NOT NULL,
    event_id TEXT UNIQUE,
    calendar_id TEXT,
    calendar_due INTEGER NOT NULL DEFAULT 1,
    CHECK ((starts_at IS NULL) = (ends_at IS NULL))
  );
  INSERT INTO schedule_activities_v89 (id, kind, from_day, to_day, starts_at, ends_at, title, event_id, calendar_id, calendar_due)
    SELECT id,
      CASE WHEN kind = 'other' AND title LIKE 'souper%' THEN 'souper'
           WHEN kind = 'other' AND title LIKE 'veill_e de no_l%' THEN 'christmas'
           ELSE kind END,
      from_day, to_day, starts_at, ends_at, title, event_id,
      CASE WHEN event_id IS NOT NULL OR calendar_due = 0 THEN (SELECT calendar_id FROM meetings_calendar) END,
      calendar_due
    FROM schedule_activities;
  DELETE FROM sqlite_sequence WHERE name = 'schedule_activities_v89';
  INSERT INTO sqlite_sequence (name, seq) SELECT 'schedule_activities_v89', seq FROM sqlite_sequence WHERE name = 'schedule_activities';
  DROP TABLE schedule_activities;
  ALTER TABLE schedule_activities_v89 RENAME TO schedule_activities;
  CREATE INDEX schedule_activities_day ON schedule_activities(from_day);
  `,
  // v90. The explos of the pionniers (explos.js): a pionnier in a section, at some activities of the
  // schedule, and what the section wrote of it. An explo outlives the schedule: an activity over
  // that leaves it stays in the explo as it was, one still to come leaves the explo too. The day is
  // SQLite's, in UTC: an hour or two from Belgium's, around midnight. A migration that rebuilds
  // schedule_activities makes the trigger again, which goes with the table.
  `
  CREATE TABLE explos (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    section_id INTEGER NOT NULL REFERENCES sections(id) ON DELETE CASCADE,
    feedback TEXT,
    feedback_by INTEGER REFERENCES users(id) ON DELETE SET NULL,
    feedback_at INTEGER,
    created_at INTEGER NOT NULL
  );
  CREATE INDEX explos_person ON explos(person_id);
  CREATE INDEX explos_section ON explos(section_id);
  CREATE INDEX explos_feedback_by ON explos(feedback_by);
  CREATE TABLE explo_meetings (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    explo_id INTEGER NOT NULL REFERENCES explos(id) ON DELETE CASCADE,
    activity_id INTEGER REFERENCES schedule_activities(id) ON DELETE SET NULL,
    from_day TEXT,
    to_day TEXT,
    starts_at TEXT,
    ends_at TEXT,
    title TEXT,
    UNIQUE (explo_id, activity_id)
  );
  CREATE INDEX explo_meetings_activity ON explo_meetings(activity_id);
  CREATE TRIGGER explo_meetings_kept BEFORE DELETE ON schedule_activities
  BEGIN
    DELETE FROM explo_meetings WHERE activity_id = OLD.id AND OLD.to_day > date('now');
    UPDATE explo_meetings SET from_day = OLD.from_day, to_day = OLD.to_day, starts_at = OLD.starts_at, ends_at = OLD.ends_at, title = OLD.title
      WHERE activity_id = OLD.id;
  END;
  `,
  // v91. The drafts of the schedule (schedule.js): an activity planned for a scout year to come is a
  // draft, in another Google Calendar of the account linked for the meetings, the calendar of the
  // drafts an administrator chose, until the unit staff publishes its year, which is then one of
  // schedule_published_years. An event to take away is in the meetings' calendar or in that of the
  // drafts, and one made by the app may leave both: the table is rebuilt for its key.
  `
  ALTER TABLE schedule_activities ADD COLUMN draft INTEGER NOT NULL DEFAULT 0;
  ALTER TABLE meetings_calendar ADD COLUMN draft_calendar_id TEXT;
  ALTER TABLE meetings_calendar ADD COLUMN draft_calendar_name TEXT;
  CREATE TABLE schedule_published_years (year INTEGER PRIMARY KEY);
  CREATE TABLE meetings_gone_events_v91 (
    event_id TEXT NOT NULL,
    draft INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (event_id, draft)
  );
  INSERT INTO meetings_gone_events_v91 (event_id) SELECT event_id FROM meetings_gone_events;
  DROP TABLE meetings_gone_events;
  ALTER TABLE meetings_gone_events_v91 RENAME TO meetings_gone_events;
  `,
  // v92. A camp may be what its sections plan of an activity of the schedule (camps.js): of a
  // weekend or a camp, it is among the camps; of a meeting, it is read with the meeting. It is on the
  // activity's days and follows them: what is planned moves with the first, and what would then be
  // after the last is on the last. Once the activity leaves the schedule, it is a camp of its own, but
  // that of a meeting nothing is planned in, which leaves with it. camp_leaders: the animateurs in
  // charge of a camp. As that of v90, a migration that rebuilds schedule_activities makes the triggers
  // again.
  `
  ALTER TABLE camps ADD COLUMN schedule_activity_id INTEGER REFERENCES schedule_activities(id) ON DELETE SET NULL;
  CREATE INDEX camps_schedule_activity ON camps(schedule_activity_id);
  CREATE TABLE camp_leaders (
    camp_id INTEGER NOT NULL REFERENCES camps(id) ON DELETE CASCADE,
    person_id INTEGER NOT NULL REFERENCES people(id) ON DELETE CASCADE,
    PRIMARY KEY (camp_id, person_id)
  );
  CREATE INDEX camp_leaders_person ON camp_leaders(person_id);
  CREATE TRIGGER camps_follow_schedule AFTER UPDATE OF from_day, to_day ON schedule_activities
  WHEN NEW.from_day <> OLD.from_day OR NEW.to_day <> OLD.to_day
  BEGIN
    UPDATE camp_activities SET day = date(day, CAST(julianday(NEW.from_day) - julianday(OLD.from_day) AS INTEGER) || ' days')
      WHERE day IS NOT NULL AND camp_id IN (SELECT id FROM camps WHERE schedule_activity_id = NEW.id);
    UPDATE camp_activities SET day = NEW.to_day
      WHERE day > NEW.to_day AND camp_id IN (SELECT id FROM camps WHERE schedule_activity_id = NEW.id);
    UPDATE camps SET from_day = NEW.from_day, to_day = NEW.to_day WHERE schedule_activity_id = NEW.id;
  END;
  CREATE TRIGGER camps_leave_schedule BEFORE DELETE ON schedule_activities
  WHEN OLD.kind NOT IN ('weekend', 'camp')
  BEGIN
    DELETE FROM camps WHERE schedule_activity_id = OLD.id AND NOT EXISTS (SELECT 1 FROM camp_activities a WHERE a.camp_id = camps.id);
  END;
  `,
  // v93. The reminder of a booking now names it, and leaves the lists once the booking is over or
  // cancelled (rooms.js). Those told before name none and would stay their 90 days.
  `DELETE FROM notifications WHERE type = 'booking_reminder';`,
  // v94. A notification that only informs now names what it tells of, and leaves the lists once
  // that is over or gone (news, notifications.js); one told before names nothing, and is in no list
  // any more. Those of a new account name it by the page they open.
  `
  UPDATE notifications SET subject = CASE WHEN body LIKE 'Ce compte n’est lié%' THEN 'unlinked_account:' ELSE 'account:' END || substr(url, 14)
  WHERE type = 'account_created';
  `,
  // v95. dismissed_at: when the member put away a notification that only informs, which then
  // leaves their list.
  'ALTER TABLE notifications ADD COLUMN dismissed_at INTEGER;',
  // v96. When a turn was planned: a section deleted takes its turns with it, and the next one
  // planned has the id of one of them, which the notifications told of it name (tasks.js). Those
  // planned before are older than any of theirs.
  'ALTER TABLE task_turns ADD COLUMN created_at INTEGER NOT NULL DEFAULT 0;',
  // v97. The Saturday of each year's Opération Arc-en-Ciel, for the home page to dress for its
  // weekend, and the last day the association's site was asked for one not known yet
  // (arc-en-ciel.js). That of 2027 is the one the association announced in December 2026.
  `
  CREATE TABLE arc_en_ciel_weekends (year INTEGER PRIMARY KEY, saturday TEXT, looked_on TEXT);
  INSERT INTO arc_en_ciel_weekends (year, saturday) VALUES (2027, '2027-03-20');
  `,
  // v98. Where a section's treasurers put an activity among those of its year, a common one in each
  // of its sections apart. Null until they order them, and for one added since: those come last, by
  // name.
  'ALTER TABLE activity_sections ADD COLUMN position INTEGER;',
  // v99. Where the unit staff's treasurers put a common activity among those of its year, which a
  // section follows until it has an order of its own. One a split made of it keeps it.
  'ALTER TABLE activities ADD COLUMN position INTEGER;',
];

// With the foreign keys on, dropping a table deletes the rows that refer to it (ON DELETE CASCADE),
// so a migration that rebuilds a table runs with them off. Any DROP counts, and any function, whose
// SQL is not read here.
const mayDropTable = (migration) => typeof migration === 'function' || /\bDROP\b/i.test(migration);

export function openDb(file) {
  if (file !== ':memory:') fs.mkdirSync(path.dirname(path.resolve(file)), { recursive: true });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 5000;');
  migrate(db);
  return db;
}

export function tx(db, fn) {
  db.exec('BEGIN IMMEDIATE');
  try {
    const result = fn();
    db.exec('COMMIT');
    return result;
  } catch (err) {
    db.exec('ROLLBACK');
    throw err;
  }
}

/** Bring [db] to schema version [target] (default: latest). Exported for tests of old schemas. */
export function migrate(db, target = MIGRATIONS.length, migrations = MIGRATIONS) {
  db.exec('CREATE TABLE IF NOT EXISTS schema_version (version INTEGER NOT NULL)');
  let row = db.prepare('SELECT version FROM schema_version').get();
  if (!row) {
    db.prepare('INSERT INTO schema_version (version) VALUES (0)').run();
    row = { version: 0 };
  }
  // A rollback to an older release: not safe, but refusing it is a choice for whoever deploys
  // (promote.yml asks for its input rollback); the log says it.
  if (row.version > migrations.length) {
    console.warn(`The database is at schema version ${row.version}; this server knows up to ` +
      `${migrations.length}: an older release runs on a newer database.`);
  }
  for (let v = row.version; v < target; v++) {
    const rebuild = mayDropTable(migrations[v]);
    // Foreign keys can only be switched outside a transaction.
    if (rebuild) db.exec('PRAGMA foreign_keys = OFF; PRAGMA legacy_alter_table = ON;');
    try {
      tx(db, () => {
        // A migration is SQL, or a function for data the SQL alone cannot work out.
        if (typeof migrations[v] === 'function') migrations[v](db);
        else db.exec(migrations[v]);
        if (rebuild && db.prepare('PRAGMA foreign_key_check').all().length) {
          throw new Error(`migration ${v + 1} breaks foreign keys`);
        }
        db.prepare('UPDATE schema_version SET version = ?').run(v + 1);
      });
    } finally {
      if (rebuild) db.exec('PRAGMA legacy_alter_table = OFF; PRAGMA foreign_keys = ON;');
    }
  }
}
