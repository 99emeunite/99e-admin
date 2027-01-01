import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/feasts.dart';
import 'icons.dart';
import 'messages.dart';
import 'notification_settings.dart';
import 'scope.dart';
import 'shell.dart';
import 'sign_out.dart';

String _named(DayTheme theme) => switch (theme) {
  Feast.nouvelAn => 'Jour de l’An',
  Feast.epiphanie => 'Épiphanie',
  Feast.nouvelAnChinois => 'Nouvel an chinois',
  Feast.chandeleur => 'Chandeleur',
  Feast.valentin => 'Saint-Valentin',
  Feast.carnaval => 'Carnaval',
  Feast.scoutisme => 'Journée mondiale du scoutisme',
  Feast.femmes => 'Journée internationale des droits des femmes',
  Feast.pi => 'Jour de π',
  Feast.patrick => 'Saint-Patrick',
  Feast.eau => 'Journée mondiale de l’eau',
  Feast.poissonAvril => 'Poisson d’avril',
  Feast.paques => 'Pâques',
  Feast.terre => 'Jour de la Terre',
  Feast.georges => 'Saint-Georges',
  Feast.premierMai => '1er mai',
  Feast.quatreMai => 'Jour de Star Wars',
  Feast.rail => 'Anniversaire du rail belge',
  Feast.dixSeptMai =>
    'Journée contre l’homophobie, la transphobie et la biphobie',
  Feast.feteMeres => 'Fête des mères',
  Feast.dinosaures => 'Journée mondiale des dinosaures',
  Feast.fetePeres => 'Fête des pères',
  Feast.waterloo => 'Bataille de Waterloo',
  Feast.printemps => 'Printemps',
  Feast.ete => 'Été',
  Feast.feteNationale => 'Fête nationale',
  Feast.potter => 'Anniversaire de Harry Potter',
  Feast.perseides => 'Nuit des Perséides',
  Feast.paix => 'Journée internationale de la Paix',
  Feast.automne => 'Automne',
  Feast.halloween => 'Halloween',
  Feast.muertos => 'Día de los Muertos',
  Feast.armistice => '11 novembre',
  Feast.enfance => 'Journée mondiale de l’enfance',
  Feast.handicap => 'Journée internationale des personnes handicapées',
  Feast.nicolas => 'Saint-Nicolas',
  Feast.pullNoel => 'Journée du pull de Noël',
  Feast.hiver => 'Hiver',
  Feast.noel => 'Noël',
  Feast.sylvestre => 'Saint-Sylvestre',
  Feast.vendredi13 => 'Vendredi 13',
  Feast.camp => 'Départ en camp',
  Feast.passages => 'Journée des Passages',
  Feast.arcEnCiel => 'Opération Arc-en-Ciel',
  Feast.anniversaire => 'Anniversaire',
  DayScenery(:final scenery, :final season) =>
    '${_sceneryNamed(scenery)}, ${_inSeason(season)}',
};

String _sceneryNamed(Scenery scenery) => switch (scenery) {
  Scenery.prairie => 'Prairie au matin',
  Scenery.rando => 'Rando',
  Scenery.feu => 'Feu de camp',
  Scenery.riviere => 'Rivière',
  Scenery.ronde => 'Ronde',
  Scenery.foret => 'Forêt',
  Scenery.jeu => 'Grand jeu',
  Scenery.woodcraft => 'Woodcraft',
  Scenery.orientation => 'Carte et boussole',
};

String _inSeason(Season season) => switch (season) {
  Season.printemps => 'au printemps',
  Season.ete => 'en été',
  Season.automne => 'en automne',
  Season.hiver => 'en hiver',
};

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
        if (app.impersonating)
          const Text(
            'Tu as ouvert ce compte en tant qu’administrateur : son mot de passe, son compte Google et ses notifications ne changent que quand cette personne se connecte elle-même.',
          )
        else ...[
          OutlinedButton.icon(
            onPressed: () => context.go('/account/debts'),
            icon: const AppIcon(AppIcons.wallet),
            label: const Text('Ce que je dois'),
          ),
          const SizedBox(height: 32),
          const NotificationSettings(),
          const SizedBox(height: 32),
          Text('Mot de passe', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          if (user.hasPassword) ...[
            TextField(
              controller: _current,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: const InputDecoration(
                labelText: 'Mot de passe actuel',
              ),
            ),
            const SizedBox(height: 12),
          ] else
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Tu te connectes avec Google. Un mot de passe te permet aussi de te connecter sans lui.',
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
                  'Définis d’abord un mot de passe : sans Google, tu ne pourrais plus te connecter.',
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
        ],
        const SizedBox(height: 32),
        Text('Apparence', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        ValueListenableBuilder(
          valueListenable: app.brightness,
          builder: (_, brightness, _) => SegmentedButton<Brightness?>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: null, label: Text('Automatique')),
              ButtonSegment(value: Brightness.light, label: Text('Clair')),
              ButtonSegment(value: Brightness.dark, label: Text('Sombre')),
            ],
            selected: {brightness},
            onSelectionChanged: (to) => app.setBrightness(to.single),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Sur cet appareil seulement. « Automatique » suit son mode, clair ou sombre.',
        ),
        if (user.isAdmin) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<DayTheme?>(
            // Built again when the day ends what was tried.
            key: ValueKey(app.triedTheme),
            initialValue: app.triedTheme,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Thème de la page d’accueil',
              helperText:
                  'Pour l’essayer : sur cet appareil, jusqu’à la fin de la journée.',
            ),
            items: [
              const DropdownMenuItem(child: Text('Celui du jour')),
              for (final theme in [
                ...Feast.values,
                for (final scenery in Scenery.values)
                  for (final season in Season.values)
                    DayScenery(scenery, season),
              ])
                DropdownMenuItem(value: theme, child: Text(_named(theme))),
            ],
            onChanged: app.tryTheme,
          ),
        ],
        const SizedBox(height: 32),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy ? null : () => signOut(context),
            icon: const AppIcon(AppIcons.signOut),
            label: Text(signOutLabel(app)),
          ),
        ),
      ],
    );
  }
}
