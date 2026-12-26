import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../branch_logo.dart';
import '../messages.dart';

/// Defines an activity of [year], or edits [activity]; pops true once saved. With [sections], the
/// activity is common and lists those checked among them.
class ActivityDialog extends StatefulWidget {
  const ActivityDialog({
    super.key,
    required this.title,
    required this.year,
    this.activity,
    this.sections,
    required this.save,
  });

  final String title;
  final ScoutYear year;
  final Activity? activity;
  final List<Section>? sections;
  final Future<void> Function(String name, List<int> sectionIds) save;

  @override
  State<ActivityDialog> createState() => _ActivityDialogState();
}

class _ActivityDialogState extends State<ActivityDialog> {
  late final _name = TextEditingController(text: widget.activity?.name);
  late final _checked = {...?widget.activity?.sectionIds};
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
      await widget.save(_name.text.trim(), [
        for (final s in widget.sections ?? const <Section>[])
          if (_checked.contains(s.id)) s.id,
      ]);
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
    final theme = Theme.of(context);
    final sections = widget.sections;
    final ready =
        !_busy &&
        _name.text.trim().isNotEmpty &&
        (sections == null || _checked.isNotEmpty);
    return AlertDialog(
      title: Text(widget.title),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Année scoute ${widget.year.label}',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            autofocus: widget.activity == null,
            maxLength: 80,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => ready && sections == null ? _save() : null,
          ),
          if (sections != null) ...[
            Text('Sections', style: theme.textTheme.titleSmall),
            for (final s in sections)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                secondary: BranchLogo(s.branch, size: 32),
                title: Text(s.name),
                value: _checked.contains(s.id),
                onChanged: (on) => setState(
                  () => on! ? _checked.add(s.id) : _checked.remove(s.id),
                ),
              ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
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
