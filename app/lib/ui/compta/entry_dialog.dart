import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/invoice_reading.dart';
import '../../core/models.dart';
import '../dialogs.dart';
import '../file_pages.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'counterparty_dialog.dart';
import 'section_bank_accounts.dart';

// Ids start at 1: a dropdown cannot select null, so 0 stands for « Autre » among the categories and
// for cash among the bank accounts, both sent as null.
const _other = 0;
const _cash = 0;

// No section has an empty name.
const _everySection = '';

enum _DueBy { nobody, debtor, members }

enum _Role {
  all('Tous'),
  led('Animés'),
  leaders('Animateurs');

  const _Role(this.label);

  final String label;

  bool shows(SectionMember m) => switch (this) {
    all => true,
    led => !m.leader,
    leaders => m.leader,
  };
}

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
/// [categories] are the unit's, of every kind; [bankAccounts] the section's. With [saveForMembers],
/// a new income may be due by several of the section's [members], one each, those of the section
/// itself, [sectionName], shown first.
/// An [invoice] shows its pages, starts from what was read on them, and is saved with the name of its
/// supplier by [saveInvoice].
/// [paid]: when and through which account the money of a new one moved, a statement telling it.
/// The entry of a [closed] activity shows all it says, and only its repayment date changes.
class EntryDialog extends StatefulWidget {
  const EntryDialog({
    super.key,
    required this.kind,
    required this.sectionName,
    required this.yearId,
    this.entry,
    this.closed = false,
    required this.activities,
    required this.categories,
    required this.bankAccounts,
    required this.counterparties,
    required this.totems,
    required this.members,
    this.from,
    this.paid,
    this.invoice,
    required this.save,
    this.saveInvoice,
    this.saveForMembers,
    this.delete,
  });

  final CategoryKind kind;
  final String sectionName;
  final int yearId;
  final Entry? entry;
  final bool closed;
  final List<Activity> activities;
  final List<ComptaCategory> categories;
  final List<BankAccount> bankAccounts;
  final List<Counterparty> counterparties;
  final Map<int, List<String>> totems;
  final List<SectionMember> members;
  final ReceiptFields? from;
  final ({DateTime on, int accountId})? paid;
  final ({Uint8List file, InvoiceReading? read})? invoice;
  final Future<void> Function(EntryFields fields) save;
  final Future<void> Function(EntryFields fields, String supplier)? saveInvoice;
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
  late var _counterpartyId =
      _fields?.counterpartyId ?? (_invoice ? _supplierRead?.id : null);
  late var _dueOn = _fields?.dueOn ?? widget.invoice?.read?.dueOn;
  late var _repaidOn = _fields?.repaidOn;
  late var _accountId = _fields == null
      ? widget.paid?.accountId ??
            widget.bankAccounts.where((a) => a.isDefault).firstOrNull?.id ??
            _cash
      : _fields.bankAccountId ?? _cash;
  late var _dueBy = _counterpartyId == null ? _DueBy.nobody : _DueBy.debtor;
  late final _sections = {for (final m in widget.members) m.sectionName};
  late var _section = _sections.contains(widget.sectionName)
      ? widget.sectionName
      : _everySection;
  var _role = _Role.all;
  // By person: whoever is ticked in several sections owes one income.
  final _chosen = <int>{};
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

  /// An expense its creditor advanced is repaid; an income or an invoice is paid.
  bool get _advanced => _expense && !_invoice;

  bool get _invoice =>
      widget.invoice != null || (widget.entry?.invoice ?? false);

  /// The creditor of the name read on the invoice.
  Counterparty? get _supplierRead => _counterparties
      .where((c) => c.name.toLowerCase() == widget.from?.name?.toLowerCase())
      .firstOrNull;

