import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/receipt_reading.dart';
import '../../data/api.dart';
import '../../data/receipt_device.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';
import 'receipt_dialog.dart';

enum ReceiptSource {
  /// The device's scanner, or the browser's camera.
  camera,

  /// Photos, and PDFs where the device draws them, among the device's files.
  files,
}

String _cameraText(CameraTrouble trouble) => switch (trouble) {
  CameraTrouble.denied =>
    'Le navigateur n’a pas donné accès à la caméra : autorisez-la pour ce site, ou importez plutôt un fichier.',
  CameraTrouble.missing =>
    'Aucune caméra n’a été trouvée : importez plutôt un fichier.',
  CameraTrouble.failed =>
    'La caméra n’a pas pu s’ouvrir, peut-être utilisée par une autre application : importez plutôt un fichier.',
};

/// The files a treasurer photographs or picks from [source]; none if they give up, or when the
/// device fails, which is told. With [pages], they are those of one document.
Future<List<Uint8List>> pickReceiptFiles(
  BuildContext context,
  ReceiptSource source, {
  bool pages = false,
}) async {
  final app = context.readApp;
  final messenger = ScaffoldMessenger.of(context);
  try {
    // A phone without Google Play services has no scanner to open.
    return source == ReceiptSource.camera
        ? await app.takePhotos!(pages: pages)
        : await app.filePick.receipts(pdfs: app.pdfPages != null);
  } on CameraUnavailable catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(_cameraText(e.trouble))));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
  }
  return const [];
}

/// Does [work] behind a window that tells the step it last gave; what fails is told, and gives null.
Future<T?> withProgress<T>(
  BuildContext context,
  Future<T> Function(void Function(String step) tell) work,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final step = ValueNotifier('');
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 3),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: step,
                builder: (_, text, _) => Text(text),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  try {
    return await work((text) => step.value = text);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    return null;
  } finally {
    navigator.pop();
    step.dispose();
  }
}

/// What the device reads on the first pages of a document: a total is on them, or on none.
Future<String> readPages(ReadText readText, Iterable<Uint8List> pages) async =>
    [for (final page in pages.take(3)) await readText(page)].join('\n');

