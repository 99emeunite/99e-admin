import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/models.dart';
import '../icons.dart';
import '../messages.dart';
import '../offline.dart';
import '../scope.dart';
import '../shell.dart';

/// Where the server sends its e-mails, a test of it, and the latest it was asked to send.
class MailScreen extends StatefulWidget {
  const MailScreen({super.key});

  @override
  State<MailScreen> createState() => _MailScreenState();
}

class _MailScreenState extends State<MailScreen> with ReloadsWhenBack {
  ({MailSetup? setup, List<SentEmail> emails})? _mail;
  Object? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void reload() => _load();

  Future<void> _load() async {
    try {
      final mail = await context.readApp.mail();
      if (!mounted) return;
      setState(() {
        _mail = mail;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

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
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  String _sent(SentEmail e) {
    final d = e.sentAt;
    final time =
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return '${frDate(d)} $time · à ${e.to.join(', ')} · par ${e.sentBy ?? 'un compte supprimé'}';
  }

  @override
  Widget build(BuildContext context) {
    final mail = _mail;
    if (mail == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : PageBody(children: [Text(errorText(_error!))]);
    }
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final setup = mail.setup;
    return RefreshIndicator(
      onRefresh: _load,
      child: PageBody(
        children: [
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
              leading: const DuoIcon(DuoIcons.paperPlaneTilt),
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
                icon: const DuoIcon(DuoIcons.paperPlaneTilt),
                label: const Text('Envoyer un e-mail d’essai'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Il part à votre adresse, ${context.app.user!.email}.',
              style: small,
            ),
          ],
          const SizedBox(height: 24),
          Text('Derniers e-mails', style: theme.textTheme.titleMedium),
          if (mail.emails.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Aucun e-mail pour l’instant.'),
            ),
          for (final e in mail.emails)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const DuoIcon(DuoIcons.envelopeSimple),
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
        ],
      ),
    );
  }
}
