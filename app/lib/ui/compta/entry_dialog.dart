import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import 'counterparty_dialog.dart';

// Ids start at 1: a dropdown cannot select null, so 0 stands for « Autre » among the categories and
// for cash among the bank accounts, both sent as null.
const _other = 0;
const _cash = 0;

class _Line {
  _Line(this.categoryId, [int? amount])
    : amount = TextEditingController(
        text: amount == null ? '' : typedEuros(amount),
      );

  int categoryId;
  final TextEditingController amount;
}

/// Enters an expense or an income of [kind], or edits [entry]; pops true once saved or deleted.
/// [categories] are the unit's, of every kind; [bankAccounts] the section's.
class EntryDialog extends StatefulWidget {
  const EntryDialog({
    super.key,
    required this.kind,
    this.entry,
    required this.activities,
    required this.categories,
    required this.bankAccounts,
    required this.counterparties,
    required this.save,
    this.delete,
  });

  final CategoryKind kind;
  final Entry? entry;
  final List<Activity> activities;
  final List<ComptaCategory> categories;
  final List<BankAccount> bankAccounts;
  final List<Counterparty> counterparties;
  final Future<void> Function(EntryFields fields) save;
  final Future<void> Function()? delete;

  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  late final _fields = widget.entry?.fields;
  late var _date = _fields?.date ?? DateUtils.dateOnly(DateTime.now());
  late final _amount = TextEditingController(
    text: _fields == null ? '' : typedEuros(_fields.amount),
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
  late final _description = TextEditingController(text: _fields?.description);
  late final _counterparties = [
    for (final c in widget.counterparties)
      if (c.kind == widget.kind) c,
  ];
  late var _counterpartyId = _fields?.counterpartyId;
  late var _repaidOn = _fields?.repaidOn;
  late var _accountId = _fields == null
      ? widget.bankAccounts.where((a) => a.isDefault).firstOrNull?.id ?? _cash
      : _fields.bankAccountId ?? _cash;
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

  Future<void> _save(EntryFields fields) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(fields);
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
          _counterparties.removeWhere((x) => x.id == c.id);
          _counterparties.add(c);
        }),
      ),
    );
    if (picked != null) setState(() => _counterpartyId = picked.id);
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
          onChanged: (id) => setState(() => line.categoryId = id!),
        ),
      ),
      if (_lines.length > 1) ...[
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: TextField(
            controller: line.amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Montant',
              suffixText: '€',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        IconButton(
          tooltip: 'Retirer cette catégorie',
          icon: const Icon(Icons.close),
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
    final counterparty = _counterparties
        .where((c) => c.id == counterpartyId)
        .firstOrNull;
    final activityId = _activityId;
    final ready =
        !_busy &&
        split != null &&
        activityId != null &&
        _description.text.trim().isNotEmpty;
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
          ? () => _save((
              date: _date,
              amount: total!,
              activityId: activityId,
              categories: split,
              description: _description.text.trim(),
              counterpartyId: counterpartyId,
              repaidOn: counterpartyId == null ? null : _repaidOn,
              bankAccountId: _accountId == _cash ? null : _accountId,
            ))
          : null,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(frDate(_date)),
          subtitle: const Text('Date'),
          onTap: () async {
            final picked = await _pick(_date);
            if (picked != null) setState(() => _date = picked);
          },
        ),
        TextField(
          controller: _amount,
          autofocus: widget.entry == null,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Montant',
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
          onChanged: (id) => setState(() => _activityId = id),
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
        if (unused.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.add),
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
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Description'),
          onChanged: (_) => setState(() {}),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.person_outline),
          title: Text(
            counterparty?.name ??
                (_expense ? 'Payée par la section' : 'Aucun débiteur'),
          ),
          subtitle: Text(
            _expense
                ? 'Créditeur : qui l’a avancée, à rembourser (facultatif)'
                : 'Débiteur : qui la doit à la section (facultatif)',
          ),
          onTap: _pickCounterparty,
          trailing: counterpartyId == null
              ? null
              : IconButton(
                  tooltip: 'Aucun ${counterpartyRole(widget.kind)}',
                  icon: const Icon(Icons.clear),
                  onPressed: () => setState(() {
                    _counterpartyId = null;
                    _repaidOn = null;
                  }),
                ),
        ),
        if (counterpartyId != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.event_available),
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
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _repaidOn = null),
                  ),
          ),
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
              DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: (id) => setState(() => _accountId = id!),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        if (widget.delete != null) ...[
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.delete_outline),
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
