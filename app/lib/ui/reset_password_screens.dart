import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'branch_logo.dart';
import 'messages.dart';
import 'router.dart';
import 'scope.dart';

/// Asks for the e-mail whose link opens [ResetPasswordScreen].
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email});

  /// As already typed on the sign-in.
  final String? email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email);
  String? _sentTo;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.requestPasswordReset(email);
      if (mounted) setState(() => _sentTo = email);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _PasswordPage(
    title: 'Mot de passe oublié',
    error: _error,
    children: [
      if (_sentTo case final email?)
        Text(
          'Si un compte existe à l’adresse $email, un e-mail y arrive dans quelques minutes. Ouvre son lien dans l’heure pour choisir un nouveau mot de passe.\n\nRien reçu ? Regarde dans les courriers indésirables, ou adresse-toi à un administrateur.',
        )
      else ...[
        const Text(
          'Indique l’adresse e-mail de ton compte : tu y recevras un lien pour choisir un nouveau mot de passe.',
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Adresse e-mail'),
          onSubmitted: (_) => _busy ? null : _send(),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: const Text('Recevoir le lien'),
        ),
      ],
      const SizedBox(height: 8),
      TextButton(
        onPressed: () => context.go(signInPath),
        child: const Text('Retour à la connexion'),
      ),
    ],
  );
}

/// Where the link of the e-mail opens.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key, required this.token});

  final String token;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _password = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.readApp.choosePassword(widget.token, _password.text);
      if (mounted) context.go('/');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _PasswordPage(
    title: 'Nouveau mot de passe',
    error: _error,
    children: [
      TextField(
        controller: _password,
        obscureText: true,
        autofillHints: const [AutofillHints.newPassword],
        decoration: const InputDecoration(
          labelText: 'Nouveau mot de passe',
          helperText: 'Au moins 8 caractères',
        ),
        onSubmitted: (_) => _busy ? null : _save(),
      ),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: const Text('Enregistrer et me connecter'),
      ),
      const SizedBox(height: 8),
      TextButton(
        onPressed: _busy ? null : () => context.go(forgotPasswordPath),
        child: const Text('Demander un nouveau lien'),
      ),
    ],
  );
}

/// Laid out as the sign-in.
class _PasswordPage extends StatelessWidget {
  const _PasswordPage({
    required this.title,
    required this.error,
    required this.children,
  });

  final String title;
  final String? error;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: UnitLogo(size: 104)),
                    const SizedBox(height: 16),
                    Text(
                      title,
                      style: theme.textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (error case final error?) ...[
                      Text(
                        error,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                      const SizedBox(height: 16),
                    ],
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
