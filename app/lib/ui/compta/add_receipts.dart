import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/receipt_reading.dart';
import '../../data/receipt_device.dart';
import '../messages.dart';
import '../scope.dart';

/// The total of an invoice is on its first pages, or on none.
const _pagesRead = 3;

/// Adds to the section [sectionId] the files a treasurer picks: photos, stored shrunk, or with
/// [pdfPages] PDFs, stored as they are and read on their first pages. [progress] tells which
/// file is read or sent. The receipts added, in their order.
Future<List<Receipt>> addReceipts(
  BuildContext context,
  int sectionId,
  Future<List<Uint8List>> Function() pick, {
  PdfPages? pdfPages,
  required void Function(String step) progress,
}) async {
  final app = context.readApp;
  final messenger = ScaffoldMessenger.of(context);
  final added = <Receipt>[];
  var unreadable = 0;
  // Once the reading has failed (its files did not come), the files left are not tried.
  var readText = app.readText;
  try {
    // A phone without Google Play services has no scanner to open.
    final files = await pick();
    if (files.isEmpty || !context.mounted) return added;
    for (final (i, file) in files.indexed) {
      final which = files.length == 1
          ? 'du ticket'
          : 'du ticket ${i + 1} sur ${files.length}';
      progress('Lecture $which…');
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
      if (!context.mounted) return added;
      progress('Envoi $which…');
      added.add(await app.addReceipt(sectionId, stored, reading));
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
  return added;
}
