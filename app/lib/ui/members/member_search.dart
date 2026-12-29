import '../../core/models.dart';
import '../../core/search.dart';
import '../messages.dart';
import 'section_screen.dart';

/// Whether [p]'s card holds every word of [query] in its fields: their name, their totem and their
/// louveteau totem, their sizaine or patrouille and their year in the section listed, their birth date, their e-mail address, their phones, and who each of their
/// contacts is, with their e-mail address and phones. Not their address.
bool cardMatches(Person p, String query) => matches(
  [
    p.name,
    p.totem,
    p.cubTotem?.name,
    p.patrol,
    if (p.sectionYear case final sectionYear?) sectionYearText(sectionYear),
    if (p.birthDate case final born?) frDate(born),
    p.email,
    ..._asTyped(p.mobile),
    ..._asTyped(p.phone),
    for (final c in p.contacts) ...[
      c.title,
      c.email,
      ..._asTyped(c.mobile),
      ..._asTyped(c.phone),
    ],
  ].whereType<String>().join(' '),
  query,
);

/// A phone number as Desk writes it, then as one may type it in one word: from its zero, from +32
/// or from 0032.
List<String> _asTyped(String? number) {
  if (number == null) return const [];
  final own = number
      .replaceAll(RegExp(r'\D'), '')
      .replaceFirst(RegExp(r'^(00)?32(?=\d{8,})'), '')
      .replaceFirst(RegExp(r'^0+'), '');
  return [number, '0$own', '+32$own', '0032$own'];
}
