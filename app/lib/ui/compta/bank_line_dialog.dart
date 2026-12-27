import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/search.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import '../search_field.dart';
import 'entries.dart';
import 'transfer_dialog.dart';
import 'transfers.dart';

/// Whom a line of a statement is with, or else the bank's words for it.
String bankLineTitle(BankLine line) => line.counterpartyName ?? line.label;

String bankOperationTitle(BankOperation o) =>
    o.description ?? transferLabel(o.transferKind!);

/// « 03/10/2026 · Camp », « 20/09/2026 · Mowgli Jungle · Camp · non payée », « 05/10/2026 · Dépôt ».
String bankOperationDetail(BankOperation o) => [
  frDate(o.date),
  ?o.counterpartyName,
  ?o.activity,
  if (o.transferKind case final kind? when o.description != null)
    transferLabel(kind),
  if (o.outstanding) 'non payée',
].join(' · ');

/// Lets a treasurer say what [line] of the statements of [page] is: the operations of the books it
/// pays, a new one it starts, or nothing for the books; true once done.
Future<bool> matchBankLine(
  BuildContext context,
  SectionBooks books,
  BankLines page,
  BankLine line,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => BankLineDialog(books: books, page: page, line: line),
    ) ??
    false;

class BankLineDialog extends StatefulWidget {
  const BankLineDialog({
    super.key,
    required this.books,
    required this.page,
    required this.line,
  });

  final SectionBooks books;
  final BankLines page;
  final BankLine line;

  @override
  State<BankLineDialog> createState() => _BankLineDialogState();
}

class _BankLineDialogState extends State<BankLineDialog> {
  late final _chosen = [
    ...widget.line.operations.isEmpty
        ? widget.line.suggested
        : widget.line.operations,
  ];

  /// Those chosen when it opens first, then those of its amount, then the nearest in time.
  late final _operations = () {
    final started = [..._chosen];
    final others =
        [
          for (final o in widget.page.operations)
            if (!started.any(o.same)) o,
        ]..sort((a, b) {
          int rank(BankOperation o) => o.amount == widget.line.amount
              ? 0
              : o.amount.sign == widget.line.amount.sign
              ? 1
              : 2;
          int apart(BankOperation o) =>
              o.date.difference(widget.line.date).inDays.abs();
          final byRank = rank(a).compareTo(rank(b));
          return byRank != 0 ? byRank : apart(a).compareTo(apart(b));
        });
    return [...started, ...others];
  }();
  final _search = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int get _rest => widget.line.restOf(_chosen);

  bool get _changed =>
      _chosen.length != widget.line.operations.length ||
      !_chosen.every((o) => widget.line.operations.any(o.same));

  Future<void> _match({bool ignored = false}) =>
      context.readApp.matchBankLines(widget.page.account.id, [
        (
          lineId: widget.line.id,
          operations: ignored ? const [] : _chosen,
          ignored: ignored,
        ),
      ]);

