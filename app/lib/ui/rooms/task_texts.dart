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

final _hoursInTitle = RegExp(
  r'\s*\b\d{1,2}(?:h\d{0,2})?\s*-\s*(?:\d{1,2}(?:h\d{0,2})?)?$',
);
final _weekend = RegExp(r'\bweek-?end\b', caseSensitive: false);

String _hour(String time) {
  final hour = int.parse(time.substring(0, 2));
  final minutes = time.substring(3);
  return minutes == '00' ? '$hour' : '${hour}h$minutes';
}

/// « 14-18 », « 9h30-17 »; null for a meeting of whole days, or of several.
String? meetingHours(Meeting meeting) {
  final (from, to) = (meeting.startsAt, meeting.endsAt);
  if (from == null || to == null || meeting.toDay.isAfter(meeting.fromDay)) {
    return null;
  }
  // One until midnight ends at 24, not at 0.
  return '${_hour(from)}-${to == '00:00' ? '24' : _hour(to)}';
}

/// « Réunion », « CU », « WE de Pâques », « Souper Fleur Rouge »: its title without the hours it
/// repeats, a souper under the name of its section.
String meetingLabel(Meeting meeting) {
  if (meeting.souperOf case final section?) return 'Souper ${section.name}';
  final title = meeting.title ?? 'Réunion sans titre';
  final bare = meeting.startsAt == null
      ? title
      : title.replaceFirst(_hoursInTitle, '');
  // Nothing but hours: a meeting, as the calendar is the meetings'.
  return (bare.isEmpty ? 'Réunion' : bare).replaceAll(_weekend, 'WE');
}

/// What the list says of a meeting after its label: « 14-18 », « du 26/03/2099 au 29/03/2099 »,
/// and whom it is for.
String meetingDetail(Meeting meeting) => [
  ?meetingHours(meeting),
  if (meeting.toDay.isAfter(meeting.fromDay))
    'du ${frDate(meeting.fromDay)} au ${frDate(meeting.toDay)}',
  if (meeting.forLeaders) 'pour les chefs',
].join(' · ');
