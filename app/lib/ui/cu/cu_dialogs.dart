import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/cu_pdf.dart';
import '../../core/models.dart';
import '../../core/pdf_file.dart';
import '../dialogs.dart';
import '../file_pages.dart';
import '../icons.dart';
import '../messages.dart';
import '../rich_text.dart';
import '../scope.dart';

/// As large as the server takes a document (server/cu.js).
const _maxPdf = 10 * 1024 * 1024;
const _maxTitle = 100;

/// « 20:00 » as the clock gives and takes it.
String _hourText(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay _hourOf(String text) => TimeOfDay(
  hour: int.parse(text.substring(0, 2)),
  minute: int.parse(text.substring(3)),
);

/// A day, chosen among those of the scouts' archives and those to come.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.day, required this.onPicked});

  final DateTime day;
  final ValueChanged<DateTime> onPicked;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const AppIcon(AppIcons.calendarBlank),
    title: Text(frDayDate(day)),
    subtitle: const Text('Date du CU'),
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: day,
        firstDate: DateTime(1950),
        lastDate: DateTime(DateTime.now().year + 2, 12, 31),
      );
      if (picked != null) onPicked(picked);
    },
  );
}

Widget _errorLine(BuildContext context, String error) => Padding(
  padding: const EdgeInsets.only(bottom: 16),
  child: Text(
    error,
    style: TextStyle(color: Theme.of(context).colorScheme.error),
  ),
);

/// Saves what a form holds, and pops true; the error stays in the form otherwise.
mixin _Saves<T extends StatefulWidget> on State<T> {
  var busy = false;
  String? error;

  Future<void> save(Future<void> Function() write) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await write();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = errorText(e);
        });
      }
    }
  }
}

/// Adds a council on [day], or changes [cu]: its day, and for one added in the app its hours and
/// its place.
class CuDialog extends StatefulWidget {
  const CuDialog({super.key, this.cu, required this.day});

  final Cu? cu;
  final DateTime day;

  @override
  State<CuDialog> createState() => _CuDialogState();
}

class _CuDialogState extends State<CuDialog> with _Saves {
  late var _day = widget.day;
  late var _timed = widget.cu == null || widget.cu!.startsAt != null;
  late var _from = _hourOf(widget.cu?.startsAt ?? '20:00');
  late var _to = _hourOf(widget.cu?.endsAt ?? '22:30');
  late final _place = TextEditingController(text: widget.cu?.place);

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  Widget _hour(String label, TimeOfDay at, ValueChanged<TimeOfDay> set) =>
      OutlinedButton(
        onPressed: () async {
          final picked = await showTimePicker(
            context: context,
            initialTime: at,
          );
          if (picked != null) setState(() => set(picked));
        },
        child: Text('$label ${_hourText(at)}'),
      );

  @override
  Widget build(BuildContext context) {
    final cu = widget.cu;
    return FormDialog(
      title: cu == null
          ? 'Ajouter un CU'
          : cu.added
          ? 'Modifier le CU'
          : 'Changer la date',
      save: busy
          ? null
          : () => save(
              () => context.readApp.saveCu(
                from: cu?.day,
                day: _day,
                startsAt: _timed ? _hourText(_from) : null,
                endsAt: _timed ? _hourText(_to) : null,
                place: _place.text.trim(),
              ),
            ),
      children: [
        if (error case final error?) _errorLine(context, error),
        if (cu == null)
          const Text(
            'Il s’affiche ici et parmi les réunions, dans les Tâches et les Locaux. Il ne va pas dans Google Agenda.',
          )
        else
          const Text(
            'L’ordre du jour et les documents du CU suivent à la nouvelle date.',
          ),
        const SizedBox(height: 8),
        _DayTile(day: _day, onPicked: (d) => setState(() => _day = d)),
        if (cu == null || cu.added) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Avec des heures'),
            value: _timed,
            onChanged: (on) => setState(() => _timed = on),
          ),
          if (_timed)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _hour('De', _from, (t) => _from = t),
                _hour('À', _to, (t) => _to = t),
              ],
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _place,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Lieu (facultatif)'),
          ),
        ],
      ],
    );
  }
}

