import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import 'counterparty_dialog.dart';
import 'section_bank_accounts.dart';

// Ids start at 1: a dropdown cannot select null, so 0 stands for « Autre » among the categories and
// for cash among the bank accounts, both sent as null.
const _other = 0;
const _cash = 0;

enum _DueBy { nobody, debtor, members }

class _Line {
  _Line(this.categoryId, [int? amount])
    : amount = TextEditingController(
        text: amount == null ? '' : typedEuros(amount),
      );

  int categoryId;
  final TextEditingController amount;
}

/// Enters an expense or an income of [kind], or edits [entry]; pops true once saved or deleted.
/// A new one starts from what the receipt [from] says: its date, its amount, its name.
/// [branch] is the section's; [categories] are the unit's, of every kind; [bankAccounts] the
/// section's. With [saveForMembers], a new income may be due by several of the section's
/// [members], one each.
/// The entry of a [closed] activity shows all it says, and only its repayment date changes.
class EntryDialog extends StatefulWidget {
  const EntryDialog({
    super.key,
    required this.kind,
    this.entry,
    this.closed = false,
    required this.branch,
    required this.activities,
    required this.categories,
    required this.bankAccounts,
    required this.counterparties,
    required this.members,
    this.from,
    required this.save,
    this.saveForMembers,
    this.delete,
  });

  final CategoryKind kind;
  final Entry? entry;
  final bool closed;
  final Branch branch;
  final List<Activity> activities;
  final List<ComptaCategory> categories;
  final List<BankAccount> bankAccounts;
  final List<Counterparty> counterparties;
  final List<SectionMember> members;
  final ReceiptFields? from;
  final Future<void> Function(EntryFields fields) save;
  final Future<void> Function(EntryFields fields, List<int> personIds)?
  saveForMembers;
  final Future<void> Function()? delete;

  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  late final _fields = widget.entry?.fields;
  late var _date =
      _fields?.date ?? widget.from?.date ?? DateUtils.dateOnly(DateTime.now());
  late final _amount = TextEditingController(
    text: switch (_fields?.amount ?? widget.from?.amount) {
      null => '',
      final amount => typedEuros(amount),
    },
  );
  late int? _activityId =
      _fields?.activityId ??
      (widget.activities.length == 1 ? widget.activities.single.id : null);
  late final _lines = _fields == null
      ? [_Line(_other)]
      : [
          for (final c in _fields.categories)
            _Line(c.categoryId ?? _other, c.amount),
        ];
  late final _description = TextEditingController(
    text: _fields?.description ?? widget.from?.name,
  );
  late final _counterparties = [
    for (final c in widget.counterparties)
      if (c.kind == widget.kind) c,
  ];
  late var _counterpartyId = _fields?.counterpartyId;
  late var _repaidOn = _fields?.repaidOn;
  late var _accountId = _fields == null
      ? widget.bankAccounts.where((a) => a.isDefault).firstOrNull?.id ?? _cash
      : _fields.bankAccountId ?? _cash;
  late var _dueBy = _counterpartyId == null ? _DueBy.nobody : _DueBy.debtor;
  late final _chosen = {
    for (final m in widget.members)
      if (!m.leader) m.id,
  };
  var _busy = false;
  String? _error;

  late final _categories = [
    for (final c in widget.categories)
      if (c.kind == widget.kind) c,
  ];

  @override
  void dispose() {
    for (final c in [_amount, _description]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.amount.dispose();
    }
    super.dispose();
  }

  bool get _expense => widget.kind == CategoryKind.expense;

  /// The amounts of the lines, as the server takes them; null while they do not add up.
  List<EntryLine>? _split(int total) {
    if (_lines.length == 1) {
      return [(categoryId: _orNull(_lines.single.categoryId), amount: total)];
    }
    final split = [
      for (final l in _lines)
        (categoryId: _orNull(l.categoryId), amount: parseCents(l.amount.text)),
    ];
    if (split.any((l) => l.amount == null)) return null;
    final lines = [
      for (final l in split) (categoryId: l.categoryId, amount: l.amount!),
    ];
    return lines.fold(0, (sum, l) => sum + l.amount) == total ? lines : null;
  }

  int? _orNull(int categoryId) => categoryId == _other ? null : categoryId;

  Future<DateTime?> _pick(DateTime initial) => showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  bool get _canChargeMembers =>
      widget.saveForMembers != null && widget.members.isNotEmpty;

