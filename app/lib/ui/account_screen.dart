import 'package:material_ui/material_ui.dart';

import 'dialogs.dart';
import 'icons.dart';
import 'messages.dart';
import 'scope.dart';
import 'shell.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  var _busy = false;

  /// The Google client the server announces; null when it offers no Google sign-in here.
  String? _googleClientId;

  @override
  void initState() {
    super.initState();
    context.readApp
        .authStatus()
        .then((s) {
          if (mounted) setState(() => _googleClientId = s.googleClientId);
        })
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _changePassword(bool hasPassword) => _run(() async {
    await context.readApp.changePassword(
      current: hasPassword ? _current.text : null,
      next: _next.text,
    );
    _current.clear();
    _next.clear();
  }, hasPassword ? 'Mot de passe changé.' : 'Mot de passe défini.');

  void _linkGoogle() => _run(() async {
    final app = context.readApp;
    final token = await app.googleIdToken(_googleClientId!);
    if (token != null) await app.linkGoogle(token);
  }, 'Compte Google lié.');

  /// What waits to be sent stays on the device, for the day the member signs in on it again.
  Future<void> _signOut() async {
    final app = context.readApp;
    final waiting = app.waiting.length;
    if (waiting > 0 &&
        !await confirm(
          context,
          title: 'Se déconnecter ?',
          message: waiting == 1
              ? 'Une saisie attend d’être envoyée : elle restera sur cet appareil, et partira quand vous vous y reconnecterez.'
              : '$waiting saisies attendent d’être envoyées : elles resteront sur cet appareil, et partiront quand vous vous y reconnecterez.',
          action: 'Se déconnecter',
        )) {
      return;
    }
    await app.logout();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    // Signed out a moment ago: the sign-in page is on its way.
    final user = app.user;
    if (user == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return PageBody(
      children: [
        Text(user.name, style: theme.textTheme.headlineSmall),
        Text(user.email),
        if (user.isAdmin) const Text('Administrateur'),
        const SizedBox(height: 32),
        Text('Mot de passe', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (user.hasPassword) ...[
          TextField(
            controller: _current,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Mot de passe actuel'),
          ),
          const SizedBox(height: 12),
        ] else
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Vous vous connectez avec Google. Un mot de passe vous permet aussi de vous connecter sans lui.',
            ),
          ),
        TextField(
          controller: _next,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: const InputDecoration(
            labelText: 'Nouveau mot de passe',
            helperText: 'Au moins 8 caractères',
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            onPressed: _busy ? null : () => _changePassword(user.hasPassword),
            child: Text(
              user.hasPassword
                  ? 'Changer le mot de passe'
                  : 'Définir un mot de passe',
            ),
          ),
        ),
        const SizedBox(height: 32),
        Text('Google', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (user.googleEmail != null) ...[
          Text('Lié au compte Google ${user.googleEmail}.'),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: _busy || !user.hasPassword
                  ? null
                  : () => _run(app.unlinkGoogle, 'Compte Google délié.'),
              child: const Text('Délier Google'),
            ),
          ),
          if (!user.hasPassword)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Définissez d’abord un mot de passe : sans Google, vous ne pourriez plus vous connecter.',
              ),
            ),
        ] else if (_googleClientId != null)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: _busy ? null : _linkGoogle,
              child: const Text('Lier un compte Google'),
            ),
          )
        else
          const Text('La connexion avec Google n’est pas proposée ici.'),
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : _signOut,
            icon: const DuoIcon(DuoIcons.signOut),
            label: const Text('Se déconnecter'),
          ),
        ),
      ],
    );
  }
}
