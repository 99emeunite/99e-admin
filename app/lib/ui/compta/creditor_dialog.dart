import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../person_picker.dart';
import '../scope.dart';

String _details(Creditor c) => [
  if (c.personId != null) 'Membre de l’unité',
  ?c.email,
  if (c.iban case final iban?) spaced(iban),
].join(' · ');

/// The unit's creditors with a search box, each to choose or edit, and a way to add one; pops the
/// one chosen. [changed] hears of each creditor added or edited.
class CreditorPicker extends StatefulWidget {
  const CreditorPicker({
    super.key,
    required this.creditors,
    this.selectedId,
    required this.changed,
  });

  final List<Creditor> creditors;
  final int? selectedId;
  final void Function(Creditor creditor) changed;

  @override
  State<CreditorPicker> createState() => _CreditorPickerState();
}

class _CreditorPickerState extends State<CreditorPicker> {
  late final _creditors = [...widget.creditors];
  var _query = '';

  Future<Creditor?> _edit([Creditor? creditor]) async {
    final saved = await showDialog<Creditor>(
      context: context,
      builder: (_) => CreditorDialog(
        creditor: creditor,
        takenPersonIds: {for (final c in _creditors) ?c.personId},
      ),
    );
    if (saved == null) return null;
    widget.changed(saved);
    setState(() {
      _creditors.removeWhere((c) => c.id == saved.id);
      _creditors.add(saved);
    });
    return saved;
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final c in _creditors)
        if (c.name.toLowerCase().contains(query)) c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return AlertDialog(
      title: const Text('Créditeur'),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Celui qui a avancé la dépense à la place de la section, et que la section rembourse.',
            ),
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
                      child: Text('Aucun créditeur ne correspond.'),
                    )
                  : ListView(
                      children: [
                        for (final c in shown)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            selected: c.id == widget.selectedId,
                            title: Text(c.name),
                            subtitle: Text(_details(c)),
                            trailing: IconButton(
                              tooltip: 'Modifier ${c.name}',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _edit(c),
                            ),
                            onTap: () => Navigator.pop(context, c),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final added = await _edit();
            if (added != null && context.mounted) {
              Navigator.pop(context, added);
            }
          },
          child: const Text('Nouveau créditeur'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }
}

/// Adds a creditor, one of the unit's members or someone from outside, or edits [creditor]; pops
/// the creditor saved. [takenPersonIds]: the members already creditors.
class CreditorDialog extends StatefulWidget {
  const CreditorDialog({
    super.key,
    this.creditor,
    required this.takenPersonIds,
  });

  final Creditor? creditor;
  final Set<int> takenPersonIds;

  @override
  State<CreditorDialog> createState() => _CreditorDialogState();
}

class _CreditorDialogState extends State<CreditorDialog> {
  late var _member = widget.creditor == null;
  PersonSummary? _person;
  late final _name = TextEditingController(text: widget.creditor?.name);
  late final _email = TextEditingController(text: widget.creditor?.email);
  late final _iban = TextEditingController(
    text: widget.creditor?.iban == null ? '' : spaced(widget.creditor!.iban!),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _email, _iban]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickMember() async {
    final app = context.readApp;
    try {
      final people = await app.unitMembers();
      if (!mounted) return;
      final picked = await showDialog<PersonChoice>(
        context: context,
        builder: (_) => PersonPicker(
          title: 'Choisir un membre',
          intro:
              'Son nom et son adresse e-mail sont repris ; vous pouvez les changer.',
          people: [
            for (final p in people)
              if (!widget.takenPersonIds.contains(p.id)) p,
          ],
          selectedId: _person?.id,
        ),
      );
      if (picked is PickedPerson) {
        setState(() {
          _person = picked.person;
          _name.text = picked.person.name;
          _email.text = picked.person.email ?? '';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final app = context.readApp;
    final name = _name.text.trim();
    final email = _email.text.trim().isEmpty ? null : _email.text.trim();
    final iban = _iban.text.trim().isEmpty ? null : _iban.text.trim();
    try {
      final saved = switch (widget.creditor) {
        null => await app.addCreditor(
          personId: _member ? _person!.id : null,
          name: name,
          email: email,
          iban: iban,
        ),
        final c => await app.updateCreditor(
          c.id,
          name: name,
          email: email,
          iban: iban,
        ),
      };
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final creditor = widget.creditor;
    final ready =
        !_busy &&
        _name.text.trim().isNotEmpty &&
        (creditor != null || !_member || _person != null);
    return AlertDialog(
      title: Text(
        creditor == null ? 'Nouveau créditeur' : 'Modifier le créditeur',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (creditor == null) ...[
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Membre de l’unité')),
                ButtonSegment(value: false, label: Text('Externe')),
              ],
              selected: {_member},
              onSelectionChanged: (s) => setState(() => _member = s.single),
            ),
            if (_member)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_search_outlined),
                title: Text(_person?.name ?? 'Choisir un membre'),
                subtitle: _person == null
                    ? null
                    : const Text('Toucher pour en choisir un autre'),
                onTap: _pickMember,
              ),
          ] else if (creditor.personId != null)
            const Text('Membre de l’unité'),
          TextField(
            controller: _name,
            maxLength: 80,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Nom'),
            onChanged: (_) => setState(() {}),
          ),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Adresse e-mail (facultative)',
            ),
          ),
          TextField(
            controller: _iban,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'IBAN (facultatif)',
              hintText: 'BE00 0000 0000 0000',
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: ready ? _save : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
