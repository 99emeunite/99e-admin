import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../icons.dart';
import '../messages.dart';

/// Whether [p]'s card holds every word of [query] in its fields: their name, their totem and their
/// louveteau totem, their birth date, their e-mail address, their phones, and who each of their
/// contacts is, with their e-mail address and phones. Not their address.
bool cardMatches(Person p, String query) => matches(
  [
    p.name,
    p.totem,
    p.cubTotem?.name,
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

/// Where a search among members is typed; [onChanged] also once it is cleared.
class MemberSearchField extends StatelessWidget {
  const MemberSearchField(
    this.controller, {
    super.key,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    decoration: InputDecoration(
      labelText: 'Rechercher un membre',
      prefixIcon: const DuoIcon(DuoIcons.magnifyingGlass),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Effacer',
              icon: const Icon(LineIcons.x),
              onPressed: () {
                controller.clear();
                onChanged();
              },
            ),
    ),
    onChanged: (_) => onChanged(),
  );
}
