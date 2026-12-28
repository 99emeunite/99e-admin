import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'add_receipts.dart';
import 'receipt_dialog.dart';

/// The receipts of [books]' section and scout year, those to complete or to link told apart; its
/// treasurers add their photos, which go to the linked Drive, enter what each says and link each to
/// its expenses, [onChanged] then reading the books again.
class SectionReceipts extends StatefulWidget {
  const SectionReceipts({
    super.key,
    required this.books,
    required this.onChanged,
  });

  final SectionBooks books;
  final Future<void> Function() onChanged;

  @override
  State<SectionReceipts> createState() => _SectionReceiptsState();
}

class _SectionReceiptsState extends State<SectionReceipts>
    with ReloadsWhenBack {
  Receipts? _receipts;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final got = await context.readApp.receipts(
        widget.books.section.id,
        widget.books.year.id,
      );
      if (!mounted) return;
      setState(() {
        _receipts = got;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _add(ReceiptSource source) async {
    final books = widget.books;
    if (!await newReceipts(
      context,
      sectionId: books.section.id,
      driveLinked: books.driveLinked,
      books: () async => books,
      source: source,
    )) {
      return;
    }
    await _load();
    await widget.onChanged();
  }

  /// A treasurer may have changed the receipt, and the expenses it is linked to, however the
  /// dialog was closed.
  Future<void> _open(Receipt receipt) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ReceiptDialog(books: widget.books, receipt: receipt),
    );
    if (!widget.books.canWrite) return;
    await _load();
    await widget.onChanged();
  }

  Widget _tile(Receipt receipt) {
    final f = receipt.fields;
    final expenses = receipt.expenses.length;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const DuoIcon(DuoIcons.receipt),
      title: Text(f.name ?? 'Ticket sans nom'),
      subtitle: Text(
        [
          f.date == null ? 'Sans date' : frDate(f.date!),
          if (!receipt.complete)
            'À compléter'
          else if (receipt.toReview)
            'À vérifier'
          else
            switch (expenses) {
              0 => 'À lier',
              1 => '1 dépense',
              _ => '$expenses dépenses',
            },
          if (receipt.waiting) 'En attente d’envoi',
        ].join(' · '),
      ),
      trailing: Text(
        f.amount == null ? '—' : euros(f.amount!),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: () => _open(receipt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final got = _receipts;
    if (got == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!got.driveLinked)
            const Text(
              'Les tickets vont dans un Google Drive, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Connexions ».',
            )
          else if (got.canWrite)
            Align(
              alignment: Alignment.centerLeft,
              child: ReceiptButton(label: 'Nouveau ticket', onAdd: _add),
            ),
          const SizedBox(height: 16),
          if (got.receipts.isEmpty)
            Text('Aucun ticket en ${widget.books.year.label}.'),
          for (final r in got.receipts) _tile(r),
        ],
      ),
    );
  }
}
