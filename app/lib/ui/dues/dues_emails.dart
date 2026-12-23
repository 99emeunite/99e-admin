import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/models.dart';
import '../dialogs.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

/// Sends each of [members], who have dues of [year] still to pay, their e-mail, one after the other;
/// at first those who were sent none yet are chosen. What was sent stays sent when one fails: the
/// others stay chosen.
class SendDuesDialog extends StatefulWidget {
  const SendDuesDialog({super.key, required this.year, required this.members});

  final ScoutYear year;
  final List<DuesMember> members;

  @override
  State<SendDuesDialog> createState() => _SendDuesDialogState();
}

class _SendDuesDialogState extends State<SendDuesDialog> {
  late final _chosen = {
    for (final m in widget.members)
      if (m.emailTo.isNotEmpty && m.emailedAt == null) m.id,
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
    final members = [
      for (final m in widget.members)
        if (_chosen.contains(m.id)) m,
    ];
    for (final m in members) {
      try {
        await app.sendDuesEmail(widget.year.id, m.id);
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = '${m.name} : ${errorText(e)}';
          });
        }
        return;
      }
      // Closed meanwhile: the others are not sent.
      if (!mounted) return;
      setState(() {
        _chosen.remove(m.id);
        _sent.add(m.id);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _sent.length == 1
              ? '1 e-mail envoyé.'
              : '${_sent.length} e-mails envoyés.',
        ),
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _preview(DuesMember m) async {
    try {
      final email = await context.readApp.duesEmail(widget.year.id, m.id);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _PreviewDialog(name: m.name, email: email),
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  String _state(DuesMember m) => _sent.contains(m.id)
      ? 'Envoyé'
      : m.emailedAt == null
      ? 'Pas encore envoyé'
      : 'Déjà envoyé le ${frDate(m.emailedAt!)}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ScreenDialog(
      title: 'E-mails de cotisation',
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
                  'Un e-mail par membre dont la cotisation de ${widget.year.label} n’est pas encore payée : aux parents d’un animé, au membre lui-même s’il est animateur, de la Route ou du staff d’unité. Les réponses arrivent à votre adresse, ${context.app.user!.email}.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                for (final m in widget.members)
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: _chosen.contains(m.id),
                          title: Text(m.name),
                          subtitle: Text(
                            m.emailTo.isEmpty
                                ? 'Aucune adresse e-mail dans Desk'
                                : '${m.emailTo.join(', ')}\n${_state(m)}',
                          ),
                          onChanged: _busy || m.emailTo.isEmpty
                              ? null
                              : (on) => setState(
                                  () => on!
                                      ? _chosen.add(m.id)
                                      : _chosen.remove(m.id),
                                ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Aperçu de l’e-mail pour ${m.name}',
                        icon: const DuoIcon(DuoIcons.magnifyingGlass),
                        onPressed: _busy ? null : () => _preview(m),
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

class _PreviewDialog extends StatelessWidget {
  const _PreviewDialog({required this.name, required this.email});

  final String name;
  final DuesEmail email;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ScreenDialog(
      title: 'E-mail pour $name',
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
            for (final q in email.qrs) ...[
              const SizedBox(height: 16),
              Center(
                // Dark on light whatever the theme, as in the e-mail.
                child: QrImageView(
                  data: q.qr,
                  size: 200,
                  backgroundColor: Colors.white,
                  semanticsLabel: q.label,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                q.label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Changes the text of the unit's dues e-mails; pops true once saved.
class DuesTemplateDialog extends StatefulWidget {
  const DuesTemplateDialog({super.key, required this.template});

  final DuesTemplate template;

  @override
  State<DuesTemplateDialog> createState() => _DuesTemplateDialogState();
}

class _DuesTemplateDialogState extends State<DuesTemplateDialog> {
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
      await context.readApp.setDuesTemplate((
        subject: _subject.text,
        body: _body.text,
      ));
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
      title: 'Texte de l’e-mail',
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
          'Chaque e-mail remplace ces champs, accolades comprises. {QR cotisation} doit rester dans le message. Un texte entre ** et ** est en gras.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 4),
        for (final (field, meaning) in const [
          (
            'salutation',
            '« Chers parents » pour un animé, « Bonjour » et le prénom pour un autre membre',
          ),
          ('prénom', 'le prénom du membre'),
          ('nom', 'son nom'),
          ('section', 'sa section'),
          ('année', 'l’année scoute'),
          ('montant', 'ce qu’il reste à payer de sa cotisation'),
          ('communication', 'la communication du virement'),
          ('QR cotisation', 'le QR code de paiement de la cotisation'),
          ('montant solidaire', 'le montant solidaire de l’année'),
          ('communication solidaire', 'la communication de son virement'),
          ('QR solidaire', 'le QR code du montant solidaire'),
          ('compte', 'l’IBAN du compte par défaut du staff d’unité'),
          ('titulaire', 'le titulaire de ce compte'),
          ('comptable', 'votre nom'),
        ])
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
