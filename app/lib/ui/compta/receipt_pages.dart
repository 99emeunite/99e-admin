import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/receipt_reading.dart';
import '../../data/api.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

/// The photo that [file] gives, or the pages of its PDF, one at a time.
class ReceiptPages extends StatefulWidget {
  const ReceiptPages({super.key, required this.file, this.invoice = false});

  final Future<Uint8List> Function() file;
  final bool invoice;

  @override
  State<ReceiptPages> createState() => _ReceiptPagesState();
}

class _ReceiptPagesState extends State<ReceiptPages> {
  /// Null for a PDF, where the device cannot draw one.
  late final Future<List<Uint8List>?> _pages = _draw();
  var _page = 0;

  Future<List<Uint8List>?> _draw() async {
    final pdfPages = context.readApp.pdfPages;
    final file = await widget.file();
    return isPdf(file) ? pdfPages?.call(file) : [file];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _pages,
    builder: (context, got) {
      final pages = got.data;
      if (pages == null &&
          !got.hasError &&
          got.connectionState == ConnectionState.done) {
        return Text(
          widget.invoice
              ? 'Cette facture est un PDF : ouvrez-la dans l’application web pour la voir.'
              : 'Ce ticket est un PDF : ouvrez-le dans l’application web pour le voir.',
        );
      }
      final of = widget.invoice ? 'de la facture' : 'du ticket';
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
                      semanticLabel: pages.length > 1
                          ? 'Page ${_page + 1} $of'
                          : 'Photo $of',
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
                  onPressed: _page == 0 ? null : () => setState(() => _page--),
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
