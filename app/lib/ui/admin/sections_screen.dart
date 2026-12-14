import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/models.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';
import 'section_screen.dart';

class SectionsScreen extends StatefulWidget {
  const SectionsScreen({super.key});

  @override
  State<SectionsScreen> createState() => _SectionsScreenState();
}

class _SectionsScreenState extends State<SectionsScreen> {
  List<Section>? _sections;
  DeskImportDone? _lastDeskImport;
  Object? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final got = await context.readApp.sections();
      if (!mounted) return;
      setState(() {
        _sections = got.sections;
        _lastDeskImport = got.lastDeskImport;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _create() async {
    if (await editSection(context) == true) await _load();
  }

  Future<void> _open(Section section) async {
    await context.push('/admin/sections/${section.id}');
    await _load();
  }

  /// The file is read twice by the server: first to show what the import would do, then, once
  /// confirmed, to do it.
  Future<void> _importDesk() async {
    final app = context.readApp;
    final file = await app.filePick.csv();
    if (file == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final preview = await app.deskImport(file, apply: false);
      if (!mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (_) => _DeskPreview(preview),
      );
      if (go != true) return;
      final done = await app.deskImport(file, apply: true);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Import Desk terminé : ${membersText(done.people)}.'),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (sections == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final last = _lastDeskImport;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.add),
                label: const Text('Nouvelle section'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _importDesk,
                icon: const Icon(Icons.upload_file),
                label: const Text('Importer de Desk'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            last == null
                ? 'Exportez de Desk la liste de tous les membres (CSV), puis importez-la ici.'
                : 'Dernier import Desk le ${frDate(last.at)}${last.by == null ? '' : ' par ${last.by}'} : ${membersText(last.people)}.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (sections.isEmpty) const Text('Aucune section pour l’instant.'),
          for (final s in sections)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BranchLogo(s.branch),
              title: Text(s.name),
              subtitle: Text('${s.branch.label} · ${membersText(s.members!)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(s),
            ),
        ],
      ),
    );
  }
}

/// « Dans Desk : BALADINS GOONIES (BH099B1) »; null for a section Desk does not know.
String? deskOrigin(Section s) => s.deskCode == null
    ? null
    : 'Dans Desk : ${s.deskName ?? 'sans section'} (${s.deskCode})';

/// « 1 membre », « 41 membres ».
String membersText(int n) => '$n membre${n > 1 ? 's' : ''}';

class _DeskPreview extends StatelessWidget {
  const _DeskPreview(this.preview);

  final DeskImport preview;

  @override
  Widget build(BuildContext context) {
    final p = preview;
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall;
    final error = theme.colorScheme.error;
    Widget member(Widget name, String detail) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: name,
      subtitle: Text(detail, style: muted),
    );
    return AlertDialog(
      title: const Text('Importer de Desk ?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${membersText(p.people)} dans le fichier, dont ${p.arriving.length} nouveau${p.arriving.length > 1 ? 'x' : ''}.',
          ),
          for (final m in p.arriving)
            member(NameWithTotem(m.name, m.totem), m.sections.join(', ')),
          if (p.leaving.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              p.leaving.length == 1
                  ? '1 membre n’est plus dans Desk : il sera retiré du registre.'
                  : '${p.leaving.length} membres ne sont plus dans Desk : ils seront retirés du registre.',
              style: TextStyle(color: error),
            ),
            for (final m in p.leaving)
              member(
                NameWithTotem(m.name, m.totem),
                m.sections.isEmpty ? 'Sans section' : m.sections.join(', '),
              ),
          ],
          const SizedBox(height: 8),
          for (final s in p.sections)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(left: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
              leading: BranchLogo(s.branch, size: 40),
              title: Text(s.name),
              subtitle: Text(switch (s.state) {
                DeskSectionState.kept => membersText(s.members),
                DeskSectionState.linked =>
                  '${membersText(s.members)} · rejoint la section du même nom',
                DeskSectionState.created =>
                  '${membersText(s.members)} · nouvelle section',
              }, style: muted),
              children: [
                for (final (function, members) in byFunction(
                  s.people,
                  (m) => m.functions,
                )) ...[
                  const SizedBox(height: 8),
                  Text(
                    '$function (${members.length})',
                    style: theme.textTheme.titleSmall,
                  ),
                  for (final m in members)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: NameWithTotem(m.name, m.totem),
                    ),
                ],
              ],
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Importer'),
        ),
      ],
    );
  }
}

/// Creates a section, or edits [section]; true once saved.
Future<bool?> editSection(BuildContext context, {Section? section}) {
  final app = context.readApp;
  return showDialog<bool>(
    context: context,
    builder: (_) => _SectionDialog(
      section: section,
      save: (name, branch) => section == null
          ? app.createSection(name, branch)
          : app.updateSection(section.id, name, branch),
    ),
  );
}

class BranchLogo extends StatelessWidget {
  const BranchLogo(this.branch, {super.key, this.size = 48});

  final Branch branch;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size / 6),
      child: Image.asset(branch.logo, fit: BoxFit.contain),
    ),
  );
}

class _SectionDialog extends StatefulWidget {
  const _SectionDialog({this.section, required this.save});

  final Section? section;
  final Future<void> Function(String name, Branch branch) save;

  @override
  State<_SectionDialog> createState() => _SectionDialogState();
}

class _SectionDialogState extends State<_SectionDialog> {
  late final _name = TextEditingController(text: widget.section?.name);
  late Branch? _branch = widget.section?.branch;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save(_name.text.trim(), _branch!);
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
    final scheme = Theme.of(context).colorScheme;
    final ready = !_busy && _branch != null && _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(
        widget.section == null ? 'Nouvelle section' : 'Modifier la section',
      ),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: widget.section == null,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
            onChanged: (_) => setState(() {}),
          ),
          if (widget.section case final section? when section.deskCode != null)
            Text(
              '${deskOrigin(section)}. L’import la reconnaît à ce code, quel que soit son nom ici.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 8),
          Text('Branche', style: Theme.of(context).textTheme.titleSmall),
          for (final b in Branch.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              selected: b == _branch,
              selectedTileColor: scheme.secondaryContainer,
              leading: BranchLogo(b, size: 40),
              title: Text(b.label),
              trailing: b == _branch ? const Icon(Icons.check) : null,
              onTap: () => setState(() => _branch = b),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: ready ? _save : null,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
