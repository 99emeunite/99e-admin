import '../../core/models.dart';
import '../messages.dart';

final _hoursInTitle = RegExp(
  r'\s*\b\d{1,2}(?:h\d{0,2})?\s*-\s*(?:\d{1,2}(?:h\d{0,2})?)?$',
);
final _weekend = RegExp(r'\bweek-?end\b', caseSensitive: false);

String _hour(String time) {
  final hour = int.parse(time.substring(0, 2));
  final minutes = time.substring(3);
  return minutes == '00' ? '$hour' : '${hour}h$minutes';
}

/// « 14-18 », « 9h30-17 » for the hours of a day [from] « 14:00 » [to] « 18:00 ».
String shortHours(String from, String to) =>
    // Until midnight ends at 24, not at 0.
    '${_hour(from)}-${to == '00:00' ? '24' : _hour(to)}';

/// Null for a meeting of whole days, or of several.
String? meetingHours(Meeting meeting) {
  final from = meeting.startsAt;
  if (from == null || meeting.toDay.isAfter(meeting.fromDay)) return null;
  return shortHours(from, meeting.endsAt!);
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
  if (meeting.forLeaders) 'pour les animateurs',
].join(' · ');
