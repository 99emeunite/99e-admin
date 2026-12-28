import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';

/// What whoever plans a task or changes it reads of the notifications (`CORRECTING_MS`,
/// server/tasks.js).
const toldLater =
    'Les sections concernées reçoivent une notification une demi-heure après ton dernier changement de la tâche : d’ici là, tu peux encore corriger.';

String _hours(Task task) =>
    task.startsAt == null ? '' : ', de ${task.startsAt} à ${task.endsAt}';

/// « Le lundi, de 18:00 à 20:00 », « N’importe quel jour »; for a task whose [turns] all have the
/// same days, those.
String taskWhen(Task task, List<TaskTurn> turns) {
  final first = turns.first;
  if (turns.every(
    (t) => t.fromDay == first.fromDay && t.toDay == first.toDay,
  )) {
    return turnWhen(task, first);
  }
  return '${task.weekday == null ? 'N’importe quel jour' : 'Le ${frWeekday(task.weekday!)}'}${_hours(task)}';
}

/// « Lundi 05/01/2099 » for a turn of one day, « Un lundi, du 05/01/2099 au 26/01/2099 » or
/// « Une fois, du 01/03/2099 au 31/03/2099 » for one to do once among several; then its task's hours.
String turnWhen(Task task, TaskTurn turn) {
  if (DateUtils.isSameDay(turn.fromDay, turn.toDay)) {
    return '${frDayDate(turn.fromDay)}${_hours(task)}';
  }
  final once = turn.weekday == null
      ? 'Une fois'
      : 'Un ${frWeekday(turn.weekday!)}';
  return '$once, du ${frDate(turn.fromDay)} au ${frDate(turn.toDay)}${_hours(task)}';
}
