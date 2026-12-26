import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/invoice_reading.dart';
import '../../core/models.dart';
import '../../core/pages_pdf.dart';
import '../../core/receipt_reading.dart';
import '../../core/shrink.dart';
import '../../data/api.dart';
import '../messages.dart';
import '../scope.dart';
import 'add_receipts.dart';
import 'entries.dart';

/// Enters an invoice of [books]' section, [activity]'s if given, from its pages that a treasurer
/// photographs or picks from [source]: a PDF, stored as it is, or photos, stored together as one.
/// What the device reads on them starts its form. Its file is sent once the form is saved, for it
/// to be named in the Drive after what the treasurer checked. True once saved.
Future<bool> newInvoice(
  BuildContext context, {
  required bool driveLinked,
  required Future<SectionBooks> Function() books,
  required ReceiptSource source,
  Activity? activity,
}) async {
  if (!driveLinked) {
    showError(context, ApiException(409, 'drive_not_linked'));
    return false;
  }
  final app = context.readApp;
  final messenger = ScaffoldMessenger.of(context);
  void tell(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));

  final picked = await pickReceiptFiles(context, source, pages: true);
  if (picked.isEmpty || !context.mounted) return false;
  if (picked.length > 1 && picked.any(isPdf)) {
    tell(
      'Une facture à la fois : choisissez un seul PDF, ou les photos de ses pages.',
    );
    return false;
  }

  final got = await withProgress(context, (step) async {
    step('Lecture de la facture…');
    final Uint8List file;
    if (isPdf(picked.first)) {
      file = picked.single;
    } else {
      final photos = [
        for (final photo in picked) await app.shrink(photo, side: maxPageSide),
      ];
      if (photos.contains(null)) {
        tell('Une page n’est pas une photo lisible.');
        return null;
      }
      file = photos.length == 1
          ? photos.single!
          : await pdfOfPhotos([for (final photo in photos) photo!]);
    }
    InvoiceReading? read;
    if (app.readText case final readText?) {
      try {
        read = readInvoice(
          await readPages(
            readText,
            isPdf(picked.first) ? await app.pdfPages!(file) : picked,
          ),
        );
      } catch (_) {
        tell(
          'La lecture automatique n’a pas fonctionné : complétez la facture vous-même.',
        );
      }
    }
    return (file: file, read: read, books: await books());
  });
  if (got == null || !context.mounted) return false;
  return editEntry(
    context,
    got.books,
    CategoryKind.expense,
    activity: activity,
    invoice: (file: got.file, read: got.read),
  );
}
