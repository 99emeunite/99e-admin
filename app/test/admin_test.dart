import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  final day = DateTime(2026, 12, 13).millisecondsSinceEpoch;

  testWidgets(
    'a member who is not an administrator sees no administration, even by its address',
    (tester) async {
      final member = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': member}),
      });
      await pumpApp(tester, server, user: member, location: '/admin/users');
      expect(find.text('Bonjour Baloo'), findsOneWidget);
      expect(find.byTooltip('Passer en mode admin'), findsNothing);
      expect(find.text('Utilisateurs'), findsNothing);
      expect(find.text('Invitations'), findsNothing);
    },
  );

  testWidgets(
    'the admin mode button opens the administration, and each mode comes back to the page it was left on',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/users': (_) => (200, {'users': []}),
        'GET /api/admin/invites': (_) => (200, {'invites': []}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [],
            'unitTreasurer': false,
          },
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/compta');
      expect(find.text('Utilisateurs'), findsNothing);

      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      expect(find.text('Administration'), findsOneWidget);
      expect(find.text('0 utilisateur'), findsOneWidget);
      await tester.tap(find.text('Invitations'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Quitter le mode admin'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Vous n’avez accès à la comptabilité d’aucune section.',
        ),
        findsOneWidget,
      );
      expect(find.text('Invitations'), findsNothing);

      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune invitation pour l’instant.'), findsOneWidget);
    },
  );

  testWidgets('a new invite shows its code in two groups of five, to pass on', (
    tester,
  ) async {
    var invites = <Map<String, dynamic>>[];
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/admin/invites': (_) => (200, {'invites': invites}),
      'POST /api/admin/invites': (_) {
        invites = [
          {
            'code': 'ABCDEFGHJK',
            'createdAt': day,
            'expiresAt': day + 14 * 86400000,
            'usedAt': null,
            'usedBy': null,
          },
        ];
        return (201, {'code': 'ABCDEFGHJK', 'expiresAt': day + 14 * 86400000});
      },
    });
    await pumpApp(tester, server, user: userJson(), location: '/admin/invites');
    expect(find.text('Aucune invitation pour l’instant.'), findsOneWidget);

    await tester.tap(find.text('Nouvelle invitation'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AlertDialog, 'ABCDE FGHJK'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('ABCDE FGHJK'), findsOneWidget);
    expect(find.text('Valable jusqu’au 27/12/2026'), findsOneWidget);
  });

  testWidgets(
    'the users list says who is administrator and offers no action on oneself',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/users': (_) => (
          200,
          {
            'users': [
              {...userJson(), 'createdAt': day},
              {
                ...userJson(
                  id: 2,
                  name: 'Baloo',
                  email: 'baloo@example.be',
                  isAdmin: false,
                  googleEmail: 'baloo@gmail.com',
                ),
                'createdAt': day,
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(find.text('2 utilisateurs'), findsOneWidget);
      expect(find.text('Akela (vous)'), findsOneWidget);
      expect(
        find.text('akela@example.be · administrateur · depuis le 13/12/2026'),
        findsOneWidget,
      );
      expect(
        find.text('baloo@example.be · Google · depuis le 13/12/2026'),
        findsOneWidget,
      );
      expect(find.byTooltip('Actions'), findsOneWidget);
    },
  );
}
