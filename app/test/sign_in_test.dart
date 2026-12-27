import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  testWidgets(
    'the first account is made with the setup code and is an administrator',
    (tester) async {
      final server = FakeServer({
        'GET /api/auth/status': (_) =>
            (200, status(needsSetup: true, setupCodeRequired: true)),
        'POST /api/auth/register': (_) =>
            (201, {'token': 't' * 43, 'user': userJson()}),
      });
      await pumpApp(tester, server);
      expect(find.text('Premier compte'), findsOneWidget);

      await tester.enterText(field('Code d’installation'), ' SETUP-1 ');
      await tester.enterText(field('Nom'), 'Akela');
      await tester.enterText(field('Adresse e-mail'), 'akela@example.be');
      await tester.enterText(field('Mot de passe'), 'correct horse');
      await tester.tap(find.text('Créer le compte'));
      await tester.pumpAndSettle();

      expect(server.bodiesOf('POST /api/auth/register').single, {
        'email': 'akela@example.be',
        'password': 'correct horse',
        'name': 'Akela',
        'setupCode': 'SETUP-1',
      });
      expect(find.text('Bonjour Akela'), findsOneWidget);
      expect(find.byTooltip('Passer en mode admin'), findsOneWidget);
    },
  );

  testWidgets(
    'the link of an invite’s e-mail opens on the new account, its code filled in',
    (tester) async {
      final server = FakeServer({
        'GET /api/auth/status': (_) => (200, status()),
        'POST /api/auth/register': (_) => (
          201,
          {'token': 't' * 43, 'user': userJson(isAdmin: false, name: 'Baloo')},
        ),
      });
      await pumpApp(tester, server, location: '/sign-in?invite=ABCDEFGHJK');
      expect(find.text('Créer mon compte'), findsOneWidget);
      expect(find.text('ABCDE FGHJK'), findsOneWidget);

      await tester.enterText(field('Nom'), 'Baloo');
      await tester.enterText(field('Adresse e-mail'), 'baloo@example.be');
      await tester.enterText(field('Mot de passe'), 'correct horse');
      await tester.ensureVisible(find.text('Créer le compte'));
      await tester.tap(find.text('Créer le compte'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/auth/register').single, {
        'email': 'baloo@example.be',
        'password': 'correct horse',
        'name': 'Baloo',
        'inviteCode': 'ABCDE FGHJK',
      });
      expect(find.text('Bonjour Baloo'), findsOneWidget);
    },
  );

  testWidgets(
    'on a wide screen, the wheel scrolls the sign-in wherever the mouse is, at its sides too',
    (tester) async {
      final server = FakeServer({
        'GET /api/auth/status': (_) => (200, status()),
      });
      await pumpApp(tester, server);
      await expectWheelScrollsAnywhere(tester, find.text('Connexion'));
    },
  );

  testWidgets('a wrong password says so and stays on the sign-in', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/auth/status': (_) => (200, status()),
      'POST /api/auth/login': (_) => (401, {'error': 'bad_credentials'}),
    });
    await pumpApp(tester, server);
    await tester.enterText(field('Adresse e-mail'), 'akela@example.be');
    await tester.enterText(field('Mot de passe'), 'wrong horse');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(
      find.text('Adresse e-mail ou mot de passe incorrect.'),
      findsOneWidget,
    );
    expect(find.text('Connexion'), findsOneWidget);
  });

  testWidgets('a page asked for while signed out opens once signed in', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/auth/status': (_) => (200, status()),
      'POST /api/auth/login': (_) =>
          (200, {'token': 't' * 43, 'user': userJson()}),
      'GET /api/admin/invites': (_) => (200, {'invites': []}),
    });
    await pumpApp(tester, server, location: '/admin/invites');
    expect(find.text('Connexion'), findsOneWidget);
    await tester.enterText(field('Adresse e-mail'), 'akela@example.be');
    await tester.enterText(field('Mot de passe'), 'correct horse');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Nouvelle invitation'), findsOneWidget);
  });

  testWidgets(
    'a Google account without an account asks for the invite code, then signs up with the same Google token',
    (tester) async {
      final server = FakeServer({
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1')),
        'POST /api/auth/google': (body) => body['inviteCode'] == null
            ? (400, {'error': 'invite_required'})
            : (
                201,
                {
                  'token': 't' * 43,
                  'user': userJson(isAdmin: false, name: 'Baloo'),
                },
              ),
      });
      final google = FakeGoogleAuth(['id-token-1']);
      await pumpApp(tester, server, google: google);

      await tester.tap(find.text('Se connecter avec Google'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Entre le code d’invitation reçu'),
        findsOneWidget,
      );

      await tester.enterText(field('Code d’invitation'), 'abcde fghjk');
      await tester.tap(find.text('Continuer avec Google'));
      await tester.pumpAndSettle();

      expect(google.windowsOpened, 1);
      expect(server.bodiesOf('POST /api/auth/google').last, {
        'idToken': 'id-token-1',
        'inviteCode': 'abcde fghjk',
      });
      expect(find.text('Bonjour Baloo'), findsOneWidget);
    },
  );

  testWidgets('a session the server no longer knows opens on the sign-in', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (401, {'error': 'unauthenticated'}),
      'GET /api/auth/status': (_) => (200, status()),
    });
    await pumpApp(tester, server, user: userJson());
    expect(find.text('Connexion'), findsOneWidget);
  });

  testWidgets('offline, the account last seen stays signed in', (tester) async {
    final server = FakeServer({}, offline: true);
    await pumpApp(tester, server, user: userJson());
    expect(server.requests.map((r) => r.route), ['GET /api/me']);
    expect(find.text('Bonjour Akela'), findsOneWidget);
  });
}
