import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/search.dart';
import 'dialogs.dart';
import 'icons.dart';
import 'members/section_screen.dart';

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

  bool _sameEmail(PersonSummary p) =>
      widget.email != null &&
      p.email?.toLowerCase() == widget.email!.toLowerCase();

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final p in widget.people)
        if (matches([p.name, ?p.totem, ?p.cubTotem].join(' '), _query)) p,
    ]..sort((a, b) => (_sameEmail(a) ? 0 : 1) - (_sameEmail(b) ? 0 : 1));
    return ScreenDialog(
      title: widget.title,
      actions: [
        if (widget.noPerson case final label?)
          TextButton(
            onPressed: () => Navigator.pop(context, NoPerson()),
            child: Text(label),
          ),
      ],
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.intro),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Rechercher',
                prefixIcon: AppIcon(AppIcons.magnifyingGlass),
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
                            title: NameWithTotem(
                              p.name,
                              bothTotems(p.totem, p.cubTotem),
                            ),
                            subtitle: Text(
                              [
                                if (_sameEmail(p)) 'Même adresse e-mail',
                                if (p.invited) 'Invitation en attente',
                                ...p.sections,
                              ].join(' · '),
                            ),
                            trailing: p.id == widget.selectedId
                                ? const Icon(LineIcons.check)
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
    );
  }
}
