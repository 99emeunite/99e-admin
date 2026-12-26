import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../members/section_screen.dart';
import '../messages.dart';
import '../person_picker.dart';
import '../scope.dart';

String _details(Counterparty c) => [
  if (c.personId != null) 'Membre de l’unité',
  ?c.email,
  if (c.iban case final iban?) spaced(iban),
].join(' · ');

/// « créditeur » for an expense, « débiteur » for an income.
String counterpartyRole(CategoryKind kind) =>
    kind == CategoryKind.expense ? 'créditeur' : 'débiteur';

String _capitalized(String s) => s[0].toUpperCase() + s.substring(1);

/// Whether [saved] is [c], or the member [c] stood for before they were in the unit's list.
bool savedAs(Counterparty c, Counterparty saved) =>
    c.id == null ? c.personId == saved.personId : c.id == saved.id;

/// The unit's creditors, or its debtors, with the section's by default, with a search box, each to
/// choose or edit, and a way to add one; pops the one chosen as the creditor of an expense or the
/// debtor of an income, added to the unit's list if it was not yet. [changed] hears of each
/// counterparty added or edited.
class CounterpartyPicker extends StatefulWidget {
  const CounterpartyPicker({
    super.key,
    required this.kind,
    required this.yearId,
    required this.counterparties,
    required this.totems,
    this.selectedId,
    this.supplier = false,
    this.suggestedName,
    required this.changed,
  });

  final CategoryKind kind;

  /// Whose members may be chosen.
  final int yearId;
  final List<Counterparty> counterparties;

  /// As in [SectionBooks].
  final Map<int, List<String>> totems;
  final int? selectedId;

  /// The creditor chosen is who invoiced the section; [suggestedName] is what was read of a new
  /// one's name.
  final bool supplier;
  final String? suggestedName;
  final void Function(Counterparty counterparty) changed;

  @override
  State<CounterpartyPicker> createState() => _CounterpartyPickerState();
}

class _CounterpartyPickerState extends State<CounterpartyPicker> {
  late final _counterparties = [...widget.counterparties];
  var _query = '';
  String? _error;

  void _saved(Counterparty saved) {
    widget.changed(saved);
    setState(() {
      _counterparties.removeWhere((c) => savedAs(c, saved));
      _counterparties.add(saved);
    });
  }

  Future<void> _choose(Counterparty counterparty) async {
    if (counterparty.id != null) {
      Navigator.pop(context, counterparty);
      return;
    }
    setState(() => _error = null);
    try {
      final saved = await context.readApp.addCounterparty(
        kind: widget.kind,
        personId: counterparty.personId,
        name: counterparty.name,
        email: counterparty.email,
      );
      _saved(saved);
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<Counterparty?> _edit([Counterparty? counterparty]) async {
    final saved = await showDialog<Counterparty>(
      context: context,
      builder: (_) => CounterpartyDialog(
        kind: widget.kind,
        yearId: widget.yearId,
        counterparty: counterparty,
        supplier: widget.supplier,
        suggestedName: widget.suggestedName,
        takenPersonIds: {for (final c in _counterparties) ?c.personId},
      ),
    );
    if (saved != null) _saved(saved);
    return saved;
  }

  String get _role =>
      widget.supplier ? 'fournisseur' : counterpartyRole(widget.kind);

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final c in _counterparties)
        if (matches([c.name, ...?widget.totems[c.personId]].join(' '), _query))
          c,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return ScreenDialog(
      title: _capitalized(_role),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.supplier
                  ? 'Celui qui a établi la facture, et que la section paie.'
                  : widget.kind == CategoryKind.expense
                  ? 'Celui qui a avancé la dépense à la place de la section, et que la section rembourse.'
                  : 'Celui qui doit la recette à la section, et la lui paie.',
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Rechercher',
                prefixIcon: DuoIcon(DuoIcons.magnifyingGlass),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const DuoIcon(DuoIcons.userPlus),
                label: Text('Nouveau $_role'),
                onPressed: () async {
                  final added = await _edit();
                  if (added != null && context.mounted) {
                    Navigator.pop(context, added);
                  }
                },
              ),
            ),
            if (_error != null)
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            Expanded(
              child: shown.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text('Personne ne correspond.'),
                    )
                  : ListView(
                      children: [
                        for (final c in shown)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            selected: c.id != null && c.id == widget.selectedId,
                            title: NameWithTotem(
                              c.name,
                              widget.totems[c.personId]?.join(' · '),
                            ),
                            subtitle: Text(_details(c)),
                            trailing: IconButton(
                              tooltip: 'Modifier ${c.name}',
                              icon: const DuoIcon(DuoIcons.pencilSimple),
                              onPressed: () => _edit(c),
                            ),
                            onTap: () => _choose(c),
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

/// Adds a creditor or a debtor, one of the unit's members or someone from outside, or edits
/// [counterparty], adding them if they were not yet in the unit's list; pops the counterparty saved.
/// [takenPersonIds]: the members already in its list.
class CounterpartyDialog extends StatefulWidget {
  const CounterpartyDialog({
    super.key,
    required this.kind,
    required this.yearId,
    this.counterparty,
    this.supplier = false,
    this.suggestedName,
    required this.takenPersonIds,
  });

  final CategoryKind kind;
  final int yearId;
  final Counterparty? counterparty;

  /// As in [CounterpartyPicker]: a new one is from outside the unit.
  final bool supplier;
  final String? suggestedName;
  final Set<int> takenPersonIds;

  @override
  State<CounterpartyDialog> createState() => _CounterpartyDialogState();
}

class _CounterpartyDialogState extends State<CounterpartyDialog> {
  late var _member = widget.counterparty == null && !widget.supplier;
  PersonSummary? _person;
  late final _name = TextEditingController(
    text: widget.counterparty?.name ?? widget.suggestedName,
  );
  late final _email = TextEditingController(text: widget.counterparty?.email);
  late final _iban = TextEditingController(
    text: widget.counterparty?.iban == null
        ? ''
        : spaced(widget.counterparty!.iban!),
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
      final people = await app.unitMembers(widget.yearId);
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
      final saved = switch (widget.counterparty) {
        Counterparty(:final id?) => await app.updateCounterparty(
          id,
          name: name,
          email: email,
          iban: iban,
        ),
        final c => await app.addCounterparty(
          kind: widget.kind,
          personId: c?.personId ?? (_member ? _person!.id : null),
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
    final counterparty = widget.counterparty;
    final ready =
        !_busy &&
        _name.text.trim().isNotEmpty &&
        (counterparty != null || !_member || _person != null);
    final role = widget.supplier
        ? 'fournisseur'
        : counterpartyRole(widget.kind);
    return FormDialog(
      title: counterparty == null ? 'Nouveau $role' : 'Modifier le $role',
      save: ready ? _save : null,
      children: [
        if (counterparty == null && !widget.supplier) ...[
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
              leading: const DuoIcon(DuoIcons.userList),
              title: Text(_person?.name ?? 'Choisir un membre'),
              subtitle: _person == null
                  ? null
                  : const Text('Toucher pour en choisir un autre'),
              onTap: _pickMember,
            ),
        ] else if (counterparty?.personId != null)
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
    );
  }
}
