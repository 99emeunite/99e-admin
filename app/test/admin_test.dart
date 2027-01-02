import 'package:admin_scouts/data/api.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:admin_scouts/ui/members/person_screen.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/person_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': member}),
        }),
      );
      await pumpApp(tester, server, user: member, location: '/admin/users');
      expect(find.text('Bonjour Baloo'), findsOneWidget);
      expect(find.byTooltip('Passer en mode admin'), findsNothing);
      expect(find.text('Utilisateurs'), findsNothing);
      expect(find.text('Connexions'), findsNothing);
    },
  );

  testWidgets(
    'the admin mode button opens the administration, and each mode comes back to the page it was left on',
    (tester) async {
      final server = FakeServer(
        usersRoutes({
          ...connectionRoutes({}),
          'GET /api/me': (_) => (200, {'user': userJson()}),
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
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/compta');
      expect(find.text('Utilisateurs'), findsNothing);

      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      expect(find.text('Administration'), findsOneWidget);
      expect(find.text('Tous (0)'), findsOneWidget);
      await tester.tap(find.text('Connexions'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Quitter le mode admin'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tu n’as accès à la comptabilité d’aucune section'),
        findsOneWidget,
      );
      expect(find.text('Connexions'), findsNothing);

      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      expect(find.text('Agenda des locaux : non relié'), findsOneWidget);

      // Android's back gesture leaves it too.
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Compta'), findsOneWidget);
      expect(find.text('Connexions'), findsNothing);
    },
  );

  testWidgets(
    'on a wide screen, the title of the administration stands over its page, beside the menu',
    (tester) async {
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (200, {'users': []}),
        }),
      );
      // The menu is as wide as its labels ask, far more in the test font.
      await (FontLoader(
        'Barlow',
      )..addFont(rootBundle.load('assets/fonts/Barlow-Medium.ttf'))).load();
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final window in [1920.0, 800.0]) {
        await tester.binding.setSurfaceSize(Size(window, 900));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.text('Administration')).dx,
          tester.getTopLeft(find.byType(TextField)).dx,
        );
      }
    },
  );

  testWidgets('a new invite shows its code in two groups of five, to pass on', (
    tester,
  ) async {
    var invites = <Map<String, dynamic>>[];
    final server = FakeServer(
      usersRoutes({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/invites': (_) => (200, {'invites': invites}),
        'GET /api/admin/people': (_) => (200, {'people': []}),
        'POST /api/admin/invites': (_) {
          invites = [
            {
              'code': 'ABCDEFGHJK',
              'createdAt': day,
              'expiresAt': day + 14 * 86400000,
            },
          ];
          return (
            201,
            {'code': 'ABCDEFGHJK', 'expiresAt': day + 14 * 86400000},
          );
        },
      }),
    );
    await pumpApp(tester, server, user: userJson(), location: '/admin/users');
    await tester.tap(find.text('Invitations (0)'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune invitation pour l’instant.'), findsOneWidget);

    await tester.tap(find.text('Nouvelle invitation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sans membre'));
    await tester.pumpAndSettle();
    expect(server.bodiesOf('POST /api/admin/invites'), [{}]);
    expect(find.widgetWithText(AlertDialog, 'ABCDE FGHJK'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();
    expect(find.text('Invitations (1)'), findsOneWidget);
    expect(find.text('ABCDE FGHJK'), findsOneWidget);
    expect(find.text('Valable jusqu’au ${dayAfter(14)}'), findsOneWidget);
  });

  Map<String, dynamic> person(
    int id,
    String first,
    String last, {
    List<String> sections = const ['Meute'],
    bool leader = true,
    bool invited = false,
    bool email = true,
    Map<String, dynamic>? user,
  }) => {
    'id': id,
    'firstName': first,
    'lastName': last,
    'email': email ? '${first.toLowerCase()}@example.be' : null,
    'totem': null,
    'sections': sections,
    'leader': leader,
    'invited': invited,
    'user': user,
  };

  testWidgets(
    'an animateur without an account is invited by name: the code is to send them, for their account to be linked to them',
    (tester) async {
      var invites = <Map<String, dynamic>>[];
      final expiresAt = day + 10 * 86400000;
      final server = FakeServer(
        usersRoutes({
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
                'personName': 'Bagheera Panthère',
              },
            ];
            return (200, {'code': 'ABCDEFGHJK', 'expiresAt': expiresAt});
          },
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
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
          'Envoie ce code à Bagheera Panthère, à bagheera@example.be. Il sert une fois, jusqu’au ${dayAfter(10)} : à la connexion, sous « J’ai reçu un code d’invitation », il ouvre un compte relié à sa fiche de membre.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Invitations (1)'));
      await tester.pumpAndSettle();
      expect(
        find.text('Pour Bagheera Panthère\nValable jusqu’au ${dayAfter(10)}'),
        findsOneWidget,
      );
    },
  );

  group('the animateurs without an account or a valid invite', () {
    /// [answers] what the server says of the e-mail to each, by their id.
    FakeServer unit(Map<int, (int, Object)> answers) => FakeServer(
      usersRoutes({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/invites': (_) => (200, {'invites': []}),
        'GET /api/admin/people': (_) => (
          200,
          {
            'people': [
              person(7, 'Baloo', 'Ours', user: {'id': 2, 'name': 'Baloo'}),
              person(8, 'Bagheera', 'Panthère', invited: true),
              person(9, 'Mowgli', 'Jungle', leader: false),
              person(10, 'Kaa', 'Python', sections: ['Troupe']),
              person(11, 'Raksha', 'Louve'),
              person(12, 'Chil', 'Vautour', email: false),
            ],
          },
        ),
        'POST /api/admin/invites': (body) => answers[body['personId']]!,
      }),
    );
    (int, Object) invited(Object? email) => (
      201,
      {'code': 'ABCDEFGHJK', 'expiresAt': day + 14 * 86400000, 'email': email},
    );
    (int, Object) emailed(String to) => invited({'to': to, 'error': null});

    Future<void> open(WidgetTester tester, FakeServer server) async {
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Inviter plusieurs animateurs'));
      await tester.pumpAndSettle();
    }

    List<int> asked(FakeServer server) => [
      for (final b in server.bodiesOf('POST /api/admin/invites'))
        b['personId'] as int,
    ];

    testWidgets(
      'are invited all at once, each by e-mail; a code whose e-mail did not leave is shown, to pass on',
      (tester) async {
        final server = unit({
          10: emailed('kaa@example.be'),
          11: invited({
            'to': 'raksha@example.be',
            'error': {'error': 'mail_unavailable'},
          }),
          12: invited(null),
        });
        await open(tester, server);
        for (final name in [
          'Baloo Ours',
          'Bagheera Panthère',
          'Mowgli Jungle',
        ]) {
          expect(find.text(name), findsNothing);
        }
        await tester.tap(find.text('Inviter (3)'));
        await tester.pumpAndSettle();
        expect(asked(server), [10, 11, 12]);
        expect(
          find.text('Troupe\nInvitation envoyée à kaa@example.be'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Code à transmettre : ABCDE FGHJK'),
          findsNWidgets(2),
        );
        expect(
          find.textContaining('2 codes ne sont pas partis par e-mail'),
          findsOneWidget,
        );
        expect(find.text('Inviter (0)'), findsOneWidget);
      },
    );

    testWidgets('are invited one section at a time, without those unchecked', (
      tester,
    ) async {
      final server = unit({11: emailed('raksha@example.be')});
      await open(tester, server);
      await tester.tap(find.text('Toutes les sections'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meute').last);
      await tester.pumpAndSettle();
      expect(find.text('Kaa Python'), findsNothing);
      await tester.tap(find.text('Chil Vautour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inviter (1)'));
      await tester.pumpAndSettle();
      expect(asked(server), [11]);
      expect(find.text('1 invitation envoyée par e-mail.'), findsOneWidget);
      expect(find.text('Toutes les sections'), findsNothing);
      expect(find.text('Raksha Louve'), findsNothing);
    });

    testWidgets(
      'stay to be invited when the server refuses one, those before them being invited',
      (tester) async {
        final server = unit({
          10: emailed('kaa@example.be'),
          11: (409, {'error': 'person_has_account'}),
        });
        await open(tester, server);
        await tester.tap(find.text('Inviter (3)'));
        await tester.pumpAndSettle();
        expect(asked(server), [10, 11]);
        expect(
          find.text('Raksha Louve : Ce membre a déjà un compte.'),
          findsOneWidget,
        );
        expect(find.text('Inviter (2)'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'the account an administrator made ahead for an animateur says so in the list, and they are still among those to invite',
    (tester) async {
      final chil = userJson(
        id: 6,
        name: 'Chil Vautour',
        email: 'chil@example.be',
        isAdmin: false,
        hasPassword: false,
      );
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (
            200,
            {
              'users': [
                accountJson(userJson()),
                accountJson(
                  chil,
                  personId: 12,
                  personName: 'Chil Vautour',
                  sections: ['Meute'],
                  active: true,
                ),
              ],
            },
          ),
          'GET /api/admin/people': (_) => (
            200,
            {
              'people': [
                person(
                  12,
                  'Chil',
                  'Vautour',
                  user: {'id': 6, 'name': 'Chil Vautour', 'signsIn': false},
                ),
              ],
            },
          ),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(find.text('Créé d’avance · Meute'), findsOneWidget);
      await tester.tap(find.text('Inviter plusieurs animateurs'));
      await tester.pumpAndSettle();
      expect(find.text('Chil Vautour'), findsWidgets);
      expect(find.text('Inviter (1)'), findsOneWidget);
    },
  );

  testWidgets(
    'under « Invitations », those not answered yet are searched by name or code; the e-mail of one is sent again, and says why when it does not leave; one in no one’s name has none to send',
    (tester) async {
      Map<String, dynamic> invite(
        String code, {
        String? name,
        int expiresIn = 5,
        int? emailedAt,
      }) => {
        'code': code,
        'createdAt': day,
        'expiresAt': day + expiresIn * 86400000,
        'personName': name,
        'emailedAt': emailedAt,
        'sendable': name != null,
      };
      final nobody = invite('AAAAABBBBB');
      var kaa = invite(
        'ABCDEFGHJK',
        name: 'Kaa Python',
        expiresIn: -3,
        emailedAt: day - 17 * 86400000,
      );
      var down = true;
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/invites': (_) => (
            200,
            {
              'invites': [nobody, kaa],
            },
          ),
          'POST /api/admin/invites/ABCDEFGHJK/send': (_) {
            if (down) return (503, {'error': 'mail_unavailable'});
            kaa = invite(
              'ABCDEFGHJK',
              name: 'Kaa Python',
              expiresIn: 14,
              emailedAt: day,
            );
            return (
              200,
              {'to': 'kaa@example.be', 'expiresAt': kaa['expiresAt']},
            );
          },
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(find.text('AAAAA BBBBB'), findsNothing);
      await tester.tap(find.text('Invitations (2)'));
      await tester.pumpAndSettle();
      expect(find.text('AAAAA BBBBB'), findsOneWidget);
      expect(
        find.text(
          'Pour Kaa Python\nExpiré le ${dayAfter(-3)}\nE-mail envoyé le ${dayAfter(-17)}',
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextField), 'bagheera');
      await tester.pumpAndSettle();
      expect(find.text('Aucune invitation ne correspond.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'python');
      await tester.pumpAndSettle();
      expect(find.text('AAAAA BBBBB'), findsNothing);
      expect(find.text('ABCDE FGHJK'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'aaaaab');
      await tester.pumpAndSettle();
      expect(find.text('AAAAA BBBBB'), findsOneWidget);
      expect(find.text('ABCDE FGHJK'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      final send = find.byTooltip('Envoyer à nouveau l’e-mail');
      expect(send, findsOneWidget);
      await tester.ensureVisible(send);
      await tester.pumpAndSettle();
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(
        find.text(errorText(ApiException(503, 'mail_unavailable'))),
        findsOneWidget,
      );
      ScaffoldMessenger.of(tester.element(send)).clearSnackBars();
      await tester.pumpAndSettle();

      down = false;
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text('Invitation envoyée à kaa@example.be.'), findsOneWidget);
      expect(
        find.text(
          'Pour Kaa Python\nValable jusqu’au ${dayAfter(14)}\nE-mail envoyé le ${dayAfter(0)}',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'an administrator changes the text of the invitation’s e-mail, and reads which field it cannot hold',
    (tester) async {
      const original = {'subject': 'Ton invitation', 'body': '{lien}'};
      var refused = true;
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/invites/template': (_) =>
              (200, {...original, 'default': original}),
          'PATCH /api/admin/invites/template': (body) => refused
              ? (
                  400,
                  {
                    'error': 'invite_template_fields',
                    'fields': ['totem'],
                  },
                )
              : (200, {...body, 'default': original}),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Invitations (0)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Modifier l’e-mail'));
      await tester.pumpAndSettle();
      final message = find.widgetWithText(TextField, 'Message');
      await tester.enterText(message, 'Salut {totem}, {lien}');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Champs inconnus, ou lien ou code dans l’objet : {totem}.'),
        findsOneWidget,
      );
      refused = false;
      await tester.enterText(message, 'Salut {prénom}, {lien}');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/invites/template').last, {
        'subject': 'Ton invitation',
        'body': 'Salut {prénom}, {lien}',
      });
      expect(find.text('Texte enregistré.'), findsOneWidget);
    },
  );

  final accounts = [
    accountJson(userJson(), createdAt: day),
    accountJson(
      userJson(
        id: 2,
        name: 'Baloo',
        email: 'baloo@example.be',
        isAdmin: false,
        googleEmail: 'ours.brun@gmail.com',
      ),
      createdAt: day,
      personId: 7,
      personName: 'Baptiste Ours',
      totem: 'Koala',
      sections: ['Meute'],
      active: true,
    ),
    accountJson(
      userJson(
        id: 3,
        name: 'Éléonore',
        email: 'eleonore@example.be',
        isAdmin: false,
      ),
      createdAt: day,
      personId: 8,
      personName: 'Éléonore Louve',
    ),
  ];
  List<String> listed(WidgetTester tester) => [
    for (final t in tester.widgetList<ListTile>(find.byType(ListTile)))
      '${(t.title! as Text).data} | ${(t.subtitle! as Text).data}',
  ];

  testWidgets(
    'the users list gives each account a name and its sections, and is searched by name, member, totem and e-mail, whatever the accents',
    (tester) async {
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (200, {'users': accounts}),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(listed(tester), [
        'Akela (toi) | Administrateur · Relié à aucun membre',
        'Baloo | Meute',
        'Éléonore | Dans aucune section',
      ]);
      for (final (query, name) in [
        ('eleo', 'Éléonore'),
        ('ours bapt', 'Baloo'),
        ('koala', 'Baloo'),
        ('brun@gmail', 'Baloo'),
        ('akela@', 'Akela (toi)'),
      ]) {
        await tester.enterText(find.byType(TextField), query);
        await tester.pump();
        expect(listed(tester).single, startsWith('$name |'), reason: query);
      }
      await tester.enterText(find.byType(TextField), 'kaa');
      await tester.pump();
      expect(find.text('Aucun utilisateur ne correspond.'), findsOneWidget);
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pump();
      expect(listed(tester), hasLength(3));
    },
  );

  testWidgets(
    'the users list is filtered to those no longer animateur, in the Route nor of the unit staff, by the last Desk import',
    (tester) async {
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) =>
              (200, {'users': accounts, 'deskImportedAt': day}),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      expect(find.text('Tous (3)'), findsOneWidget);
      await tester.tap(
        find.text('Ni animateur, ni Route, ni staff d’unité (2)'),
      );
      await tester.pump();
      expect(listed(tester), [
        'Akela (toi) | Administrateur · Relié à aucun membre',
        'Éléonore | Dans aucune section',
      ]);
      expect(
        find.textContaining('D’après l’import Desk du ${dayAfter(0)}'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'louve');
      await tester.pump();
      expect(listed(tester), ['Éléonore | Dans aucune section']);
    },
  );

  testWidgets(
    'a user’s page gives the details of their account and opens their member’s card; one’s own offers no account action',
    (tester) async {
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (200, {'users': accounts}),
          'GET /api/members': (_) => (
            200,
            {
              'year': {'id': 1, 'startYear': 2026, 'current': true},
              'years': [
                {'id': 1, 'startYear': 2026, 'current': true},
              ],
              'sections': [],
              'people': [],
              'delegates': 0,
              'canImport': true,
              'linked': false,
              'lastDeskImport': null,
            },
          ),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Akela (toi)'));
      await tester.pumpAndSettle();
      expect(find.text('Administrateur'), findsOneWidget);
      expect(find.text('Se connecte avec un mot de passe'), findsOneWidget);
      expect(find.text('Relier à un membre'), findsOneWidget);
      expect(find.text('Mot de passe temporaire'), findsNothing);
      expect(find.text('Supprimer le compte'), findsNothing);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Baloo'));
      await tester.pumpAndSettle();
      expect(find.text('baloo@example.be'), findsOneWidget);
      expect(find.text('Administrateur'), findsNothing);
      expect(
        find.text(
          'Se connecte avec un mot de passe ou Google (ours.brun@gmail.com)',
        ),
        findsOneWidget,
      );
      expect(find.text('Compte créé le ${dayAfter(0)}'), findsOneWidget);
      await tester.tap(find.text('Baptiste Ours'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonScreen), findsOneWidget);
      expect(
        tester.widget<PersonScreen>(find.byType(PersonScreen)).personId,
        7,
      );
    },
  );

  testWidgets(
    'from a user’s page, an administrator makes them administrator, gives them a temporary password, then deletes their account and is back on the list without it',
    (tester) async {
      var users = accounts;
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (200, {'users': users}),
          'PATCH /api/admin/users/2': (_) {
            users = [
              accounts[0],
              {...accounts[1], 'isAdmin': true},
            ];
            return (200, {'ok': true});
          },
          'POST /api/admin/users/2/reset-password': (_) =>
              (200, {'password': 'ABCDEFGHJKLM'}),
          'DELETE /api/admin/users/2': (_) {
            users = [accounts[0]];
            return (200, {'ok': true});
          },
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Baloo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rendre administrateur'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/users/2'), [
        {'isAdmin': true},
      ]);
      expect(find.text('Retirer les droits d’administrateur'), findsOneWidget);

      await tester.tap(find.text('Mot de passe temporaire'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Générer'));
      await tester.pumpAndSettle();
      expect(find.text('ABCDEFGHJKLM'), findsOneWidget);
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Supprimer le compte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Tous (1)'), findsOneWidget);
      expect(find.text('Baloo'), findsNothing);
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
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (
            200,
            {
              'users': [accountJson(userJson(), createdAt: day)],
            },
          ),
          'GET /api/admin/people': (_) => (200, people),
          'PATCH /api/admin/people/9': (_) => (200, {}),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Akela (toi)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Relier à un membre'));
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
      final server = FakeServer(
        usersRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/users': (_) => (
            200,
            {
              'users': [
                accountJson(userJson(), createdAt: day),
                accountJson(
                  userJson(id: 2, name: 'Baloo', isAdmin: false),
                  createdAt: day,
                  personId: 7,
                  personName: 'Baloo Ours',
                ),
              ],
            },
          ),
          'GET /api/admin/people': (_) => (200, people),
          'PATCH /api/admin/people/7': (_) => (200, {}),
          'PATCH /api/admin/people/8': (_) => (200, {}),
        }),
      );
      await pumpApp(tester, server, user: userJson(), location: '/admin/users');
      await tester.tap(find.text('Baloo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Changer de membre'));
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

      await tester.tap(find.text('Changer de membre'));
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
