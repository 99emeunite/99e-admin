import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../messages.dart';
import '../scope.dart';

/// The reminder to [debtor] as it will leave, and whom to send it to; pops the addresses it was
/// sent to. [reminder] has a preview. [send] sends it to the addresses chosen.
class ReminderDialog extends StatefulWidget {
  const ReminderDialog({
    super.key,
    required this.debtor,
    required this.reminder,
    required this.send,
  });

  final String debtor;
  final DebtorReminder reminder;
  final Future<void> Function(List<String> to) send;

  @override
  State<ReminderDialog> createState() => _ReminderDialogState();
}

class _ReminderDialogState extends State<ReminderDialog> {
  // The debtor's own address at first: a contact is written to when the treasurer chooses so.
  late final _to = {
    for (final r in widget.reminder.recipients)
      if (r.kind == null) r.email,
  };
  var _busy = false;
  String? _error;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final to = [
      for (final r in widget.reminder.recipients)
        if (_to.contains(r.email)) r.email,
    ];
    try {
      await widget.send(to);
      if (mounted) Navigator.pop(context, to);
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
    final small = theme.textTheme.bodySmall;
    final recipients = widget.reminder.recipients;
    final preview = widget.reminder.preview!;
    return ScreenDialog(
      title: 'Rappel à ${widget.debtor}',
      actions: [
        FilledButton(
          onPressed: _busy || _to.isEmpty ? null : _send,
          child: const Text('Envoyer'),
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Destinataires', style: theme.textTheme.titleSmall),
            if (recipients.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Aucune adresse e-mail n’est connue pour ${widget.debtor} : ajoutez-la par « Modifier le débiteur », depuis une de ses recettes.',
                ),
              ),
            for (final r in recipients)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _to.contains(r.email),
                title: Text(r.email),
                subtitle: Text(
                  r.kind == null ? r.name : '${r.kind} · ${r.name}',
                ),
                onChanged: _busy
                    ? null
                    : (checked) => setState(
                        () => checked! ? _to.add(r.email) : _to.remove(r.email),
                      ),
              ),
            const SizedBox(height: 8),
            Text(
              'Les réponses arrivent à votre adresse, ${context.app.user!.email}.',
              style: small,
            ),
            const SizedBox(height: 16),
            Text(preview.subject, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(preview.text.trimRight()),
              ),
            ),
            if (preview.qr case final qr?) ...[
              const SizedBox(height: 16),
              Center(
                // Dark on light whatever the theme, as in the e-mail.
                child: QrImageView(
                  data: qr,
                  size: 200,
                  backgroundColor: Colors.white,
                  semanticsLabel: 'QR code de paiement',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'L’e-mail montre aussi ce QR code de paiement, du montant restant dû.',
                textAlign: TextAlign.center,
                style: small,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
    );
  }
}