/// The agenda of [cu], which keeps being published, or not, as it was.
class CuAgendaDialog extends StatefulWidget {
  const CuAgendaDialog({super.key, required this.cu});

  final Cu cu;

  @override
  State<CuAgendaDialog> createState() => _CuAgendaDialogState();
}

class _CuAgendaDialogState extends State<CuAgendaDialog> with _Saves {
  late final _agenda = richTextController(widget.cu.agenda);

  @override
  void dispose() {
    _agenda.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Ordre du jour',
    save: busy
        ? null
        : () => save(
            () => context.readApp.saveCuAgenda(
              widget.cu.day,
              richTextOf(_agenda),
              published: widget.cu.agendaPublished,
            ),
          ),
    children: [
      if (error case final error?) _errorLine(context, error),
      Text('CU du ${frDate(widget.cu.day)}'),
      const SizedBox(height: 16),
      RichTextField(controller: _agenda, label: 'Ordre du jour'),
      const SizedBox(height: 8),
      Text(
        widget.cu.agendaPublished
            ? 'Il est publié : ce que tu enregistres est lu aussitôt par les animateurs et la Route.'
            : 'Il reste un brouillon jusqu’à ce que tu le publies.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

/// The date and the title of a document.
class CuDocumentDialog extends StatefulWidget {
  const CuDocumentDialog({super.key, required this.document});

  final CuDocument document;

  @override
  State<CuDocumentDialog> createState() => _CuDocumentDialogState();
}

class _CuDocumentDialogState extends State<CuDocumentDialog> with _Saves {
  late var _day = widget.document.day;
  late final _title = TextEditingController(text: widget.document.title);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: 'Modifier le document',
    save: busy || _title.text.trim().isEmpty
        ? null
        : () => save(
            () => context.readApp.updateCuDocument(
              widget.document.id,
              _day,
              _title.text.trim(),
            ),
          ),
    children: [
      if (error case final error?) _errorLine(context, error),
      _DayTile(day: _day, onPicked: (d) => setState(() => _day = d)),
      const SizedBox(height: 8),
      TextField(
        controller: _title,
        maxLength: _maxTitle,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Titre'),
        onChanged: (_) => setState(() {}),
      ),
    ],
  );
}

/// A PDF chosen, with what the app read in it.
class _Report {
  _Report(this.name, this.pdf, {this.text, required this.day, this.trouble});

  final String name;
  final Uint8List pdf;
  final String? text;
  DateTime day;

  /// Why it cannot be imported.
  final String? trouble;
  final title = TextEditingController(text: 'Rapport');
}

/// Reads the PDFs [files], proposes the day of the council each is of ([lastCu] when a file does not
/// say it), then sends them one after the other; pops the day of the last one. Those sent stay
/// imported when one fails: the others are left to send again.
class ImportCuDialog extends StatefulWidget {
  const ImportCuDialog({
    super.key,
    required this.files,
    required this.today,
    required this.lastCu,
  });

  final List<({String name, Uint8List bytes})> files;
  final DateTime today;
  final DateTime lastCu;

  @override
  State<ImportCuDialog> createState() => _ImportCuDialogState();
}

class _ImportCuDialogState extends State<ImportCuDialog> {
  final _reports = <_Report>[];
  final _sent = <_Report>[];
  var _busy = false;
  String? _error;

  bool get _reading => _reports.length + _sent.length < widget.files.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _read());
  }

  @override
  void dispose() {
    for (final r in [..._reports, ..._sent]) {
      r.title.dispose();
    }
    super.dispose();
  }

  Future<void> _read() async {
    for (final file in widget.files) {
      // Reading a large file holds the screen for a moment: once the dialog shows that it reads.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
      setState(() => _reports.add(_reportOf(file)));
    }
  }

  _Report _reportOf(({String name, Uint8List bytes}) file) {
    final (:name, :bytes) = file;
    _Report refused(String why) =>
        _Report(name, bytes, day: widget.lastCu, trouble: why);
    if (bytes.length > _maxPdf) {
      return refused('Ce fichier est trop volumineux : 10 Mo au plus.');
    }
    try {
      final text = pdfText(bytes);
      return _Report(
        name,
        bytes,
        text: text,
        day: reportDay(name, text, widget.today) ?? widget.lastCu,
      );
    } on UnreadablePdf {
      return refused('Ce fichier n’est pas un PDF.');
    }
  }

  List<_Report> get _toSend => [
    for (final r in _reports)
      if (r.trouble == null) r,
  ];

  Future<void> _import() async {
    final app = context.readApp;
    setState(() {
      _busy = true;
      _error = null;
    });
    for (final r in _toSend) {
      try {
        await app.importCuDocument(
          day: r.day,
          title: r.title.text.trim(),
          text: r.text,
          pdf: r.pdf,
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = '${r.name} : ${errorText(e)}';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _reports.remove(r);
        _sent.add(r);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _sent.length == 1
              ? 'Document importé.'
              : '${_sent.length} documents importés.',
        ),
      ),
    );
    Navigator.pop(context, _sent.last.day);
  }

  List<Widget> _form(_Report r) {
    final small = Theme.of(context).textTheme.bodySmall;
    return [
      const Divider(height: 32),
      Text(r.name, style: Theme.of(context).textTheme.titleSmall),
      if (r.trouble case final trouble?)
        _errorLine(context, '$trouble Il ne sera pas importé.')
      else ...[
        _DayTile(day: r.day, onPicked: (day) => setState(() => r.day = day)),
        const SizedBox(height: 8),
        TextField(
          controller: r.title,
          enabled: !_busy,
          maxLength: _maxTitle,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Titre'),
          onChanged: (_) => setState(() {}),
        ),
        if (r.text == null)
          Text(
            'Texte non lu (un document scanné, par exemple) : la recherche ne le trouvera que par son titre.',
            style: small,
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ready =
        !_busy &&
        !_reading &&
        _toSend.isNotEmpty &&
        _toSend.every((r) => r.title.text.trim().isNotEmpty);
    return ScreenDialog(
      title: 'Importer des PDF',
      actions: [
        FilledButton(
          onPressed: ready ? _import : null,
          child: const Text('Importer'),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error case final error?) _errorLine(context, error),
            Text(
              _reading
                  ? 'Lecture des fichiers…'
                  : _busy
                  ? 'Envoi du document ${_sent.length + 1} sur ${_sent.length + _toSend.length}…'
                  : 'Vérifie la date du CU de chaque document.',
            ),
            for (final r in _reports) ..._form(r),
          ],
        ),
      ),
    );
  }
}

/// Opens the PDF [title] of the council of [day], to read and to save.
Future<void> showCuDocument(
  BuildContext context, {
  required int id,
  required DateTime day,
  required String title,
}) => showDialog<void>(
  context: context,
  builder: (_) => _DocumentViewer(id: id, day: day, title: title),
);

class _DocumentViewer extends StatefulWidget {
  const _DocumentViewer({
    required this.id,
    required this.day,
    required this.title,
  });

  final int id;
  final DateTime day;
  final String title;

  @override
  State<_DocumentViewer> createState() => _DocumentViewerState();
}

class _DocumentViewerState extends State<_DocumentViewer> {
  late final _pdf = context.readApp.cuDocumentPdf(widget.id);

  Future<void> _download() async {
    final pick = context.readApp.filePick;
    try {
      await pick.savePdf(
        '${isoDate(widget.day)} CU ${widget.title}.pdf',
        await _pdf,
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => ScreenDialog(
    title: widget.title,
    close: 'Fermer',
    actions: [
      IconButton(
        tooltip: 'Télécharger le PDF',
        icon: const AppIcon(AppIcons.filePdf),
        onPressed: _download,
      ),
    ],
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('CU du ${frDate(widget.day)}'),
          const SizedBox(height: 8),
          Expanded(
            child: FilePages(
              file: () => _pdf,
              kind: FileKind.document,
              fills: true,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Opens the [agenda] of the council of [day], to read.
Future<void> showCuAgenda(
  BuildContext context, {
  required DateTime day,
  required List<dynamic> agenda,
}) => showDialog<void>(
  context: context,
  builder: (_) => ScreenDialog(
    title: 'Ordre du jour',
    close: 'Fermer',
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('CU du ${frDate(day)}'),
          const SizedBox(height: 16),
          RichTextView(agenda),
        ],
      ),
    ),
  ),
);
