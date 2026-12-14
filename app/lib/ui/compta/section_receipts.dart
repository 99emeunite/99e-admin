import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'receipt_dialog.dart';

/// A section's receipts of a scout year, those to complete told apart; its treasurers add their
/// photos, which go to the linked Drive, and enter what each says.
class SectionReceipts extends StatefulWidget {
  const SectionReceipts({super.key, required this.section, required this.year});

  final Section section;
  final ScoutYear year;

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
        widget.section.id,
        widget.year.id,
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
    try {
      for (final (i, photo) in photos.indexed) {
        setState(
          () => _sending = photos.length == 1
              ? 'Envoi du ticket…'
              : 'Envoi du ticket ${i + 1} sur ${photos.length}…',
        );
        final small = await app.shrink(photo);
        if (small == null) {
          unreadable++;
        } else {
          await app.addReceipt(widget.section.id, small);
        }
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

  Future<void> _open(Receipt receipt, {required bool canWrite}) async {
    final app = context.readApp;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => ReceiptDialog(
        receipt: receipt,
        photo: () => app.receiptPhoto(receipt.id),
        save: canWrite
            ? (fields) => app.updateReceipt(receipt.id, fields)
            : null,
        delete: canWrite ? () => app.deleteReceipt(receipt.id) : null,
      ),
    );
    if (changed == true) await _load();
  }

  Widget _tile(Receipt receipt, {required bool canWrite}) {
    final f = receipt.fields;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.receipt_long_outlined),
      title: Text(f.name ?? 'Ticket sans nom'),
      subtitle: Text(
        [
          f.date == null ? 'Sans date' : frDate(f.date!),
          if (!receipt.complete) 'À compléter',
        ].join(' · '),
      ),
      trailing: Text(
        f.amount == null ? '—' : euros(f.amount!),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      onTap: () => _open(receipt, canWrite: canWrite),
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
            Text('Aucun ticket en ${widget.year.label}.'),
          for (final r in got.receipts) _tile(r, canWrite: got.canWrite),
        ],
      ),
    );
  }
}
