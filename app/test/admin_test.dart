import 'package:admin_scouts/ui/messages.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/person_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  // Today, as the app reads an invite against the clock.
  final day = DateTime.now().millisecondsSinceEpoch;
  String dayAfter(int days) =>
      frDate(DateTime.fromMillisecondsSinceEpoch(day + days * 86400000));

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
            'linked': true,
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
          'Vous n’avez accès à la comptabilité d’aucune section',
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
      'GET /api/admin/people': (_) => (200, {'people': []}),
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
    await tester.tap(find.text('Sans membre'));
    await tester.pumpAndSettle();
    expect(server.bodiesOf('POST /api/admin/invites'), [{}]);
    expect(find.widgetWithText(AlertDialog, 'ABCDE FGHJK'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('ABCDE FGHJK'), findsOneWidget);
    expect(find.text('Valable jusqu’au ${dayAfter(14)}'), findsOneWidget);
  });

  testWidgets(
    'an animateur without an account is invited by name: the code is to send them, for their account to be linked to them',
    (tester) async {
      Map<String, dynamic> person(
        int id,
        String first,
        String last, {
        bool leader = true,
        bool invited = false,
        Map<String, dynamic>? user,
      }) => {
        'id': id,
        'firstName': first,
        'lastName': last,
        'email': '${first.toLowerCase()}@example.be',
        'totem': null,
        'sections': ['Meute'],
        'leader': leader,
        'invited': invited,
        'user': user,
      };
      var invites = <Map<String, dynamic>>[];
      final expiresAt = day + 10 * 86400000;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/invites': (_) => (200, {'invites': invites}),
        'GET /api/admin/people': (_) => (
          200,
          {
            'people': [
              person(7, 'Baloo', 'Ours', user: {'id': 2, 'name': 'Baloo'}),
              person(8, 'Bagheera', 'Panthère', invited: true),
              person(9, 'Mowgli', 'Jungle', leader: false),
              person(10, 'Kaa', 'Python'),
            ],
          },
        ),
        'POST /api/admin/invites': (_) {
          invites = [
            {
              'code': 'ABCDEFGHJK',
              'createdAt': day,
              'expiresAt': expiresAt,
              'usedAt': null,
              'usedBy': null,
              'personName': 'Bagheera Panthère',
            },
          ];
          return (200, {'code': 'ABCDEFGHJK', 'expiresAt': expiresAt});
        },
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/invites',
      );
      await tester.tap(find.text('Nouvelle invitation'));
      await tester.pumpAndSettle();
      expect(find.text('Baloo Ours'), findsNothing);
      expect(find.text('Mowgli Jungle'), findsNothing);
      expect(find.text('Kaa Python'), findsOneWidget);
      expect(find.text('Invitation en attente · Meute'), findsOneWidget);

      await tester.tap(find.text('Bagheera Panthère'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/invites'), [
        {'personId': 8},
      ]);
      expect(find.text('Invitation pour Bagheera Panthère'), findsOneWidget);
      expect(
        find.text(
          'Envoyez ce code à Bagheera Panthère, à bagheera@example.be. Il sert une fois, jusqu’au ${dayAfter(10)} : à la connexion, sous « J’ai reçu un code d’invitation », il ouvre un compte relié à sa fiche de membre.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Pour Bagheera Panthère\nValable jusqu’au ${dayAfter(10)}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the users list says who is administrator and which member each account is, and offers no account action on oneself',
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
                'personId': 7,
                'personName': 'Baloo Ours',
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(find.text('2 utilisateurs'), findsOneWidget);
      expect(find.text('Akela (vous)'), findsOneWidget);
      expect(
        find.text(
          'Relié à aucun membre\nakela@example.be · administrateur · depuis le ${dayAfter(0)}',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Membre Baloo Ours\nbaloo@example.be · Google · depuis le ${dayAfter(0)}',
        ),
        findsOneWidget,
      );
      expect(find.byTooltip('Actions'), findsOneWidget);
    },
  );

  final people = {
    'people': [
      {
        'id': 7,
        'firstName': 'Baloo',
        'lastName': 'Ours',
        'email': 'baloo@example.be',
        'totem': 'Ours brun',
        'sections': ['Meute'],
        'leader': true,
        'invited': false,
        'user': {'id': 2, 'name': 'Baloo'},
      },
      {
        'id': 8,
        'firstName': 'Bagheera',
        'lastName': 'Panthère',
        'email': 'bagheera@example.be',
        'totem': null,
        'sections': ['Meute', 'Staff d’unité'],
        'leader': true,
        'invited': false,
        'user': null,
      },
      {
        'id': 9,
        'firstName': 'Xavier',
        'lastName': 'Zèbre',
        'email': 'AKELA@example.be',
        'totem': 'Akela',
        'sections': ['Staff d’unité'],
        'leader': true,
        'invited': false,
        'user': null,
      },
    ],
  };

  testWidgets(
    'an administrator links their own account to a member, those with its e-mail first and those linked elsewhere left out',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/users': (_) => (
          200,
          {
            'users': [
              {...userJson(), 'createdAt': day},
            ],
          },
        ),
        'GET /api/admin/people': (_) => (200, people),
        'PATCH /api/admin/people/9': (_) => (200, {}),
      });
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Akela (vous)'));
      await tester.pumpAndSettle();
      expect(find.text('Relier Akela à un membre'), findsOneWidget);
      expect(find.textContaining('Baloo'), findsNothing);
      final titles = tester
          .widgetList<ListTile>(
            find.descendant(
              of: find.byType(PersonPicker),
              matching: find.byType(ListTile),
            ),
          )
          .map(
            (t) => switch (t.title! as NameWithTotem) {
              NameWithTotem(:final name, :final totem) => [
                name,
                ?totem,
              ].join(' · '),
            },
          )
          .toList();
      expect(titles, ['Xavier Zèbre · Akela', 'Bagheera Panthère']);
      expect(find.text('Même adresse e-mail · Staff d’unité'), findsOneWidget);
      expect(find.text('Délier'), findsNothing);

      await tester.enterText(find.byType(TextField), 'pant');
      await tester.pump();
      expect(find.text('Xavier Zèbre · Akela'), findsNothing);
      await tester.enterText(find.byType(TextField), 'zebre');
      await tester.pump();
      await tester.tap(find.text('Xavier Zèbre · Akela'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/people/9'), [
        {'userId': 1},
      ]);
    },
  );

  testWidgets(
    'linking an account to another member first unlinks the one it had, and « Délier » only unlinks',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/users': (_) => (
          200,
          {
            'users': [
              {...userJson(), 'createdAt': day},
              {
                ...userJson(id: 2, name: 'Baloo', isAdmin: false),
                'createdAt': day,
                'personId': 7,
                'personName': 'Baloo Ours',
              },
            ],
          },
        ),
        'GET /api/admin/people': (_) => (200, people),
        'PATCH /api/admin/people/7': (_) => (200, {}),
        'PATCH /api/admin/people/8': (_) => (200, {}),
      });
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Baloo'));
      await tester.pumpAndSettle();
      expect(find.text('Relié à Baloo Ours.'), findsOneWidget);
      await tester.tap(find.text('Bagheera Panthère'));
      await tester.pumpAndSettle();
      final patches = server.requests.where((r) => r.route.startsWith('PATCH'));
      expect(patches.map((r) => r.route), [
        'PATCH /api/admin/people/7',
        'PATCH /api/admin/people/8',
      ]);
      expect(patches.map((r) => r.body), [
        {'userId': null},
        {'userId': 2},
      ]);

      await tester.tap(find.text('Baloo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Délier'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/people/7'), [
        {'userId': null},
        {'userId': null},
      ]);
      expect(server.bodiesOf('PATCH /api/admin/people/8'), hasLength(1));
    },
  );
}