  void _showInvoice() {
    final app = context.readApp;
    final receiptId = widget.entry!.receiptIds.first;
    showDialog<void>(
      context: context,
      builder: (_) => ScreenDialog(
        title: 'Facture',
        close: 'Fermer',
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: FilePages(
            file: () => app.receiptFile(receiptId),
            kind: FileKind.invoice,
          ),
        ),
      ),
    );
  }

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
      title:
          'Supprimer ${_invoice
              ? 'cette facture'
              : _expense
              ? 'cette dépense'
              : 'cette recette'} ?',
      message:
          '« ${_description.text.trim()} » disparaîtra de la comptabilité de la section.${_invoice ? ' Ses pages resteront parmi les tickets.' : ''}',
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
        yearId: widget.yearId,
        counterparties: _counterparties,
        totems: widget.totems,
        selectedId: _counterpartyId,
        supplier: _invoice,
        suggestedName: widget.from?.name,
        changed: (c) => setState(() {
          _counterparties.removeWhere((x) => savedAs(x, c));
          _counterparties.add(c);
        }),
      ),
    );
    if (picked == null) return;
    setState(() {
      _counterpartyId = picked.id;
      _repaidOn ??= widget.paid?.on;
    });
  }

  List<SectionMember> get _shownMembers => [
    for (final m in widget.members)
      if ((_section == _everySection || m.sectionName == _section) &&
          _role.shows(m))
        m,
  ];

  List<Widget> _memberFilters() => [
    if (_sections.length > 1) ...[
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: _section,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Section'),
        items: [
          const DropdownMenuItem(
            value: _everySection,
            child: Text('Toutes les sections'),
          ),
          for (final s in _sections) DropdownMenuItem(value: s, child: Text(s)),
        ],
        onChanged: (s) => setState(() => _section = s!),
      ),
    ],
    if (widget.members.any(_Role.led.shows) &&
        widget.members.any(_Role.leaders.shows)) ...[
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final r in _Role.values)
            ChoiceChip(
              label: Text(r.label),
              selected: r == _role,
              onSelected: (_) => setState(() => _role = r),
            ),
        ],
      ),
    ],
  ];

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
    final shownMembers = _shownMembers;
    final hidden = _chosen.difference({for (final m in shownMembers) m.id});
    final ready =
        !_busy &&
        split != null &&
        activityId != null &&
        _description.text.trim().isNotEmpty &&
        (!forMembers || chosen > 0) &&
        (!_invoice || (counterparty != null && _dueOn != null));
    final unused = [
      for (final id in [_other, for (final c in _categories) c.id])
        if (!_lines.any((l) => l.categoryId == id)) id,
    ];
    final unpaid = _advanced ? 'Pas encore remboursé' : 'Pas encore payée';
    final spread = _lines.length > 1
        ? _lines.fold(0, (sum, l) => sum + (parseCents(l.amount.text) ?? 0))
        : null;
    return FormDialog(
      title: _invoice
          ? (widget.entry != null ? 'Modifier la facture' : 'Nouvelle facture')
          : widget.entry != null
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
                dueOn: _dueOn,
                repaidOn: counterpartyId == null ? null : _repaidOn,
                bankAccountId: _accountId == _cash ? null : _accountId,
              );
              _save(
                widget.invoice != null
                    ? () => widget.saveInvoice!(fields, counterparty!.name)
                    : forMembers
                    ? () => widget.saveForMembers!(fields, [..._chosen])
                    : () => widget.save(fields),
              );
            }
          : null,
      children: [
        if (widget.invoice case final invoice?) ...[
          FilePages(file: () async => invoice.file, kind: FileKind.invoice),
          const SizedBox(height: 16),
          if (invoice.read != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Lu sur la facture : vérifie le fournisseur, les dates et le montant, puis enregistre.',
                style: TextStyle(color: theme.colorScheme.secondary),
              ),
            ),
        ] else if (_invoice && widget.entry!.receiptIds.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const AppIcon(AppIcons.paperclip),
              label: const Text('Voir la facture'),
              onPressed: _showInvoice,
            ),
          ),
        if (widget.closed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.lock),
            title: Text(
              'L’activité ${widget.activities.single.name} est clôturée : seule la date de ${_advanced ? 'remboursement' : 'paiement'} peut encore changer.',
            ),
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const AppIcon(AppIcons.calendarBlank),
          title: Text(frDate(_date)),
          subtitle: Text(_invoice ? 'Date de la facture' : 'Date'),
          onTap: widget.closed
              ? null
              : () async {
                  final picked = await _pick(_date);
                  if (picked != null) setState(() => _date = picked);
                },
        ),
        if (_invoice)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.calendarDots),
            title: Text(
              _dueOn == null ? 'Choisir l’échéance' : frDate(_dueOn!),
            ),
            subtitle: const Text('Échéance : date limite de paiement'),
            onTap: widget.closed
                ? null
                : () async {
                    final picked = await _pick(_dueOn ?? _date);
                    if (picked != null) setState(() => _dueOn = picked);
                  },
          ),
        TextField(
          controller: _amount,
          enabled: !widget.closed,
          autofocus: widget.entry == null && !_invoice,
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
            'Une recette par membre coché, à son nom, non payée : tu noteras ensuite le paiement de chacun.',
          ),
          ..._memberFilters(),
          if (shownMembers.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('Aucun membre ne correspond.'),
            ),
          for (final section in {for (final m in shownMembers) m.sectionName})
            _members(section, [
              for (final m in shownMembers)
                if (m.sectionName == section) m,
            ]),
          if (total != null && chosen > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                '$chosen ${chosen > 1 ? 'recettes' : 'recette'} de ${euros(total)} · ${euros(total * chosen)} en tout${hidden.isEmpty ? '' : ', dont ${hidden.length} hors du filtre'}',
              ),
            ),
        ] else if (!_canChargeMembers || _dueBy == _DueBy.debtor)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.user),
            title: Text(
              counterparty?.name ??
                  (_invoice
                      ? 'Choisir le fournisseur'
                      : _expense
                      ? 'Payée par la section'
                      : 'Aucun débiteur'),
            ),
            subtitle: Text(
              _invoice
                  ? 'Fournisseur : qui l’a établie'
                  : _expense
                  ? 'Créditeur : qui l’a avancée, à rembourser (facultatif)'
                  : 'Débiteur : qui la doit à la section (facultatif)',
            ),
            onTap: widget.closed ? null : _pickCounterparty,
            trailing: counterpartyId == null || widget.closed || _invoice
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
            leading: const AppIcon(AppIcons.calendarCheck),
            title: Text(switch (_repaidOn) {
              null => unpaid,
              final on =>
                '${_advanced ? 'Remboursé' : 'Payée'} le ${frDate(on)}',
            }),
            subtitle: Text(
              _advanced ? 'Date de remboursement' : 'Date de paiement',
            ),
            onTap: () async {
              final picked = await _pick(_repaidOn ?? _date);
              if (picked != null) setState(() => _repaidOn = picked);
            },
            trailing: _repaidOn == null
                ? null
                : IconButton(
                    tooltip: unpaid,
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
              labelText: switch ((
                _expense,
                counterpartyId != null && !_invoice,
              )) {
                (true, false) => 'Payée depuis',
                (true, true) => 'Remboursée depuis',
                (false, false) => 'Reçue sur',
                (false, true) => 'Paiement reçu sur',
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
              icon: const AppIcon(AppIcons.trash),
              label: Text(
                _invoice
                    ? 'Supprimer la facture'
                    : _expense
                    ? 'Supprimer la dépense'
                    : 'Supprimer la recette',
              ),
              onPressed: _busy ? null : _delete,
            ),
          ),
        ],
      ],
    );
  }
}
