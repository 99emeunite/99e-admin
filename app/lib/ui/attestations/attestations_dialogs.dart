import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/attestations_pdf.dart';
import '../../core/models.dart';
import '../../core/pdf_file.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

/// Reads [file], the PDF of all the attestations of a year, then sends the server each child's,
/// one after the other; pops the year of expenses they were imported for. Those sent stay imported
/// when one fails: importing the file again replaces them.
class ImportAttestationsDialog extends StatefulWidget {
  const ImportAttestationsDialog({super.key, required this.file});

  final Uint8List file;

  @override
  State<ImportAttestationsDialog> createState() =>
      _ImportAttestationsDialogState();
}

class _ImportAttestationsDialogState extends State<ImportAttestationsDialog> {
  List<AttestationPdf>? _read;

  /// The year and number of each already imported for the years of [_read]: importing it again
  /// replaces it. An attestation with no number is never replaced.
  Set<(int, String)>? _imported;
  String? _trouble;
  var _sent = 0;
  var _busy = false;
  String? _error;

  /// The year most of them say, else the one before this one: the file comes in the spring.
  late final int _year = () {
    final years = [for (final a in _read!) ?a.year];
    if (years.isEmpty) return DateTime.now().year - 1;
    final counts = <int, int>{};
    for (final y in years) {
      counts[y] = (counts[y] ?? 0) + 1;
    }
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }();