/// Adds to the section [sectionId] the receipts a treasurer photographs or picks from [source]:
/// photos, stored shrunk, or PDFs, stored as they are and read on their first pages. A window
/// tells which is read or sent. The receipts added, in their order.
Future<List<Receipt>> addReceipts(
  BuildContext context,
  int sectionId,
  ReceiptSource source,
) async {
  final app = context.readApp;
  final messenger = ScaffoldMessenger.of(context);
  final pdfPages = app.pdfPages;
  final added = <Receipt>[];
  var unreadable = 0;
  // Once the reading has failed (its files did not come), the files left are not tried.
  var readText = app.readText;
  final files = await pickReceiptFiles(context, source);
  if (files.isEmpty || !context.mounted) return added;

  await withProgress(context, (tell) async {
    for (final (i, file) in files.indexed) {
      final which = files.length == 1
          ? 'du ticket'
          : 'du ticket ${i + 1} sur ${files.length}';
      tell('Lecture $which…');
      final pdf = isPdf(file);
      final stored = pdf
          ? (pdfPages == null ? null : file)
          : await app.shrink(file);
      if (stored == null) {
        unreadable++;
        continue;
      }
      ReceiptReading? reading;
      if (readText != null) {
        try {
          reading = readReceipt(
            await readPages(readText!, pdf ? await pdfPages!(file) : [file]),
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
      tell('Envoi $which…');
      added.add(await app.addReceipt(sectionId, stored, reading: reading));
    }
  });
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

/// Adds receipts to the section [sectionId] from [source] ([addReceipts]): a single one then
/// opens beside the section's [books], for the treasurer to check it and link it to an expense;
/// several are told, with [listed] to see them. Whether any was added.
Future<bool> newReceipts(
  BuildContext context, {
  required int sectionId,
  required bool driveLinked,
  required Future<SectionBooks> Function() books,
  required ReceiptSource source,
  VoidCallback? listed,
}) async {
  if (!driveLinked) {
    showError(context, ApiException(409, 'drive_not_linked'));
    return false;
  }
  final added = await addReceipts(context, sectionId, source);
  if (added.isEmpty || !context.mounted) return added.isNotEmpty;
  if (added.length > 1) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${added.length} tickets ajoutés, à vérifier.'),
        action: listed == null
            ? null
            : SnackBarAction(label: 'Voir', onPressed: listed),
      ),
    );
    return true;
  }
  try {
    final got = await books();
    if (!context.mounted) return true;
    await showDialog<void>(
      context: context,
      builder: (_) => ReceiptDialog(books: got, receipt: added.single),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
  return true;
}

/// A treasurer's button for new receipts: it opens the camera where the device has one, its
/// chevron offering the files instead; elsewhere it opens the files.
class ReceiptButton extends StatelessWidget {
  const ReceiptButton({
    super.key,
    required this.label,
    required this.onAdd,
    this.filled = false,
    this.expand = false,
  });

  final String label;
  final void Function(ReceiptSource source) onAdd;

  /// Beside filled buttons, as on the Compta's page, rather than tonal ones.
  final bool filled;

  /// As wide as its place.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    const fileIcon = DuoIcon(DuoIcons.fileArrowUp);
    if (context.readApp.takePhotos == null) {
      return _button(
        icon: fileIcon,
        label: Text(label),
        onPressed: () => onAdd(ReceiptSource.files),
      );
    }
    // The theme's corners outside, the two halves joined inside.
    final themed = FilledButtonTheme.of(context).style?.shape?.resolve({});
    final outer = themed is RoundedRectangleBorder
        ? themed.borderRadius.resolve(Directionality.of(context)).topLeft
        : const Radius.circular(20);
    const inner = Radius.circular(2);
    final camera = _button(
      icon: const DuoIcon(DuoIcons.camera),
      label: Text(label, overflow: TextOverflow.ellipsis),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: outer, right: inner),
      ),
      onPressed: () => onAdd(ReceiptSource.camera),
    );
    return IntrinsicHeight(
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          expand ? Expanded(child: camera) : Flexible(child: camera),
          const SizedBox(width: 2),
          MenuAnchor(
            menuChildren: [
              MenuItemButton(
                leadingIcon: const DuoIcon(DuoIcons.camera),
                onPressed: () => onAdd(ReceiptSource.camera),
                child: const Text('Prendre une photo'),
              ),
              MenuItemButton(
                leadingIcon: fileIcon,
                onPressed: () => onAdd(ReceiptSource.files),
                child: const Text('Importer un fichier'),
              ),
            ],
            builder: (context, menu, _) => Tooltip(
              message: 'Photo ou fichier',
              child: _button(
                icon: const Icon(LineIcons.caretDown, size: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.horizontal(
                    left: inner,
                    right: outer,
                  ),
                ),
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button({
    required Widget icon,
    Widget? label,
    OutlinedBorder? shape,
    required VoidCallback onPressed,
  }) {
    final style = ButtonStyle(
      shape: shape == null ? null : WidgetStatePropertyAll(shape),
      // The chevron, as narrow as its icon.
      padding: label == null
          ? const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8))
          : null,
      minimumSize: label == null
          ? const WidgetStatePropertyAll(Size(40, 0))
          : null,
    );
    if (label == null) {
      return filled
          ? FilledButton(style: style, onPressed: onPressed, child: icon)
          : FilledButton.tonal(style: style, onPressed: onPressed, child: icon);
    }
    return filled
        ? FilledButton.icon(
            style: style,
            icon: icon,
            label: label,
            onPressed: onPressed,
          )
        : FilledButton.tonalIcon(
            style: style,
            icon: icon,
            label: label,
            onPressed: onPressed,
          );
  }
}