  Future<void> _save({bool ignored = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _match(ignored: ignored);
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

  /// A new operation for what those chosen leave of the line, which keeps them too.
  Future<void> _enter(
    Future<bool> Function(Future<void> Function() keepChosen) edit,
  ) async {
    var kept = !_changed;
    final entered = await edit(() async {
      if (kept) return;
      await _match();
      kept = true;
    });
    if (entered && mounted) Navigator.pop(context, true);
  }

  Future<void> _enterEntry() => _enter((keepChosen) {
    final app = context.readApp;
    final line = widget.line;
    final kind = _rest < 0 ? CategoryKind.expense : CategoryKind.income;
    return editEntry(
      context,
      widget.books,
      kind,
      bankLine: (
        fields: (
          name: line.counterpartyName ?? line.communication,
          date: line.date,
          amount: _rest.abs(),
        ),
        accountId: widget.page.account.id,
        add: (fields) async {
          await keepChosen();
          await app.addEntry(
            widget.books.section.id,
            kind,
            fields,
            bankLineId: line.id,
          );
        },
      ),
    );
  });

  Future<void> _enterTransfer() => _enter((keepChosen) {
    final app = context.readApp;
    final line = widget.line;
    final account = widget.page.account.id;
    // Another of the section's accounts at the other end, else its cash.
    final other = widget.books.bankAccounts
        .where((a) => a.iban == line.counterpartyIban)
        .firstOrNull
        ?.id;
    return editTransfer(
      context,
      widget.books,
      from: (
        date: line.date,
        amount: _rest.abs(),
        fromAccountId: _rest < 0 ? account : other,
        toAccountId: _rest < 0 ? other : account,
        description: null,
      ),
      add: (fields) async {
        await keepChosen();
        await app.addTransfer(
          widget.books.section.id,
          fields,
          bankLineId: line.id,
        );
      },
    );
  });

  void _tick(BankOperation o) => setState(() {
    if (_chosen.any(o.same)) {
      _chosen.removeWhere(o.same);
    } else {
      _chosen.add(o);
    }
  });

  List<Widget> _summary(ThemeData theme) {
    final line = widget.line;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              bankLineTitle(line),
              style: theme.textTheme.titleMedium,
            ),
          ),
          Text(signedEuros(line.amount), style: theme.textTheme.titleMedium),
        ],
      ),
      Text(
        [
          '${frDate(line.date)} · ${line.label}',
          if (line.counterpartyIban case final iban?) spaced(iban),
          ?line.communication,
        ].join('\n'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = widget.line;
    final error = _error;
    final shown = [
      for (final o in _operations)
        if (_search.text.trim().isEmpty ||
            matches(
              '${bankOperationTitle(o)} ${bankOperationDetail(o)} ${typedEuros(o.amount)}',
              _search.text.trim(),
            ))
          o,
    ];
    final rest = _rest;
    return ScreenDialog(
      title: 'Mouvement bancaire',
      actions: [
        if (!line.ignored)
          FilledButton(
            onPressed: _busy || !_changed ? null : _save,
            child: const Text('Enregistrer'),
          ),
      ],
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ..._summary(theme),
          const SizedBox(height: 16),
          if (error != null)
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          if (line.ignored) ...[
            const Text(
              'Ce mouvement est laissé hors de la comptabilité de la section.',
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: _busy ? null : _save,
                child: const Text('Le remettre à rapprocher'),
              ),
            ),
          ] else ...[
            Text(
              rest == 0
                  ? 'Les opérations cochées font le montant du mouvement.'
                  : 'Reste à rapprocher : ${signedEuros(rest)}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: rest == 0 ? null : theme.colorScheme.secondary,
              ),
            ),
            if (rest != 0) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    icon: Icon(rest < 0 ? LineIcons.minus : LineIcons.plus),
                    label: Text(
                      rest < 0 ? 'Nouvelle dépense' : 'Nouvelle recette',
                    ),
                    onPressed: _busy || openActivities(widget.books).isEmpty
                        ? null
                        : _enterEntry,
                  ),
                  FilledButton.tonalIcon(
                    icon: const DuoIcon(DuoIcons.arrowsLeftRight),
                    label: Text(
                      rest < 0 ? 'Retrait ou transfert' : 'Dépôt ou transfert',
                    ),
                    onPressed: _busy ? null : _enterTransfer,
                  ),
                  if (_chosen.isEmpty)
                    TextButton(
                      onPressed: _busy ? null : () => _save(ignored: true),
                      child: const Text('Laisser hors de la comptabilité'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Opérations de la comptabilité',
              style: theme.textTheme.titleSmall,
            ),
            if (_operations.isEmpty)
              const Text('Aucune opération de ce compte à rapprocher.')
            else
              SearchField(
                _search,
                label: 'Rechercher une opération',
                onChanged: () => setState(() {}),
              ),
            for (final o in shown)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _chosen.any(o.same),
                title: Text(bankOperationTitle(o)),
                subtitle: Text(bankOperationDetail(o)),
                secondary: Text(
                  signedEuros(o.amount),
                  style: theme.textTheme.titleSmall,
                ),
                onChanged: _busy ? null : (_) => _tick(o),
              ),
          ],
        ],
      ),
    );
  }
}