  Future<void> _save(Future<void> Function() saving) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await saving();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  Future<void> _delete() async {
    if (!await confirm(
      context,
      title: 'Supprimer ${_expense ? 'cette dépense' : 'cette recette'} ?',
      message:
          '« ${_description.text.trim()} » disparaîtra de la comptabilité de la section.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await widget.delete!();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _pickCounterparty() async {
    final picked = await showDialog<Counterparty>(
      context: context,
      builder: (_) => CounterpartyPicker(
        kind: widget.kind,
        counterparties: _counterparties,
        selectedId: _counterpartyId,
        changed: (c) => setState(() {
          _counterparties.removeWhere((x) => savedAs(x, c));
          _counterparties.add(c);
        }),
      ),
    );
    if (picked != null) setState(() => _counterpartyId = picked.id);
  }

  /// Section by section for the unit staff, whose debtors are the whole unit; the Route's together
  /// (Desk's « Clan Iama »), nobody being its animateur; else the animés, then the animateurs.
  List<(String, List<SectionMember>)> get _memberGroups {
    final sections = {for (final m in widget.members) m.sectionName};
    final groups = sections.length > 1
        ? [
            for (final section in sections)
              (
                section,
                [
                  for (final m in widget.members)
                    if (m.sectionName == section) m,
                ],
              ),
          ]
        : const {Branch.route, Branch.iama}.contains(widget.branch)
        ? [('Membres de la Route', widget.members)]
        : [
            for (final (name, leader) in [
              ('Animés', false),
              ('Animateurs', true),
            ])
              (
                name,
                [
                  for (final m in widget.members)
                    if (m.leader == leader) m,
                ],
              ),
          ];
    return [
      for (final g in groups)
        if (g.$2.isNotEmpty) g,
    ];
  }

  Widget _members(String name, List<SectionMember> people) {
    final chosen = people.where((m) => _chosen.contains(m.id)).length;
    return Card.outlined(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              tristate: true,
              value: chosen == people.length
                  ? true
                  : chosen == 0
                  ? false
                  : null,
              title: Text(name),
              secondary: Text('$chosen sur ${people.length}'),
              onChanged: (_) => setState(() {
                final ids = [for (final m in people) m.id];
                chosen == people.length
                    ? _chosen.removeAll(ids)
                    : _chosen.addAll(ids);
              }),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in people)
                  FilterChip(
                    label: Text(m.name),
                    selected: _chosen.contains(m.id),
                    onSelected: (on) => setState(
                      () => on ? _chosen.add(m.id) : _chosen.remove(m.id),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<DropdownMenuItem<int>> _choices(_Line line) => [
    for (final id in [_other, for (final c in _categories) c.id])
      if (id == line.categoryId || !_lines.any((l) => l.categoryId == id))
        DropdownMenuItem(
          value: id,
          child: Text(
            id == _other
                ? 'Autre'
                : _categories.firstWhere((c) => c.id == id).name,
          ),
        ),
  ];

  Widget _line(_Line line) => Row(
    key: ObjectKey(line),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        flex: 3,
        child: DropdownButtonFormField<int>(
          initialValue: line.categoryId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Catégorie'),
          items: _choices(line),
          onChanged: widget.closed
              ? null
              : (id) => setState(() => line.categoryId = id!),
        ),
      ),
      if (_lines.length > 1) ...[
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            controller: line.amount,
            enabled: !widget.closed,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Montant',
              suffixText: '€',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (!widget.closed)
          IconButton(
            tooltip: 'Retirer cette catégorie',
            icon: const Icon(LineIcons.x),
            onPressed: () {
              setState(() => _lines.remove(line));
              // Its field lets go of it in the frame that removes it.
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => line.amount.dispose(),
              );
            },
          ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = parseCents(_amount.text);
    final split = total == null ? null : _split(total);
    final counterpartyId = _counterpartyId;
    final counterparty = counterpartyId == null
        ? null
        : _counterparties.where((c) => c.id == counterpartyId).firstOrNull;
    final activityId = _activityId;
    final forMembers = _dueBy == _DueBy.members;
    final chosen = _chosen.length;
    final ready =
        !_busy &&
        split != null &&
        activityId != null &&
        _description.text.trim().isNotEmpty &&
        (!forMembers || chosen > 0);
    final unused = [
      for (final id in [_other, for (final c in _categories) c.id])
        if (!_lines.any((l) => l.categoryId == id)) id,
    ];
    final spread = _lines.length > 1
        ? _lines.fold(0, (sum, l) => sum + (parseCents(l.amount.text) ?? 0))
        : null;
    return FormDialog(
      title: widget.entry != null
          ? (_expense ? 'Modifier la dépense' : 'Modifier la recette')
          : (_expense ? 'Nouvelle dépense' : 'Nouvelle recette'),
      save: ready
          ? () {
              final EntryFields fields = (
                date: _date,
                amount: total!,
                activityId: activityId,
                categories: split,
                description: _description.text.trim(),
                counterpartyId: counterpartyId,
                repaidOn: counterpartyId == null ? null : _repaidOn,
                bankAccountId: _accountId == _cash ? null : _accountId,
              );
              _save(
                forMembers
                    ? () => widget.saveForMembers!(fields, [..._chosen])
                    : () => widget.save(fields),
              );
            }
          : null,
      children: [
        if (widget.closed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.lock),
            title: Text(
              'L’activité ${widget.activities.single.name} est clôturée : seule la date de remboursement peut encore changer.',
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const DuoIcon(DuoIcons.calendarBlank),
          title: Text(frDate(_date)),
          subtitle: const Text('Date'),
          onTap: widget.closed
              ? null
              : () async {
                  final picked = await _pick(_date);
                  if (picked != null) setState(() => _date = picked);
                },
        ),
        TextField(
          controller: _amount,
          enabled: !widget.closed,
          autofocus: widget.entry == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: forMembers ? 'Montant par membre' : 'Montant',
            suffixText: '€',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: activityId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Activité'),
          items: [
            for (final a in widget.activities)
              DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: widget.closed
              ? null
              : (id) => setState(() => _activityId = id),
        ),
        const SizedBox(height: 16),
        Text('Catégories', style: theme.textTheme.titleSmall),
        for (final l in _lines) _line(l),
        if (spread != null && total != null && spread != total)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              spread < total
                  ? 'Reste à répartir : ${euros(total - spread)}'
                  : 'Les catégories dépassent le montant de ${euros(spread - total)}',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (unused.isNotEmpty && !widget.closed)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Répartir sur une autre catégorie'),
              onPressed: () => setState(() {
                if (_lines.length == 1 && total != null) {
                  _lines.single.amount.text = typedEuros(total);
                }
                _lines.add(_Line(unused.first));
              }),
            ),
          ),
        TextField(
          controller: _description,
          enabled: !widget.closed,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Description'),
          onChanged: (_) => setState(() {}),
        ),
        if (_canChargeMembers) ...[
          Text('Qui la doit à la section ?', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<_DueBy>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _DueBy.nobody, label: Text('Personne')),
              ButtonSegment(value: _DueBy.debtor, label: Text('Un débiteur')),
              ButtonSegment(value: _DueBy.members, label: Text('Des membres')),
            ],
            selected: {_dueBy},
            onSelectionChanged: (picked) => setState(() {
              _dueBy = picked.single;
              _counterpartyId = null;
              _repaidOn = null;
            }),
          ),
        ],
        if (forMembers) ...[
          const SizedBox(height: 8),
          const Text(
            'Une recette par membre coché, à son nom, à rembourser : vous noterez ensuite le paiement de chacun.',
          ),
          for (final (name, people) in _memberGroups) _members(name, people),
          if (total != null && chosen > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$chosen ${chosen > 1 ? 'recettes' : 'recette'} de ${euros(total)} · ${euros(total * chosen)} en tout',
              ),
            ),
        ] else if (!_canChargeMembers || _dueBy == _DueBy.debtor)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.user),
            title: Text(
              counterparty?.name ??
                  (_expense ? 'Payée par la section' : 'Aucun débiteur'),
            ),
            subtitle: Text(
              _expense
                  ? 'Créditeur : qui l’a avancée, à rembourser (facultatif)'
                  : 'Débiteur : qui la doit à la section (facultatif)',
            ),
            onTap: widget.closed ? null : _pickCounterparty,
            trailing: counterpartyId == null || widget.closed
                ? null
                : IconButton(
                    tooltip: 'Aucun ${counterpartyRole(widget.kind)}',
                    icon: const Icon(LineIcons.x),
                    onPressed: () => setState(() {
                      _counterpartyId = null;
                      _repaidOn = null;
                    }),
                  ),
          ),
        if (counterpartyId != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const DuoIcon(DuoIcons.calendarCheck),
            title: Text(
              _repaidOn == null
                  ? 'Pas encore remboursé'
                  : 'Remboursé le ${frDate(_repaidOn!)}',
            ),
            subtitle: const Text('Date de remboursement'),
            onTap: () async {
              final picked = await _pick(_repaidOn ?? _date);
              if (picked != null) setState(() => _repaidOn = picked);
            },
            trailing: _repaidOn == null
                ? null
                : IconButton(
                    tooltip: 'Pas encore remboursé',
                    icon: const Icon(LineIcons.x),
                    onPressed: () => setState(() => _repaidOn = null),
                  ),
          ),
        if ((counterpartyId == null && !forMembers) || _repaidOn != null) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _accountId,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: switch ((_expense, counterpartyId != null)) {
                (true, false) => 'Payée depuis',
                (true, true) => 'Remboursée depuis',
                (false, false) => 'Reçue sur',
                (false, true) => 'Remboursement reçu sur',
              },
            ),
            items: [
              const DropdownMenuItem(value: _cash, child: Text('Espèces')),
              for (final a in widget.bankAccounts)
                DropdownMenuItem(value: a.id, child: Text(accountChoice(a))),
            ],
            onChanged: widget.closed
                ? null
                : (id) => setState(() => _accountId = id!),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.delete != null) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const DuoIcon(DuoIcons.trash),
              label: Text(
                _expense ? 'Supprimer la dépense' : 'Supprimer la recette',
              ),
              onPressed: _busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}
