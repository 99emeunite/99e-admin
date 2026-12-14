import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/receipt_reading.dart';
import '../../data/receipt_device.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'receipt_dialog.dart';

/// The receipts of [books]' section and scout year, those to complete or to link told apart; its
/// treasurers add their photos, which go to the linked Drive, enter what each says and link each to
/// its expenses, [onChanged] then reading the books again.
/// The total of an invoice is on its first pages, or on none.
const _pagesRead = 3;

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

  /// « Envoi du ticket 2 sur 5… », while photos or PDFs are being sent.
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

  /// Adds the files the treasurer picks: photos, stored shrunk, or with [pdfPages] PDFs, stored as
  /// they are and read on their first pages.
  Future<void> _add(
    Future<List<Uint8List>> Function() pick, {
    PdfPages? pdfPages,
  }) async {
    final app = context.readApp;
    final messenger = ScaffoldMessenger.of(context);
    var unreadable = 0;
    // Once the reading has failed (its files did not come), the files left are not tried.
    var readText = app.readText;
    try {
      // A phone without Google Play services has no scanner to open.
      final files = await pick();
      if (files.isEmpty || !mounted) return;
      for (final (i, file) in files.indexed) {
        final which = files.length == 1
            ? 'du ticket'
            : 'du ticket ${i + 1} sur ${files.length}';
        setState(() => _sending = 'Lecture $which…');
        final stored = pdfPages == null ? await app.shrink(file) : file;
        if (stored == null) {
          unreadable++;
          continue;
        }
        ReceiptReading? reading;
        if (readText != null) {
          try {
            final images = pdfPages == null
                ? [file]
                : (await pdfPages(file)).take(_pagesRead);
            reading = readReceipt(
              [for (final image in images) await readText(image)].join('\n'),
            );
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
        await app.addReceipt(widget.books.section.id, stored, reading);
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
    final app = context.readApp;
    final pdfPages = app.pdfPages;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          if (!got.driveLinked)
            const Text(
              'Les tickets vont dans un Google Drive, et aucun n’est relié : un administrateur en relie un dans le mode admin, sous « Drive ».',
            )
          else if (got.canWrite)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Ajouter des tickets'),
                  onPressed: sending == null
                      ? () => _add(app.filePick.photos)
                      : null,
                ),
                if (pdfPages != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('Importer des PDF'),
                    onPressed: sending == null
                        ? () => _add(app.filePick.pdfs, pdfPages: pdfPages)
                        : null,
                  ),
              ],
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
