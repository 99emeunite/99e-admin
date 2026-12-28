import 'package:material_ui/material_ui.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../scope.dart';

const mailTitle = 'E-mails';

/// Where the server sends its e-mails, a test of it, and the latest it was asked to send: those that
/// did not leave first, and a few of them until the administrator asks for more.
class MailPart extends StatefulWidget {
  const MailPart({
    super.key,
    required this.setup,
    required this.emails,
    required this.onSent,
  });

  final MailSetup? setup;
  final List<SentEmail> emails;

  /// Reads the e-mails again.
  final Future<void> Function() onSent;

  @override
  State<MailPart> createState() => _MailPartState();
}

class _MailPartState extends State<MailPart> {
  static const _shownAtFirst = 10;

  var _busy = false;
  var _all = false;

  Future<void> _sendTest() async {
    final app = context.readApp;
    setState(() => _busy = true);
    try {
      await app.sendTestEmail();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('E-mail d’essai envoyé à ${app.user!.email}.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
    // One that did not leave is listed too, with the SMTP server's answer.
    await widget.onSent();
    if (mounted) setState(() => _busy = false);
  }

  String _sent(SentEmail e) {
    final d = e.sentAt;
    return '${frDate(d)} ${frTime(d)} · à ${e.to.join(', ')} · par ${e.sentBy ?? 'un compte supprimé'}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final setup = widget.setup;
    final emails = [
      for (final e in widget.emails)
        if (e.error != null) e,
      for (final e in widget.emails)
        if (e.error == null) e,
    ];
    final shown = _all ? emails : emails.take(_shownAtFirst).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(mailTitle, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(
          '$appName envoie ses e-mails par le serveur d’envoi (SMTP) que lui donne la configuration du serveur. Un serveur de test n’écrit jamais à un membre : ses e-mails restent dans une boîte de test, ou ne vont qu’à ses adresses de test.',
          style: small,
        ),
        const SizedBox(height: 16),
        if (setup == null)
          const Text(
            'Ce serveur n’envoie aucun e-mail : sa configuration ne lui donne pas de serveur d’envoi.',
          )
        else ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.paperPlaneTilt),
            title: Text('Envoi par ${setup.host}:${setup.port}'),
            subtitle: Text(
              setup.user == null
                  ? 'Sans identifiant'
                  : 'Sous l’identifiant ${setup.user}',
            ),
          ),
          Text('Au nom de ${setup.from}'),
          if (setup.onlyTo.isNotEmpty)
            Text(
              'Seules ces adresses reçoivent des e-mails : ${setup.onlyTo.join(', ')}.',
            ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _busy ? null : _sendTest,
              icon: const AppIcon(AppIcons.paperPlaneTilt),
              label: const Text('Envoyer un e-mail d’essai'),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Il part à ton adresse, ${context.app.user!.email}.',
            style: small,
          ),
        ],
        const SizedBox(height: 24),
        Text('Derniers e-mails', style: theme.textTheme.titleMedium),
        if (emails.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Aucun e-mail pour l’instant.'),
          ),
        for (final e in shown)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const AppIcon(AppIcons.envelopeSimple),
            title: Text(e.subject),
            subtitle: Text.rich(
              TextSpan(
                text: _sent(e),
                children: [
                  if (e.error != null)
                    TextSpan(
                      text: '\nNon parti : ${e.error}',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                ],
              ),
            ),
          ),
        if (shown.length < emails.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: const Text('Afficher plus'),
            ),
          ),
      ],
    );
  }
}
