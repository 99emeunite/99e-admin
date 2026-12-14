import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';
import '../shell.dart';

class SectionsScreen extends StatefulWidget {
  const SectionsScreen({super.key});

  @override
  State<SectionsScreen> createState() => _SectionsScreenState();
}

class _SectionsScreenState extends State<SectionsScreen> {
  List<Section>? _sections;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final sections = await context.readApp.sections();
      if (!mounted) return;
      setState(() {
        _sections = sections;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// [section] to edit, none to create one; the dialog stays open while the server refuses.
  Future<void> _edit([Section? section]) async {
    final app = context.readApp;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SectionDialog(
        section: section,
        save: (name, branch) => section == null
            ? app.createSection(name, branch)
            : app.updateSection(section.id, name, branch),
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Section section) async {
    if (!await confirm(
      context,
      title: 'Supprimer la section ${section.name} ?',
      message: 'Elle disparaîtra de la liste des sections.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteSection(section.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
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
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.add),
              label: const Text('Nouvelle section'),
            ),
          ),
          const SizedBox(height: 16),
          if (sections.isEmpty) const Text('Aucune section pour l’instant.'),
          for (final s in sections)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: BranchLogo(s.branch),
              title: Text(s.name),
              subtitle: Text(s.branch.label),
              onTap: () => _edit(s),
              trailing: IconButton(
                tooltip: 'Supprimer',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(s),
              ),
            ),
        ],
      ),
    );
  }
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
