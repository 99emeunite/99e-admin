import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/receipt_reading.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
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

class _SectionReceiptsState extends State<SectionReceipts> {
  Receipts? _receipts;
  Object? _error;

  /// « Envoi du ticket 2 sur 5… », while photos are being sent.
  String? _sending;

  @override
  void initState() {
    super.initState();
    _load();
  }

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

  Future<void> _add() async {
    final app = context.readApp;
    final messenger = ScaffoldMessenger.of(context);
    final photos = await app.filePick.photos();
    if (photos.isEmpty || !mounted) return;
    var unreadable = 0;
    // Once the reading has failed (its files did not come), the photos left are not tried.
    var readText = app.readText;
    try {
      for (final (i, photo) in photos.indexed) {
        final which = photos.length == 1
            ? 'du ticket'
            : 'du ticket ${i + 1} sur ${photos.length}';
        setState(() => _sending = 'Lecture $which…');
        final small = await app.shrink(photo);
        if (small == null) {
          unreadable++;
          continue;
        }
        ReceiptReading? reading;
        if (readText != null) {
          try {
            reading = readReceipt(await readText(photo));
          } catch (_) {
            readText = null;
            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'La lecture automatique n’a pas fonctionné : complétez les tickets vous-même.',
                ),
              ),
            );
          }
        }
        if (!mounted) return;
        setState(() => _sending = 'Envoi $which…');
        await app.addReceipt(widget.books.section.id, small, reading);
      }
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
    if (unreadable > 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            unreadable == 1
                ? 'Un fichier n’est pas une photo lisible.'
                : '$unreadable fichiers ne sont pas des photos lisibles.',
          ),
        ),
      );
    }
    if (mounted) setState(() => _sending = null);
    await _load();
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
      leading: const Icon(Icons.receipt_long_outlined),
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
    final sending = _sending;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!got.driveLinked)
            const Text(
              'Les tickets vont dans un Google Drive, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Drive ».',
            )
          else if (got.canWrite)
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Ajouter des tickets'),
                onPressed: sending == null ? _add : null,
              ),
            ),
          if (sending != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Text(sending),
              ],
            ),
          ],
          const SizedBox(height: 16),
          if (got.receipts.isEmpty)
            Text('Aucun ticket en ${widget.books.year.label}.'),
          for (final r in got.receipts) _tile(r),
        ],
      ),
    );
  }
}
