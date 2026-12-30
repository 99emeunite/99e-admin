import '../../core/models.dart';
import '../camps/camp_dialogs.dart' show campDayLabel;
import '../planning/meeting_texts.dart';

/// « A », « A et B », « A, B et C ».
String _listed(List<String> names) => names.length < 2
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';

/// What a title says of the sections [chosen] among [sections]: nothing for those an activity is
/// usually for, « (sauf …) » for most of them, « (avec …) » for more than them, their names
/// otherwise, which a souper goes by: « Souper Rangers ».
String _forSections(
  ActivityKind kind,
  List<ScheduleSection> sections,
  Set<int> chosen,
) {
  final usual = {
    for (final s in sections)
      if (s.usual) s.id,
  };
  final missing = usual.difference(chosen);
  final more = chosen.difference(usual);
  if (chosen.isEmpty || (missing.isEmpty && more.isEmpty)) return '';
  String names(Set<int> ids) => _listed([
    for (final s in sections)
      if (ids.contains(s.id)) s.name,
  ]);
  if (missing.isEmpty) return ' (avec ${names(more)})';
  if (more.isEmpty && missing.length < chosen.length) {
    return ' (sauf ${names(missing)})';
  }
  return kind == ActivityKind.souper
      ? ' ${names(chosen)}'
      : ' (${names(chosen)})';
}

/// The title an activity has unless the unit staff writes another: « Réunion 14-18 », « Weekend
/// (sauf Rangers) », « Grand camp (Baladins) », « Souper Rangers ». Null for an activity of another kind, which only
/// its own title tells.
String? activityTitle(
  ActivityKind kind, {
  required String? startsAt,
  required String? endsAt,
  required List<ScheduleSection> sections,
  required Set<int> sectionIds,
}) {
  if (kind == ActivityKind.other) return null;
  final hours = kind == ActivityKind.meeting && startsAt != null
      ? ' ${shortHours(startsAt, endsAt!)}'
      : '';
  return '${kind.label}$hours${_forSections(kind, sections, sectionIds)}';
}

/// « dim. 04/10 · 14:00 – 18:00 », « du ven. 16/10 au dim. 18/10 », « du jeu. 01/07 à 10:00 au
/// sam. 10/07 à 09:00 ».
String scheduleWhen(
  DateTime fromDay,
  DateTime toDay,
  String? startsAt,
  String? endsAt,
) {
  if (fromDay == toDay) {
    return [
      campDayLabel(fromDay),
      if (startsAt != null) '$startsAt – $endsAt',
    ].join(' · ');
  }
  return startsAt == null
      ? 'du ${campDayLabel(fromDay)} au ${campDayLabel(toDay)}'
      : 'du ${campDayLabel(fromDay)} à $startsAt au ${campDayLabel(toDay)} à $endsAt';
}

/// The names of those of [sections] an activity is for, when they are not those it is usually
/// for; null otherwise.
String? unusualSections(ScheduleActivity a, List<ScheduleSection> sections) {
  final chosen = a.sectionIds.toSet();
  final usual = {
    for (final s in sections)
      if (s.usual) s.id,
  };
  if (chosen.length == usual.length && chosen.containsAll(usual)) return null;
  return _listed([
    for (final s in sections)
      if (chosen.contains(s.id)) s.name,
  ]);
}
