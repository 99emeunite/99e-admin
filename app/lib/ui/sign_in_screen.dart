import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_info.dart';
import '../core/models.dart';
import '../data/api.dart';
import '../data/app_state.dart';
import 'branch_logo.dart';
import 'messages.dart';
import 'router.dart';
import 'scope.dart';

enum _Mode { signIn, signUp }

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.inviteCode});

  /// From the link of an invite's e-mail (server/admin.js).
  final String? inviteCode;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  AuthStatus? _status;
  Object? _loadError;
  var _mode = _Mode.signIn;
  var _busy = false;
  String? _error;

  /// A Google account without an account here, kept while its owner types the invite code: on the
  /// web, the code Google gave can be exchanged once only.
  String? _pendingGoogleToken;

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _invite = TextEditingController();
  final _setupCode = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.inviteCode case final code?) {
      _mode = _Mode.signUp;
      _invite.text = spacedCode(code);
    }
    _load();
  }

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _invite, _setupCode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final status = await context.readApp.authStatus();
      if (mounted) setState(() => _status = status);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  bool get _creating => _status!.needsSetup || _mode == _Mode.signUp;
  String? get _inviteCode =>
      _mode == _Mode.signUp && _invite.text.trim().isNotEmpty
      ? _invite.text.trim()
      : null;
  String? get _setup => _status!.needsSetup ? _setupCode.text.trim() : null;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        if (e.code == 'invite_required') {
          _mode = _Mode.signUp;
          _error =
              'Ce compte Google n’a pas encore de compte ici. Entre le code d’invitation reçu, puis continue avec Google.';
        } else {
          _error = errorText(e);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() => _run(() async {
    final app = context.readApp;
    if (_creating) {
      await app.register(
        email: _email.text.trim(),
        password: _password.text,
        name: _name.text.trim(),
        inviteCode: _inviteCode,
        setupCode: _setup,
      );
    } else {
      await app.login(_email.text.trim(), _password.text);
    }
  });

  void _google() => _run(() async {
    final app = context.readApp;
    final token =
        _pendingGoogleToken ??
        await app.googleIdToken(_status!.googleClientId!);
    if (token == null) return;
    _pendingGoogleToken = token;
    await app.loginWithGoogle(
      token,
      inviteCode: _inviteCode,
      setupCode: _setup,
    );
  });

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: status == null
                    ? _loading()
                    : AutofillGroup(child: _form(status)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loading() {
    if (_loadError == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Text(errorText(_loadError!), textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(onPressed: _load, child: const Text('Réessayer')),
      ],
    );
  }

  Widget _form(AuthStatus status) {
    final theme = Theme.of(context);
    final first = status.needsSetup;
    final google = status.googleClientId != null;
    final title = first
        ? 'Premier compte'
        : _mode == _Mode.signUp
        ? 'Créer mon compte'
        : 'Connexion';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: UnitLogo(size: 104)),
        const SizedBox(height: 16),
        Text(
          appName,
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.secondary,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: theme.textTheme.headlineSmall,
          textAlign: TextAlign.center,
        ),
        if (first) ...[
          const SizedBox(height: 8),
          const Text(
            'Ce compte sera l’administrateur de l’application. Les suivants se créent avec un code d’invitation.',
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 24),
        if (first && status.setupCodeRequired) ...[
          TextField(
            controller: _setupCode,
            decoration: const InputDecoration(labelText: 'Code d’installation'),
          ),
          const SizedBox(height: 16),
        ],
        if (_mode == _Mode.signUp && !first) ...[
          TextField(
            controller: _invite,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(labelText: 'Code d’invitation'),
          ),
          const SizedBox(height: 16),
        ],
        if (google) ...[
          OutlinedButton(
            onPressed: _busy ? null : _google,
            child: Text(
              _creating ? 'Continuer avec Google' : 'Se connecter avec Google',
            ),
          ),
          const SizedBox(height: 16),
          const Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('ou'),
              ),
              Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (_creating) ...[
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(labelText: 'Nom'),
          ),
          const SizedBox(height: 16),
        ],
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Adresse e-mail'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: [
            _creating ? AutofillHints.newPassword : AutofillHints.password,
          ],
          decoration: InputDecoration(
            labelText: 'Mot de passe',
            helperText: _creating ? 'Au moins 8 caractères' : null,
          ),
          onSubmitted: (_) => _busy ? null : _submit(),
        ),
        const SizedBox(height: 24),
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 16),
        ],
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(_creating ? 'Créer le compte' : 'Se connecter'),
        ),
        if (!first) ...[
          const SizedBox(height: 8),
          if (_mode == _Mode.signIn && status.passwordReset)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => context.go(
                      forgotPasswordPath,
                      extra: _email.text.trim(),
                    ),
              child: const Text('Mot de passe oublié ?'),
            ),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _error = null;
                    _pendingGoogleToken = null;
                    _mode = _mode == _Mode.signIn ? _Mode.signUp : _Mode.signIn;
                  }),
            child: Text(
              _mode == _Mode.signIn
                  ? 'J’ai reçu un code d’invitation'
                  : 'J’ai déjà un compte',
            ),
          ),
        ],
      ],
    );
  }
}
