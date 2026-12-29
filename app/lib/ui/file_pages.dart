import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/receipt_reading.dart';
import '../data/api.dart';
import 'icons.dart';
import 'messages.dart';
import 'scope.dart';

/// What a [FilePages] shows, as it names it.
enum FileKind {
  receipt(
    'du ticket',
    'Ce ticket est un PDF : ouvre-le dans l’application web pour le voir.',
  ),
  invoice(
    'de la facture',
    'Cette facture est un PDF : ouvre-la dans l’application web pour la voir.',
  );

  const FileKind(this.of, this.notDrawn);

  final String of;

  /// Said of a PDF where the device cannot draw one.
  final String notDrawn;
}

/// The photo that [file] gives, or the pages of its PDF, one at a time.
class FilePages extends StatefulWidget {
  const FilePages({super.key, required this.file, required this.kind});

  final Future<Uint8List> Function() file;
  final FileKind kind;

  @override
  State<FilePages> createState() => _FilePagesState();
}

class _FilePagesState extends State<FilePages> {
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
        return Text(widget.kind.notDrawn);
      }
      final of = widget.kind.of;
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
