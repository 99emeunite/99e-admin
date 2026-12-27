import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'dialogs.dart';
import 'icons.dart';
import 'messages.dart';

/// Changes the text of a kind of e-mails. [fields] are those it may hold, each with what it is
/// replaced by, and [note] what the text must keep.
Future<void> editEmailTemplate(
  BuildContext context, {
  required String title,
  required Future<EmailTemplate> Function() load,
  required Future<void> Function(EmailText) save,
  required String note,
  required List<(String, String)> fields,
}) async {
  try {
    final template = await load();
    if (!context.mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _TemplateDialog(
        title: title,
        template: template,
        save: save,
        note: note,
        fields: fields,
      ),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Texte enregistré.')));
    }
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({
    required this.title,
    required this.template,
    required this.save,
    required this.note,
    required this.fields,
  });

  final String title;
  final EmailTemplate template;
  final Future<void> Function(EmailText) save;
  final String note;
  final List<(String, String)> fields;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  late final _subject = TextEditingController(
    text: widget.template.current.subject,
  );
  late final _body = TextEditingController(text: widget.template.current.body);
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.save((subject: _subject.text, body: _body.text));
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
    final ready =
        !_busy &&
        _subject.text.trim().isNotEmpty &&
        _body.text.trim().isNotEmpty;
    return FormDialog(
      title: widget.title,
      save: ready ? _save : null,
      children: [
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: _subject,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Objet',
            counterText: '',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _body,
          minLines: 12,
          maxLines: null,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: 'Message',
            alignLabelWithHint: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        Text('Champs', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          'Chaque e-mail remplace ces champs, accolades comprises. ${widget.note} Un texte entre ** et ** est en gras.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        for (final (field, meaning) in widget.fields)
          Text('{$field} : $meaning', style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const DuoIcon(DuoIcons.clockClockwise),
            label: const Text('Reprendre le texte d’origine'),
            onPressed: _busy
                ? null
                : () => setState(() {
                    _subject.text = widget.template.original.subject;
                    _body.text = widget.template.original.body;
                  }),
          ),
        ),
      ],
    );
  }
}
