import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'icons.dart';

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
