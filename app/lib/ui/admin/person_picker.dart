import 'package:flutter/material.dart';

import '../../core/models.dart';

sealed class PersonChoice {}

class PickedPerson extends PersonChoice {
  PickedPerson(this.person);

  final PersonSummary person;
}

class NoPerson extends PersonChoice {}

/// [people] with a search box, those whose e-mail is [email] first. [noPerson], when given, labels
/// the button that chooses no one.
class PersonPicker extends StatefulWidget {
  const PersonPicker({
    super.key,
    required this.title,
    required this.intro,
    required this.people,
    this.email,
    this.selectedId,
    this.noPerson,
  });

  final String title;
  final String intro;
  final List<PersonSummary> people;
  final String? email;
  final int? selectedId;
  final String? noPerson;

  @override
  State<PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<PersonPicker> {
  var _query = '';

  String _plain(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[àâä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[îï]'), 'i')
      .replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u')
      .replaceAll('ç', 'c');

  bool _sameEmail(PersonSummary p) =>
      widget.email != null &&
      p.email?.toLowerCase() == widget.email!.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final query = _plain(_query.trim());
    final shown = [
      for (final p in widget.people)
        if (_plain('${p.name} ${p.totem ?? ''}').contains(query)) p,
    ]..sort((a, b) => (_sameEmail(a) ? 0 : 1) - (_sameEmail(b) ? 0 : 1));
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.intro),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Rechercher',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Expanded(
              child: shown.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text('Aucun membre libre ne correspond.'),
                    )
                  : ListView(
                      children: [
                        for (final p in shown)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            selected: p.id == widget.selectedId,
                            title: Text(
                              p.totem == null
                                  ? p.name
                                  : '${p.name} · ${p.totem}',
                            ),
                            subtitle: Text(
                              [
                                if (_sameEmail(p)) 'Même adresse e-mail',
                                if (p.invited) 'Invitation en attente',
                                ...p.sections,
                              ].join(' · '),
                            ),
                            trailing: p.id == widget.selectedId
                                ? const Icon(Icons.check)
                                : null,
                            onTap: () =>
                                Navigator.pop(context, PickedPerson(p)),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.noPerson case final label?)
          TextButton(
            onPressed: () => Navigator.pop(context, NoPerson()),
            child: Text(label),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }
}
