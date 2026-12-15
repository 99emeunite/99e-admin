import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../data/api.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'entries.dart';

/// A receipt of [books]: its photo, the name of the place, the date and the amount, and the expenses
/// it proves. A treasurer ([SectionBooks.canWrite]) enters the former, links it to expenses of the
/// year or enters a new one from it, and deletes it; the others read.
class ReceiptDialog extends StatefulWidget {
  const ReceiptDialog({super.key, required this.books, required this.receipt});

  final SectionBooks books;
  final Receipt receipt;

  @override
  State<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<ReceiptDialog> {
  late final _fields = widget.receipt.fields;

  /// The receipt's photo, or the pages of its PDF; null where the device cannot draw a PDF.
  late final Future<List<Uint8List>>? _pages = _draw();
  var _page = 0;
  late final _name = TextEditingController(text: _fields.name);
  late final _amount = TextEditingController(
    text: _fields.amount == null ? '' : typedEuros(_fields.amount!),
  );
  late var _date = _fields.date;
  late var _expenses = widget.receipt.expenses;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<List<Uint8List>>? _draw() {
    final app = context.readApp;
    final id = widget.receipt.id;
    if (!widget.receipt.pdf) {
      return app.receiptFile(id).then((photo) => [photo]);
    }
    final pdfPages = app.pdfPages;
    return pdfPages == null ? null : app.receiptFile(id).then(pdfPages);
  }

  /// What the form says now, saved or not.
  ReceiptFields get _typed {
    final name = _name.text.trim();
    return (
      name: name.isEmpty ? null : name,
      date: _date,
      amount: parseCents(_amount.text.trim()),
    );
  }

  /// Runs [change] on the server; with [close], the dialog closes once done.
  Future<void> _run(
    Future<void> Function() change, {
    bool close = false,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await change();
      if (mounted && close) return Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    if (!await confirm(
      context,
      title: 'Supprimer ce ticket ?',
      message: 'Sa photo ira dans la corbeille du Google Drive.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    final app = context.readApp;
    await _run(() => app.deleteReceipt(widget.receipt.id), close: true);
  }

  /// What of the amount typed the expenses linked do not cover yet; null without an amount.
  int? get _remaining {
    final amount = _typed.amount;
    return amount == null
        ? null
        : amount - _expenses.fold(0, (sum, e) => sum + e.amount);
  }

  Future<void> _createExpense() async {
    final app = context.readApp;
    final remaining = _remaining;
    final typed = _typed;
    final made = await editEntry(
      context,
      widget.books,
      CategoryKind.expense,
      receipt: (
        id: widget.receipt.id,
        fields: (
          name: typed.name,
          date: typed.date,
          amount: remaining != null && remaining > 0 ? remaining : typed.amount,
        ),
      ),
    );
    if (!made || !mounted) return;
    await _run(() async {
      final receipts = await app.receipts(
        widget.books.section.id,
        widget.books.year.id,
      );
      final now = receipts.receipts.firstWhere(
        (r) => r.id == widget.receipt.id,
      );
      if (mounted) setState(() => _expenses = now.expenses);
    });
  }

  Future<void> _linkExpense() async {
    final app = context.readApp;
    final linked = {for (final e in _expenses) e.id};
    final picked = await showDialog<Entry>(
      context: context,
      builder: (_) => _ExpensePicker(
        year: widget.books.year,
        expenses: [
          for (final e in widget.books.entries)
            if (e.kind == CategoryKind.expense && !linked.contains(e.id)) e,
        ],
        amount: _remaining,
        date: _date,
      ),
    );
    if (picked == null || !mounted) return;
    await _run(() async {
      final now = await app.linkReceipt(widget.receipt.id, picked.id);
      if (mounted) setState(() => _expenses = now.expenses);
    });
  }

  Future<void> _unlink(ReceiptExpense expense) async {
    final app = context.readApp;
    await _run(() async {
      final now = await app.unlinkReceipt(widget.receipt.id, expense.id);
      if (mounted) setState(() => _expenses = now.expenses);
    });
  }

  Widget _photoBox() {
    final drawn = _pages;
    if (drawn == null) {
      return const Text(
        'Ce ticket est un PDF : ouvrez-le dans l’application web pour le voir.',
      );
    }
    return FutureBuilder(
      future: drawn,
      builder: (context, got) {
        final pages = got.data;
        return Column(
          children: [
            SizedBox(
              height: 360,
              child: got.hasError
                  ? Center(
                      child: Text(
                        got.error is ApiException
                            ? errorText(got.error!)
                            : 'Ce PDF ne s’affiche pas.',
                      ),
                    )
                  : pages == null
                  ? const Center(child: CircularProgressIndicator())
                  : InteractiveViewer(
                      maxScale: 6,
                      child: Image.memory(
                        pages[_page],
                        fit: BoxFit.contain,
                        semanticLabel: widget.receipt.pdf
                            ? 'Page ${_page + 1} du ticket'
                            : 'Photo du ticket',
                      ),
                    ),
            ),
            if (pages != null && pages.length > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Page précédente',
                    icon: const Icon(LineIcons.caretLeft),
                    onPressed: _page == 0
                        ? null
                        : () => setState(() => _page--),
                  ),
                  Text('Page ${_page + 1} sur ${pages.length}'),
                  IconButton(
                    tooltip: 'Page suivante',
                    icon: const Icon(LineIcons.caretRight),
                    onPressed: _page == pages.length - 1
                        ? null
                        : () => setState(() => _page++),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  List<Widget> _expenseTiles({required bool canWrite}) => [
    for (final e in _expenses)
      ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: const DuoIcon(DuoIcons.minusCircle),
        title: Text(e.description),
        subtitle: Text('${frDate(e.date)} · ${euros(e.amount)}'),
        trailing: canWrite
            ? IconButton(
                tooltip: 'Délier « ${e.description} »',
                icon: const DuoIcon(DuoIcons.linkBreak),
                onPressed: _busy ? null : () => _unlink(e),
              )
            : null,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.secondary,
    );
    if (!widget.books.canWrite) {
      return ScreenDialog(
        title: _fields.name ?? 'Ticket',
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _photoBox(),
            const SizedBox(height: 16),
            Text(
              [
                _fields.date == null ? 'Sans date' : frDate(_fields.date!),
                _fields.amount == null
                    ? 'sans montant'
                    : euros(_fields.amount!),
              ].join(' · '),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Text('Dépenses', style: heading),
            if (_expenses.isEmpty) const Text('Aucune dépense liée.'),
            ..._expenseTiles(canWrite: false),
          ],
        ),
      );
    }
    final mistyped = _amount.text.trim().isNotEmpty && _typed.amount == null;
    final date = _date;
    final remaining = _remaining;
    final app = context.readApp;
    final typed = _typed.amount;
    final offered = widget.receipt.toReview
        ? {
            ...widget.receipt.otherAmounts,
            ?_fields.amount,
          }.where((amount) => amount != typed).toList()
        : const <int>[];
    return FormDialog(
      title: 'Ticket',
      save: _busy || mistyped
          ? null
          : () {
              final typed = _typed;
              _run(
                () => app.updateReceipt(widget.receipt.id, typed),
                close: true,
              );
            },
      children: [
        _photoBox(),
        const SizedBox(height: 16),
        if (widget.receipt.toReview)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Lu sur la photo : vérifiez le nom, la date et le montant, puis enregistrez.',
              style: TextStyle(color: theme.colorScheme.secondary),
            ),
          ),
        TextField(
          controller: _name,
          maxLength: 80,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Nom',
            hintText: 'Le magasin, le fournisseur…',
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const DuoIcon(DuoIcons.calendarBlank),
          title: Text(date == null ? 'Sans date' : frDate(date)),
          subtitle: const Text('Date'),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? DateUtils.dateOnly(DateTime.now()),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (picked != null) setState(() => _date = picked);
          },
          trailing: date == null
              ? null
              : IconButton(
                  tooltip: 'Sans date',
                  icon: const Icon(LineIcons.x),
                  onPressed: () => setState(() => _date = null),
                ),
        ),
        TextField(
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Montant',
            suffixText: '€',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (offered.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Aussi lus :'),
                for (final amount in offered)
                  ActionChip(
                    label: Text(euros(amount)),
                    onPressed: () =>
                        setState(() => _amount.text = typedEuros(amount)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Text('Dépenses', style: heading),
        if (_expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Ce ticket n’est lié à aucune dépense.'),
          ),
        ..._expenseTiles(canWrite: true),
        if (_expenses.isNotEmpty && remaining != null && remaining != 0)
          Text(
            remaining > 0
                ? 'Reste à lier : ${euros(remaining)}'
                : 'Les dépenses liées dépassent le ticket de ${euros(-remaining)}',
            style: TextStyle(color: theme.colorScheme.error),
          ),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(LineIcons.plus),
              label: const Text('Créer une dépense'),
              onPressed:
                  _busy || mistyped || openActivities(widget.books).isEmpty
                  ? null
                  : _createExpense,
            ),
            TextButton.icon(
              icon: const DuoIcon(DuoIcons.link),
              label: const Text('Lier à une dépense'),
              onPressed: _busy ? null : _linkExpense,
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const DuoIcon(DuoIcons.trash),
            label: const Text('Supprimer le ticket'),
            onPressed: _busy ? null : _delete,
          ),
        ),
      ],
    );
  }
}

/// The year's [expenses] a receipt may be linked to: those of [amount] first, then the closest to
/// [date]. Pops the one chosen.
class _ExpensePicker extends StatelessWidget {
  const _ExpensePicker({
    required this.year,
    required this.expenses,
    required this.amount,
    required this.date,
  });

  final ScoutYear year;
  final List<Entry> expenses;
  final int? amount;
  final DateTime? date;

  @override
  Widget build(BuildContext context) {
    int away(Entry e) =>
        date == null ? 0 : e.fields.date.difference(date!).inDays.abs();
    final sorted = expenses.indexed.toList()
      ..sort((a, b) {
        final byAmount =
            (a.$2.fields.amount == amount ? 0 : 1) -
            (b.$2.fields.amount == amount ? 0 : 1);
        if (byAmount != 0) return byAmount;
        final byDate = away(a.$2).compareTo(away(b.$2));
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
    return AlertDialog(
      title: const Text('Lier à une dépense'),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 420,
        child: expenses.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text('Aucune dépense de ${year.label} à lier.'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final (_, e) in sorted)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                      ),
                      title: Text(e.fields.description),
                      subtitle: Text(frDate(e.fields.date)),
                      trailing: Text(
                        euros(e.fields.amount),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      onTap: () => Navigator.pop(context, e),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
      ],
    );
  }
}
