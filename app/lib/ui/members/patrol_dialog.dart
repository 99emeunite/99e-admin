import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../scope.dart';

/// Makes a sizaine or a patrouille of [section] in a scout year among its animés [led], or changes
/// the name and the animés of the one called [name], or dissolves it. Pops true once done.
class PatrolDialog extends StatefulWidget {
  const PatrolDialog({
    super.key,
    required this.section,
    required this.yearId,
    required this.led,
    this.name,
  });

  final Section section;
  final int yearId;
  final List<Person> led;
  final String? name;

  @override
  State<PatrolDialog> createState() => _PatrolDialogState();
}

class _PatrolDialogState extends State<PatrolDialog> with SavesForm {
  late final _name = TextEditingController(text: widget.name);
  late final _ids = {
    for (final p in widget.led)
      if (widget.name != null && p.patrol == widget.name) p.id,
  };
  late final _kind = widget.section.branch.patrol!.toLowerCase();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _define(String name, List<int> personIds) => save(
    () => context.readApp.definePatrol(
      widget.section.id,
      yearId: widget.yearId,
      from: widget.name,
      name: name,
      personIds: personIds,
    ),
  );

  Future<void> _dissolve(String name) async {
    final sure = await confirm(
      context,
      title: 'Supprimer la $_kind $name ?',
      message: 'Ses animés restent dans la section, sans $_kind.',
      action: 'Supprimer',
    );
    if (sure && mounted) await _define(name, const []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = _name.text.trim();
    return FormDialog(
      title: widget.name == null ? 'Nouvelle $_kind' : 'Modifier la $_kind',
      save: busy || name.isEmpty || _ids.isEmpty
          ? null
          : () => _define(name, [..._ids]),
      children: [
        if (error case final error?) FormError(error),
        TextField(
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nom'),
          onChanged: (_) => setState(() {}),
        ),
        Text('Animés (${_ids.length})', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final p in widget.led)
              FilterChip(
                label: Text(switch (p.patrol) {
                  final other? when other != widget.name =>
                    '${p.name} · $other',
                  _ => p.name,
                }),
                selected: _ids.contains(p.id),
                onSelected: (on) =>
                    setState(() => on ? _ids.add(p.id) : _ids.remove(p.id)),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Un animé coché quitte la $_kind où il était. Le prochain import de Desk garde ce que tu définis ici, sauf pour un animé dont la $_kind a changé dans Desk entre-temps.',
          style: theme.textTheme.bodySmall,
        ),
        if (widget.name case final name?) ...[
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : () => _dissolve(name),
              child: Text('Supprimer la $_kind'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Puts [person], an animé, in one of the [patrols] of their section, in a new one or in none. Pops
/// true once done.
class PersonPatrolDialog extends StatefulWidget {
  const PersonPatrolDialog({
    super.key,
    required this.person,
    required this.membership,
    required this.yearId,
    required this.patrols,
  });

  final Person person;
  final Membership membership;
  final int yearId;
  final List<String> patrols;

  @override
  State<PersonPatrolDialog> createState() => _PersonPatrolDialogState();
}

class _PersonPatrolDialogState extends State<PersonPatrolDialog>
    with SavesForm {
  final _name = TextEditingController();
  late var _patrol = widget.membership.patrol;
  late var _new = widget.patrols.isEmpty;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Widget _choice(String label, bool selected, VoidCallback choose) =>
      ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(choose),
      );

  @override
  Widget build(BuildContext context) {
    final kind = widget.membership.branch.patrol!;
    final typed = _name.text.trim();
    return AlertDialog(
      title: Text('$kind de ${widget.person.firstName}'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error case final error?) FormError(error),
          if (widget.patrols.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final patrol in widget.patrols)
                  _choice(patrol, !_new && patrol == _patrol, () {
                    _new = false;
                    _patrol = patrol;
                  }),
                _choice('Aucune', !_new && _patrol == null, () {
                  _new = false;
                  _patrol = null;
                }),
                _choice('Nouvelle…', _new, () => _new = true),
              ],
            ),
          if (_new) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              autofocus: true,
              maxLength: 60,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Nom de la ${kind.toLowerCase()}',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: busy || (_new && typed.isEmpty)
              ? null
              : () => save(
                  () => context.readApp.setPatrol(
                    widget.membership.sectionId,
                    widget.person.id,
                    _new ? typed : _patrol,
                    yearId: widget.yearId,
                  ),
                ),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
