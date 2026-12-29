import 'package:material_ui/material_ui.dart';

import '../core/models.dart';

// No section has an empty name.
const _everySection = '';

enum MemberRole {
  all('Tous'),
  led('Animés'),
  leaders('Animateurs');

  const MemberRole(this.label);

  final String label;

  bool shows(SectionMember m) => switch (this) {
    all => true,
    led => !m.leader,
    leaders => m.leader,
  };
}

/// Those ticked among [members] in a [MembersField], and what it shows: at first, those of
/// [section], or of every section when none of [members] is in it.
class MembersChoice {
  MembersChoice(this.members, {String? section, this.role = MemberRole.all}) {
    if (sections.contains(section)) this.section = section!;
  }

  final List<SectionMember> members;
  late final sections = {for (final m in members) m.sectionName};
  var section = _everySection;
  MemberRole role;

  /// By person: whoever is ticked in several sections counts once.
  final ids = <int>{};

  List<SectionMember> get shown => [
    for (final m in members)
      if ((section == _everySection || m.sectionName == section) &&
          role.shows(m))
        m,
  ];

  /// How many are ticked that the filters leave out.
  int get hidden => ids.difference({for (final m in shown) m.id}).length;
}

/// Ticks members of the unit one by one, or a whole section, sizaine or patrouille at once, filtered
/// by section and by role.
class MembersField extends StatelessWidget {
  const MembersField(this.choice, {super.key, required this.onChanged});

  final MembersChoice choice;

  /// Once [choice] is no longer the one shown.
  final VoidCallback onChanged;

  /// Ticks all of [people] at once, or none.
  Widget _all(String name, List<SectionMember> people, {TextStyle? style}) {
    final chosen = people.where((m) => choice.ids.contains(m.id)).length;
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      tristate: true,
      value: chosen == people.length
          ? true
          : chosen == 0
          ? false
          : null,
      title: Text(name, style: style),
      secondary: Text('$chosen sur ${people.length}'),
      onChanged: (_) {
        final ids = [for (final m in people) m.id];
        chosen == people.length
            ? choice.ids.removeAll(ids)
            : choice.ids.addAll(ids);
        onChanged();
      },
    );
  }

  Widget _section(
    BuildContext context,
    String name,
    List<SectionMember> people,
  ) {
    final groups = byPatrol(people, (m) => m.patrol);
    final divided = groups.any((g) => g.$1 != null);
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _all(name, people),
            for (final (patrol, members) in groups) ...[
              if (divided)
                _all(
                  patrol ?? 'Autres',
                  members,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in members)
                    FilterChip(
                      label: Text(m.name),
                      selected: choice.ids.contains(m.id),
                      onSelected: (on) {
                        on ? choice.ids.add(m.id) : choice.ids.remove(m.id);
                        onChanged();
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = choice.shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (choice.sections.length > 1) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: choice.section,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Section'),
            items: [
              const DropdownMenuItem(
                value: _everySection,
                child: Text('Toutes les sections'),
              ),
              for (final s in choice.sections)
                DropdownMenuItem(value: s, child: Text(s)),
            ],
            onChanged: (s) {
              choice.section = s!;
              onChanged();
            },
          ),
        ],
        if (choice.members.any(MemberRole.led.shows) &&
            choice.members.any(MemberRole.leaders.shows)) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in MemberRole.values)
                ChoiceChip(
                  label: Text(r.label),
                  selected: r == choice.role,
                  onSelected: (_) {
                    choice.role = r;
                    onChanged();
                  },
                ),
            ],
          ),
        ],
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text('Aucun membre ne correspond.'),
          ),
        for (final section in {for (final m in shown) m.sectionName})
          _section(context, section, [
            for (final m in shown)
              if (m.sectionName == section) m,
          ]),
      ],
    );
  }
}
