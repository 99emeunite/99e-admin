import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'icons.dart';
import 'messages.dart';

/// True when the person confirmed [action].
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// A code or password to pass on, with a button that copies it.
Future<void> showSecret(
  BuildContext context, {
  required String title,
  required String message,
  required String secret,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        const SizedBox(height: 16),
        SelectableText(
          secret,
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontFamily: 'monospace'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Clipboard.setData(ClipboardData(text: secret)),
        child: const Text('Copier'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Fermer'),
      ),
    ],
  ),
);

/// The whole screen on a phone, where the keyboard leaves room for little else; a window on a wider
/// screen. Pops nothing when cancelled.
class ScreenDialog extends StatelessWidget {
  const ScreenDialog({
    super.key,
    required this.title,
    this.actions = const [],
    this.close = 'Annuler',
    required this.body,
  });

  final String title;
  final List<Widget> actions;

  /// What closing it does.
  final String close;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: close,
          icon: const Icon(LineIcons.x),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(title),
        actions: [...actions, const SizedBox(width: 8)],
      ),
      body: body,
    );
    // A Dialog pads itself for the keyboard with an animation, after the field typed in has been
    // brought into view: on a phone the Scaffold makes room for the keyboard at once.
    return MediaQuery.sizeOf(context).width < 600
        ? page
        : Dialog(
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
              child: page,
            ),
          );
  }
}

/// A form in a [ScreenDialog], saved from its bar.
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    required this.save,
    required this.children,
  });

  final String title;

  /// Null while the form cannot be saved.
  final VoidCallback? save;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ScreenDialog(
    title: title,
    actions: [FilledButton(onPressed: save, child: const Text('Enregistrer'))],
    // Not a ListView: the keyboard would push the field typed in out of the ones it builds, and take
    // its focus away.
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// Names something, or renames what is called [name]; pops true once saved.
class NameDialog extends StatefulWidget {
  const NameDialog({
    super.key,
    required this.title,
    this.name,
    required this.maxLength,
    required this.save,
  });

  final String title;
  final String? name;
  final int maxLength;
  final Future<void> Function(String name) save;

  @override
  State<NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<NameDialog> {
  late final _name = TextEditingController(text: widget.name);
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
      await widget.save(_name.text.trim());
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
    final ready = !_busy && _name.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: widget.maxLength,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => ready ? _save() : null,
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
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

/// « 20:00 » as the clock gives and takes it.
String hourText(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay hourOf(String text) => TimeOfDay(
  hour: int.parse(text.substring(0, 2)),
  minute: int.parse(text.substring(3)),
);

/// « [label] 20:00 », which opens the clock to choose another hour.
class HourButton extends StatelessWidget {
  const HourButton(this.label, this.at, this.onPicked, {super.key});

  final String label;
  final TimeOfDay at;
  final ValueChanged<TimeOfDay> onPicked;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: () async {
      final picked = await showTimePicker(context: context, initialTime: at);
      if (picked != null) onPicked(picked);
    },
    child: Text('$label ${hourText(at)}'),
  );
}

/// A day, chosen among those of the scouts' archives and those to come.
class DayTile extends StatelessWidget {
  const DayTile({
    super.key,
    required this.label,
    required this.day,
    required this.onPicked,
  });

  final String label;
  final DateTime day;
  final ValueChanged<DateTime> onPicked;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const AppIcon(AppIcons.calendarBlank),
    title: Text(frDayDate(day)),
    subtitle: Text(label),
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

/// Why a form was not saved, above its fields.
class FormError extends StatelessWidget {
  const FormError(this.error, {super.key});

  final String error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Text(
      error,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// Saves what a form holds, and pops true; the error stays in the form otherwise.
mixin SavesForm<T extends StatefulWidget> on State<T> {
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