  @override
  void initState() {
    super.initState();
    // Reading a large file holds the screen for a moment: once the dialog shows that it reads.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => Future<void>.delayed(const Duration(milliseconds: 50), _readFile),
    );
  }

  Future<void> _readFile() async {
    if (!mounted) return;
    final app = context.readApp;
    try {
      final read = splitAttestations(widget.file);
      setState(() => _read = read);
    } on UnreadablePdf catch (e) {
      setState(
        () => _trouble = switch (e.trouble) {
          PdfTrouble.notPdf => 'Ce fichier n’est pas un PDF.',
          PdfTrouble.encrypted =>
            'Ce PDF est protégé par un mot de passe : il ne peut pas être lu.',
          PdfTrouble.broken => 'Ce PDF est abîmé : il ne peut pas être lu.',
        },
      );
      return;
    } on NoAttestation {
      setState(
        () => _trouble =
            'Ce PDF n’a aucune page « Aux parents de » : ce ne sont pas les attestations fiscales des Scouts.',
      );
      return;
    }
    try {
      final imported = {
        for (final year in {for (final a in _read!) a.year ?? _year})
          for (final a in await app.attestations(year))
            if (a.number case final n?) (year, n),
      };
      if (mounted) setState(() => _imported = imported);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  bool _replaces(AttestationPdf a) =>
      _imported?.contains((a.year ?? _year, a.number)) ?? false;

  Future<void> _import() async {
    final app = context.readApp;
    setState(() {
      _busy = true;
      _error = null;
    });
    final read = _read!;
    while (_sent < read.length) {
      final a = read[_sent];
      try {
        await app.importAttestation(a, a.year ?? _year);
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = '${_shown(a)} : ${errorText(e)}';
          });
        }
        return;
      }
      if (!mounted) return;
      setState(() => _sent++);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          read.length == 1
              ? '1 attestation importée.'
              : '${read.length} attestations importées.',
        ),
      ),
    );
    Navigator.pop(context, _year);
  }

  String _summary(List<AttestationPdf> read) {
    final replaced = read.where(_replaces).length;
    final all = read.length == 1
        ? 'Une attestation des dépenses de $_year'
        : '${read.length} attestations des dépenses de $_year';
    return switch (replaced) {
      0 => '$all.',
      1 when read.length == 1 =>
        '$all, déjà importée : elle remplace celle du même numéro.',
      1 => '$all, dont 1 déjà importée : elle remplace celle du même numéro.',
      _ =>
        '$all, dont $replaced déjà importées : elles remplacent celles du même numéro.',
    };
  }

  static String _shown(AttestationPdf a) =>
      a.name.isEmpty ? 'Nom illisible' : a.name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final read = _read;
    return ScreenDialog(
      title: 'Importer les attestations',
      close: 'Fermer',
      actions: [
        if (read != null)
          FilledButton(
            onPressed: _busy || _sent == read.length ? null : _import,
            child: Text(
              _busy
                  ? 'Encore ${read.length - _sent}…'
                  : 'Importer (${read.length - _sent})',
            ),
          ),
      ],
      body: _trouble != null
          ? Padding(padding: const EdgeInsets.all(16), child: Text(_trouble!))
          : read == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_busy) LinearProgressIndicator(value: _sent / read.length),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      _error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(_summary(read)),
                      const SizedBox(height: 8),
                      for (final (i, a) in read.indexed)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: i < _sent
                              ? const Icon(LineIcons.check)
                              : const AppIcon(AppIcons.certificate),
                          title: Text(_shown(a)),
                          subtitle: Text(
                            [
                              if (a.birthDate case final b?)
                                'Date de naissance : ${frDate(DateTime.parse(b))}',
                              if (a.number case final n?) 'n° $n',
                              if (_replaces(a)) 'Déjà importée : remplacée',
                            ].join(' · '),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Sends each of [attestations] chosen to the parents, one after the other; at first those that can
/// be sent and were not yet. What was sent stays sent when one fails: the others stay chosen.
class SendAttestationsDialog extends StatefulWidget {
  const SendAttestationsDialog({
    super.key,
    required this.year,
    required this.attestations,
  });

  final int year;
  final List<Attestation> attestations;

  @override
  State<SendAttestationsDialog> createState() => _SendAttestationsDialogState();
}

class _SendAttestationsDialogState extends State<SendAttestationsDialog> {
  late final _sendable = {
    for (final a in widget.attestations)
      if (a.sendable) a.id,
  };
  late final _chosen = {
    for (final a in widget.attestations)
      if (a.sendable && a.sentAt == null) a.id,
  };
  final _sent = <int>{};
  var _busy = false;
  String? _error;

  Future<void> _send() async {
    final app = context.readApp;
    setState(() {
      _busy = true;
      _error = null;
    });
    for (final a in [
      for (final a in widget.attestations)
        if (_chosen.contains(a.id)) a,
    ]) {
      try {
        await app.sendAttestation(a.id);
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = '${a.child} : ${errorText(e)}';
          });
        }
        return;
      }
      // Closed meanwhile: the others are not sent.
      if (!mounted) return;
      setState(() {
        _chosen.remove(a.id);
        _sent.add(a.id);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _sent.length == 1
              ? '1 attestation envoyée.'
              : '${_sent.length} attestations envoyées.',
        ),
      ),
    );
    Navigator.pop(context);
  }

  String _state(Attestation a) {
    if (!a.sendable) {
      return a.person == null
          ? 'Aucun membre de ce nom dans l’unité'
          : 'Aucune adresse e-mail dans Desk';
    }
    return [
      a.emailTo.join(', '),
      if (_sent.contains(a.id))
        'Envoyée'
      else
        switch (a.sentAt) {
          null => 'Pas encore envoyée',
          final at => 'Déjà envoyée le ${frDate(at)}',
        },
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ScreenDialog(
      title: 'Attestations ${widget.year}',
      close: 'Fermer',
      actions: [
        FilledButton(
          onPressed: _busy || _chosen.isEmpty ? null : _send,
          child: Text(
            _busy ? 'Encore ${_chosen.length}…' : 'Envoyer (${_chosen.length})',
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                _error!,
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Un e-mail par enfant, à ses parents d’après Desk (ou à lui-même si Desk ne donne aucune adresse de ses parents), sinon aux adresses encodées à la main, avec son attestation en pièce jointe. Il part au nom du staff d’unité. Les réponses arrivent à admin@99eme.be.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: _busy || _chosen.isEmpty
                          ? null
                          : () => setState(_chosen.clear),
                      child: const Text('Tout décocher'),
                    ),
                    TextButton(
                      onPressed: _busy || _chosen.length == _sendable.length
                          ? null
                          : () => setState(() => _chosen.addAll(_sendable)),
                      child: const Text('Tout cocher'),
                    ),
                  ],
                ),
                for (final a in widget.attestations)
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _chosen.contains(a.id),
                          title: Text(a.child),
                          subtitle: Text(_state(a)),
                          onChanged: _busy || !a.sendable
                              ? null
                              : (on) => setState(
                                  () => on!
                                      ? _chosen.add(a.id)
                                      : _chosen.remove(a.id),
                                ),
                        ),
                      ),
                      if (a.person != null || a.sendable)
                        IconButton(
                          tooltip: 'Aperçu de l’e-mail pour ${a.child}',
                          icon: const AppIcon(AppIcons.magnifyingGlass),
                          onPressed: _busy
                              ? null
                              : () => showAttestationEmail(context, a),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Types the addresses [attestation] goes to while Desk gives none; pops true once saved.
class AttestationEmailsDialog extends StatefulWidget {
  const AttestationEmailsDialog({super.key, required this.attestation});

  final Attestation attestation;

  @override
  State<AttestationEmailsDialog> createState() =>
      _AttestationEmailsDialogState();
}

class _AttestationEmailsDialogState extends State<AttestationEmailsDialog> {
  late final _emails = TextEditingController(
    text: widget.attestation.emailTo.join('\n'),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _emails.dispose();
    super.dispose();
  }

  List<String> get _typed => [
    for (final e in _emails.text.split(RegExp(r'[\s,;]+')))
      if (e.isNotEmpty) e,
  ];

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.typeAttestationEmails(
        widget.attestation.id,
        _typed,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.attestation;
    return FormDialog(
      title: 'Adresses e-mail',
      // Emptying the field takes back the addresses typed before.
      save: !_busy && (_typed.isNotEmpty || a.emailsTyped) ? _save : null,
      children: [
        Text(
          'L’attestation de ${a.child} part à ces adresses, tant que Desk n’en donne aucune pour l’enfant ou ses parents.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _emails,
          autofocus: true,
          keyboardType: TextInputType.multiline,
          minLines: 2,
          maxLines: 6,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Une ou plusieurs adresses',
            helperText: 'Une par ligne, ou séparées par une virgule',
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}

/// The e-mail that would bring [a] to the parents.
Future<void> showAttestationEmail(BuildContext context, Attestation a) async {
  try {
    final email = await context.readApp.attestationEmail(a.id);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return ScreenDialog(
          title: 'E-mail pour ${a.child}',
          close: 'Fermer',
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  email.to.isEmpty
                      ? 'Aucune adresse e-mail dans Desk'
                      : 'À ${email.to.join(', ')}',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(email.subject, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(email.text.trimRight()),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const AppIcon(AppIcons.paperclip),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        email.attachment,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}
