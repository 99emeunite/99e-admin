import { HttpError, int, str } from './http.js';
import { tx } from './db.js';
import { belgianNow, EVENT_COLORS } from './calendar.js';
import { readRichText, richTextJson } from './rich-text.js';
import { roomRights } from './rooms.js';

// The app draws them (app/lib/ui/tasks/task_icons.dart).
const ICONS = [
  'broom', 'trash', 'recycle', 'sprayBottle', 'toilet', 'toiletPaper', 'shower', 'washingMachine', 'forkKnife', 'cookingPot', 'beerBottle', 'shoppingCart',
  'package', 'tent', 'campfire', 'axe', 'tree', 'plant', 'shovel', 'wrench', 'hammer', 'paintBrush', 'lightbulb', 'thermometer', 'drop', 'key', 'door',
];

export const fixedTaskJson = (f) => ({ id: f.id, name: f.name, icon: f.icon, color: f.color, description: richTextJson(f.description) });
export const fixedTasks = (db) => db.prepare('SELECT id, name, icon, color, description FROM fixed_tasks ORDER BY name COLLATE NOCASE').all().map(fixedTaskJson);

/** The tasks whoever plans them defines, each with its icon and its colour, to pick one when planning (tasks.js). */
export function addFixedTaskRoutes(r, db, calendar) {
  const mustPlan = (ctx) => {
    if (!roomRights(db, ctx.user).decides) throw new HttpError(403, 'forbidden');
  };
  const readId = (ctx) => int(ctx.params.id, 1, Number.MAX_SAFE_INTEGER, 'id');
  const read = (body, id = 0) => {
    const { name: given, icon, color, description = null } = body;
    const name = str(given, { min: 1, max: 60, field: 'name' });
    if (!ICONS.includes(icon)) throw new HttpError(400, 'invalid', { field: 'icon' });
    if (!EVENT_COLORS.includes(color)) throw new HttpError(400, 'invalid', { field: 'color' });
    if (db.prepare('SELECT 1 FROM fixed_tasks WHERE name = ? AND id <> ?').get(name, id)) throw new HttpError(409, 'fixed_task_name_taken');
    return { name, icon, color, description: readRichText(description, 'description') };
  };
  const changed = (id) =>
    db
      .prepare('UPDATE task_turns SET calendar_due = calendar_due + 1 WHERE removed = 0 AND to_day >= ? AND task_id IN (SELECT id FROM tasks WHERE fixed_task_id = ?)')
      .run(belgianNow().slice(0, 10), id);

  r.add('POST', '/api/fixed-tasks', (ctx) => {
    mustPlan(ctx);
    const { name, icon, color, description } = read(ctx.body);
    const fixed = db
      .prepare('INSERT INTO fixed_tasks (name, icon, color, description, created_at) VALUES (?, ?, ?, ?, ?) RETURNING id, name, icon, color, description')
      .get(name, icon, color, description, Date.now());
    return { status: 201, body: fixedTaskJson(fixed) };
  });
  r.add('PATCH', '/api/fixed-tasks/:id', (ctx) => {
    mustPlan(ctx);
    const id = readId(ctx);
    const { name, icon, color, description } = read(ctx.body, id);
    const fixed = tx(db, () => {
      const before = db.prepare('SELECT name, color FROM fixed_tasks WHERE id = ?').get(id);
      if (!before) throw new HttpError(404, 'not_found');
      db.prepare('UPDATE tasks SET name = ?, description = ? WHERE fixed_task_id = ?').run(name, description, id);
      if (name !== before.name || color !== before.color) changed(id);
      return db
        .prepare('UPDATE fixed_tasks SET name = ?, icon = ?, color = ?, description = ? WHERE id = ? RETURNING id, name, icon, color, description')
        .get(name, icon, color, description, id);
    });
    calendar.sendLater();
    return fixedTaskJson(fixed);
  });
  r.add('DELETE', '/api/fixed-tasks/:id', (ctx) => {
    mustPlan(ctx);
    const id = readId(ctx);
    tx(db, () => {
      changed(id);
      if (!db.prepare('DELETE FROM fixed_tasks WHERE id = ?').run(id).changes) throw new HttpError(404, 'not_found');
    });
    calendar.sendLater();
    return { ok: true };
  });
}
