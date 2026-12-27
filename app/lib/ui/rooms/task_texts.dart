import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../messages.dart';

String _hours(Task task) =>
    task.startsAt == null ? '' : ', de ${task.startsAt} à ${task.endsAt}';

/// « Le lundi, de 18:00 à 20:00 », « N’importe quel jour ».
String taskWhen(Task task) =>
    '${task.weekday == null ? 'N’importe quel jour' : 'Le ${frWeekday(task.weekday!)}'}${_hours(task)}';

/// « Lundi 05/01/2099 » for a turn of one day, « Un lundi, du 05/01/2099 au 26/01/2099 » or
/// « Une fois, du 01/03/2099 au 31/03/2099 » for one to do once among several; then its task's hours.
String turnWhen(Task task, TaskTurn turn) {
  if (DateUtils.isSameDay(turn.fromDay, turn.toDay)) {
    return '${frDayDate(turn.fromDay)}${_hours(task)}';
  }
  final once = task.weekday == null
      ? 'Une fois'
      : 'Un ${frWeekday(task.weekday!)}';
  return '$once, du ${frDate(turn.fromDay)} au ${frDate(turn.toDay)}${_hours(task)}';
}

String meetingTitle(Meeting meeting) => meeting.title ?? 'Réunion sans titre';

/// « Réunion, de 14:00 à 17:00 », « Hike, jusqu’au 01/02/2099 ».
String meetingText(Meeting meeting) {
  final title = meetingTitle(meeting);
  return meeting.toDay.isAfter(meeting.fromDay)
      ? '$title, jusqu’au ${frDate(meeting.toDay)}'
      : meeting.startsAt == null
      ? title
      : '$title, de ${meeting.startsAt} à ${meeting.endsAt}';
}
