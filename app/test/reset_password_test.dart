import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

void main() {
  testWidgets('a member who lost their password asks for a link by e-mail', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/auth/status': (_) => (200, status(passwordReset: true)),
      'POST /api/auth/password-reset': (_) => (200, {'ok': true}),
    });
    await pumpApp(tester, server);
    await tester.enterText(field('Adresse e-mail'), 'baloo@example.be');
    await tester.ensureVisible(find.text('Mot de passe oublié ?'));
    await tester.tap(find.text('Mot de passe oublié ?'));
    await tester.pumpAndSettle();
    expect(find.text('baloo@example.be'), findsOneWidget);

    await tester.ensureVisible(find.text('Recevoir le lien'));
    await tester.tap(find.text('Recevoir le lien'));
    await tester.pumpAndSettle();
    expect(server.bodiesOf('POST /api/auth/password-reset').single, {
      'email': 'baloo@example.be',
    });
    expect(
      find.textContaining('Si un compte existe à l’adresse baloo@example.be'),
      findsOneWidget,
    );
  });

  testWidgets(
    'on a wide screen, the wheel scrolls the new password wherever the mouse is, at its sides too',
    (tester) async {
      await pumpApp(
        tester,
        FakeServer({}),
        location: '/reset-password?token=TOKEN-1',
      );
      await expectWheelScrollsAnywhere(
        tester,
        find.text('Enregistrer et me connecter'),
      );
    },
  );

  testWidgets('a server that cannot send the link does not offer it', (
    tester,
  ) async {
    final server = FakeServer({'GET /api/auth/status': (_) => (200, status())});
    await pumpApp(tester, server);
    expect(find.text('Connexion'), findsOneWidget);
    expect(find.text('Mot de passe oublié ?'), findsNothing);
  });

  testWidgets(
    'the link of the e-mail opens on the new password, which signs the member in, in place of another one signed in there',
    (tester) async {
      for (final user in [null, userJson()]) {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': user}),
          'POST /api/auth/logout': (_) => (200, {'ok': true}),
          'POST /api/auth/password-reset/confirm': (_) => (
            200,
            {
              'token': 't' * 43,
              'user': userJson(id: 2, isAdmin: false, name: 'Baloo'),
            },
          ),
        });
        await pumpApp(
          tester,
          server,
          user: user,
          location: '/reset-password?token=TOKEN-1',
        );
        await tester.enterText(field('Nouveau mot de passe'), 'another horse');
        await tester.ensureVisible(find.text('Enregistrer et me connecter'));
        await tester.tap(find.text('Enregistrer et me connecter'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/auth/password-reset/confirm').single,
          {'token': 'TOKEN-1', 'password': 'another horse'},
        );
        expect(
          server.bodiesOf('POST /api/auth/logout'),
          hasLength(user == null ? 0 : 1),
        );
        expect(find.text('Bonjour Baloo'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      }
    },
  );

  testWidgets('a link that already served says so, and leads to a new one', (
    tester,
  ) async {
    final server = FakeServer({
      'POST /api/auth/password-reset/confirm': (_) =>
          (400, {'error': 'invalid_reset'}),
    });
    await pumpApp(tester, server, location: '/reset-password?token=TOKEN-1');
    await tester.enterText(field('Nouveau mot de passe'), 'another horse');
    await tester.ensureVisible(find.text('Enregistrer et me connecter'));
    await tester.tap(find.text('Enregistrer et me connecter'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ce lien n’est plus valable'), findsOneWidget);
    await tester.ensureVisible(find.text('Demander un nouveau lien'));
    await tester.tap(find.text('Demander un nouveau lien'));
    await tester.pumpAndSettle();
    expect(find.text('Recevoir le lien'), findsOneWidget);
  });
}
