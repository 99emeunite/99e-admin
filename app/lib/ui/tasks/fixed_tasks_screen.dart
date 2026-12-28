import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../rich_text.dart';
import '../rooms/event_colors.dart';
import '../scope.dart';
import '../shell.dart';
import 'task_icons.dart';

/// The fixed tasks, among which whoever plans the premises' tasks picks: the unit staff and the
/// administrators, who define them here.
class FixedTasksScreen extends StatefulWidget {
  const FixedTasksScreen({super.key});

  @override
  State<FixedTasksScreen> createState() => _FixedTasksScreenState();
}

class _FixedTasksScreenState extends State<FixedTasksScreen>
    with ReloadsWhenBack {
  TasksPage? _page;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final page = await context.readApp.tasks();
      if (!mounted) return;
      setState(() {
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([FixedTask? fixed]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _FixedTaskDialog(fixed: fixed, fixedTasks: _page!.fixedTasks),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(FixedTask fixed) async {
    if (!await confirm(
      context,
      title: 'Supprimer « ${fixed.name} » ?',
      message:
          'Cette tâche ne sera plus proposée. Celles déjà planifiées restent au planning, sous ce nom, sans logo ni couleur.',
      action: 'Supprimer',
    )) {
      return;
    }
    if (!mounted) return;
    try {
      await context.readApp.deleteFixedTask(fixed.id);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  List<Widget> _body(TasksPage page) {
    final small = Theme.of(context).textTheme.bodySmall;
    if (!page.plans) {
      return [
        Text(
          'Le staff d’unité et les administrateurs, qui planifient les tâches des locaux, définissent les tâches fixes.',
          style: small,
        ),
      ];
    }
    return [
      Text(
        'Qui planifie une tâche des locaux la choisit dans cette liste, ou en écrit une autre. Son logo et sa couleur la font reconnaître dans le planning ; sa couleur est aussi celle de Google Agenda.',
        style: small,
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          onPressed: _edit,
          icon: const Icon(LineIcons.plus),
          label: const Text('Nouvelle tâche fixe'),
        ),
      ),
      const SizedBox(height: 16),
      if (page.fixedTasks.isEmpty)
        const Text('Aucune tâche fixe pour l’instant.'),
      for (final f in page.fixedTasks)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: TaskBadge(f, size: 40),
          title: Text(f.name),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Modifier ${f.name}',
                icon: const DuoIcon(DuoIcons.pencilSimple),
                onPressed: () => _edit(f),
              ),
              IconButton(
                tooltip: 'Supprimer ${f.name}',
                icon: const DuoIcon(DuoIcons.trash),
                onPressed: () => _delete(f),
              ),
            ],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return Scaffold(
      appBar: PageBar(title: const Text('Tâches fixes')),
      body: page == null
          ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : PageBody(children: [Text(errorText(_error!))])
          : RefreshIndicator(
              onRefresh: _load,
              child: PageBody(children: _body(page)),
            ),
    );
  }
}

class _FixedTaskDialog extends StatefulWidget {
  const _FixedTaskDialog({this.fixed, required this.fixedTasks});

  final FixedTask? fixed;

  /// Every one, for a new one to take a colour none has.
  final List<FixedTask> fixedTasks;

  @override
  State<_FixedTaskDialog> createState() => _FixedTaskDialogState();
}

class _FixedTaskDialogState extends State<_FixedTaskDialog> {
  late final _name = TextEditingController(text: widget.fixed?.name);
  late final _description = richTextController(widget.fixed?.description);
  late var _icon = widget.fixed?.icon ?? taskIcons.keys.first;
  late var _color = widget.fixed?.color ?? ColorPicker.free(_taskOf);
  var _busy = false;
  String? _error;

  /// The other fixed task of this colour.
  String? _taskOf(int color) => widget.fixedTasks
      .where((f) => f.color == color && f.id != widget.fixed?.id)
      .firstOrNull
      ?.name;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.saveFixedTask(
        widget.fixed?.id,
        name: _name.text.trim(),
        icon: _icon,
        color: _color,
        description: richTextOf(_description),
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

  Widget _iconChoice(String key) {
    final scheme = Theme.of(context).colorScheme;
    final (:name, :icon) = taskIcons[key]!;
    final chosen = key == _icon;
    final color = eventColors[_color]!.color;
    return Semantics(
      button: true,
      selected: chosen,
      child: Tooltip(
        message: name,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _icon = key),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: chosen ? color : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon.line,
              size: 28,
              color: chosen ? inkOn(color) : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    title: widget.fixed == null
        ? 'Nouvelle tâche fixe'
        : 'Modifier la tâche fixe',
    save: _busy || _name.text.trim().isEmpty ? null : _save,
    children: [
      if (_error != null) ...[
        Text(
          _error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        const SizedBox(height: 16),
      ],
      TextField(
        controller: _name,
        autofocus: widget.fixed == null,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nom'),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 8),
      RichTextField(controller: _description, label: 'Description'),
      const SizedBox(height: 16),
      ColorPicker(
        color: _color,
        takenBy: _taskOf,
        onPicked: (color) => setState(() => _color = color),
      ),
      const SizedBox(height: 16),
      Text('Logo : ${taskIcons[_icon]!.name}'),
      const SizedBox(height: 8),
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [for (final key in taskIcons.keys) _iconChoice(key)],
      ),
    ],
  );
}
