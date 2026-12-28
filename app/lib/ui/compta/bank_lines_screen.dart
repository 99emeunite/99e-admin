import 'package:material_ui/material_ui.dart';

import '../../core/bank_statement.dart';
import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';
import 'bank_line_dialog.dart';
import 'entries.dart';
import 'section_bank_accounts.dart';
import 'transfers.dart';

/// The statements of one of a section's bank accounts for a scout year beside its books, for its
/// treasurers: the lines still to match, with what the server suggests for each, the operations no
/// line shows, then the lines matched and those left out of the books. The unit staff's treasurers
/// only read it.
class BankLinesScreen extends StatefulWidget {
  const BankLinesScreen({
    super.key,
    required this.sectionId,
    required this.yearId,
    required this.accountId,
  });

  final int sectionId;
  final int yearId;
  final int accountId;

  @override
  State<BankLinesScreen> createState() => _BankLinesScreenState();
}

class _BankLinesScreenState extends State<BankLinesScreen>
    with ReloadsWhenBack {
  SectionBooks? _books;
  BankLines? _page;
  Object? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    final app = context.readApp;
    try {
      final books = await app.books(widget.sectionId, widget.yearId);
      final page = await app.bankLines(widget.accountId, widget.yearId);
      if (!mounted) return;
      setState(() {
        _books = books;
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _import(SectionBooks books) async {
    final app = context.readApp;
    final messenger = ScaffoldMessenger.of(context);
    void tell(String text) =>
        messenger.showSnackBar(SnackBar(content: Text(text)));
    final file = await app.filePick.xlsx();
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final statement = readArgenta(file);
      if (statement.lines.isEmpty) {
        tell('Ce fichier ne contient aucun mouvement.');
        return;
      }
      final (:added, :known) = await app.importStatement(
        widget.accountId,
        statement,
      );
      final elsewhere = statement.lines
          .where((l) => scoutYearOf(l.date) != books.year.startYear)
          .length;
      tell(
        [
          '${bankLinesText(added)} importé${added > 1 ? 's' : ''}',
          if (known > 0) '$known déjà connu${known > 1 ? 's' : ''}',
          if (elsewhere > 0) '$elsewhere d’une autre année scoute',
        ].join(' · '),
      );
      await _load();
    } on UnreadableStatement catch (e) {
      tell(_unreadable(e));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _unreadable(UnreadableStatement e) => switch (e) {
    UnreadableStatement(missing: [_, ...]) =>
      'Ce fichier n’est pas un extrait d’Argenta : il y manque ${e.missing.map((c) => '« $c »').join(', ')}.',
    UnreadableStatement(:final row?) =>
      'La ligne $row du fichier est incomplète : exporte-le à nouveau depuis Argenta.',
    _ =>
      'Ce fichier n’est pas un extrait d’Argenta au format Excel (.xlsx), d’un seul compte.',
  };

  Future<void> _accept(List<BankLine> lines) async {
    setState(() => _busy = true);
    try {
      await context.readApp.matchBankLines(widget.accountId, [
        for (final l in lines)
          (lineId: l.id, operations: l.suggested, ignored: false),
      ]);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(SectionBooks books, BankLines page, BankLine line) async {
    if (await matchBankLine(context, books, page, line)) await _load();
  }

  /// Null for who only reads the books, and for an operation of another scout year, which its own
  /// page changes.
  VoidCallback? _edit(SectionBooks books, BankOperation o) {
    if (!books.canWrite) return null;
    final entry = books.entries.where((e) => e.id == o.entryId).firstOrNull;
    final transfer = books.transfers
        .where((t) => t.id == o.transferId)
        .firstOrNull;
    if (entry == null && transfer == null) return null;
    return () async {
      final changed = entry != null
          ? await editEntry(context, books, entry.kind, entry: entry)
          : await editTransfer(context, books, transfer: transfer);
      if (changed) await _load();
    };
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 24),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.secondary,
      ),
    ),
  );

  Widget _amount(int cents) =>
      Text(signedEuros(cents), style: Theme.of(context).textTheme.titleSmall);

  static String _named(List<BankOperation> operations) =>
      operations.map(bankOperationTitle).join(' + ');

  Widget _line(SectionBooks books, BankLines page, BankLine line) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(bankLineTitle(line)),
    subtitle: Text(
      [
        [
          frDate(line.date),
          if (line.counterpartyName != null) line.label,
        ].join(' · '),
        ?line.communication,
        if (line.matched) '→ ${_named(line.operations)}',
        if (line.operations.isNotEmpty && !line.matched)
          '→ ${_named(line.operations)} · reste ${signedEuros(line.rest)}',
      ].join('\n'),
    ),
    trailing: _amount(line.amount),
    onTap: books.canWrite ? () => _open(books, page, line) : null,
  );

  Widget _suggestion(BankLine line) => Padding(
    padding: const EdgeInsets.only(left: 16, bottom: 8),
    child: Row(
      spacing: 8,
      children: [
        Expanded(
          child: Text(
            [
              'Proposé : ${_named(line.suggested)}',
              for (final o in line.suggested) bankOperationDetail(o),
            ].join('\n'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        FilledButton.tonal(
          onPressed: _busy ? null : () => _accept([line]),
          child: const Text('Rapprocher'),
        ),
      ],
    ),
  );

  List<Widget> _content(SectionBooks books, BankLines page) {
    final lines = page.lines;
    final open = [
      for (final l in lines)
        if (!l.ignored && !l.matched) l,
    ];
    final matched = [
      for (final l in lines)
        if (l.matched) l,
    ];
    final ignored = [
      for (final l in lines)
        if (l.ignored) l,
    ];
    final suggested = [
      for (final l in open)
        if (l.suggested.isNotEmpty) l,
    ];
    final absent = lines.isEmpty
        ? const <BankOperation>[]
        : [
            for (final o in page.operations)
              if (!o.outstanding &&
                  !o.date.isBefore(lines.last.date) &&
                  !o.date.isAfter(lines.first.date))
                o,
          ];
    return [
      Text(
        lines.isEmpty
            ? 'Aucun extrait importé en ${books.year.label}.${books.canWrite ? ' Dans la banque par internet d’Argenta, exporte les opérations du compte au format Excel (.xlsx), puis importe ce fichier ici.' : ''}'
            : '${bankLinesText(lines.length)} du ${frDate(lines.last.date)} au ${frDate(lines.first.date)} · ${open.isEmpty ? 'tout est rapproché' : '${open.length} à rapprocher'}',
      ),
      if (books.canWrite) ...[
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(
              icon: const AppIcon(AppIcons.fileArrowUp),
              label: const Text('Importer un extrait'),
              onPressed: _busy ? null : () => _import(books),
            ),
            if (suggested.length > 1)
              FilledButton.tonalIcon(
                icon: const Icon(LineIcons.check),
                label: Text('Accepter les ${suggested.length} propositions'),
                onPressed: _busy ? null : () => _accept(suggested),
              ),
          ],
        ),
      ],
      if (open.isNotEmpty) _heading('À rapprocher'),
      for (final l in open) ...[
        _line(books, page, l),
        if (books.canWrite && l.suggested.isNotEmpty) _suggestion(l),
      ],
      if (absent.isNotEmpty) ...[
        _heading('Dans la comptabilité, pas sur les extraits'),
        for (final o in absent)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(bankOperationTitle(o)),
            subtitle: Text(bankOperationDetail(o)),
            trailing: _amount(o.amount),
            onTap: _edit(books, o),
          ),
      ],
      if (matched.isNotEmpty) _heading('Rapprochés'),
      for (final l in matched) _line(books, page, l),
      if (ignored.isNotEmpty) _heading('Hors de la comptabilité'),
      for (final l in ignored) _line(books, page, l),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final books = _books;
    final page = _page;
    return Scaffold(
      appBar: PageBar(
        title: books == null || page == null
            ? const Text('Extraits de compte')
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(accountName(page.account)),
                  Text(
                    'Extraits · ${books.section.name} · ${books.year.label}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
      ),
      body: books == null || page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(children: _content(books, page)),
            ),
    );
  }
}
