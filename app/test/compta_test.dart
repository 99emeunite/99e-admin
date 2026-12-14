import 'package:admin_scouts/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Map<String, dynamic> comptaSection(
  int id,
  String name,
  String branch, {
  bool canWrite = false,
  List<Map<String, dynamic>> bankAccounts = const [],
}) => {
  'id': id,
  'name': name,
  'branch': branch,
  'deskCode': null,
  'deskName': null,
  'canWrite': canWrite,
  'bankAccounts': bankAccounts,
};

final raksha = userJson(id: 3, name: 'Raksha', isAdmin: false);

/// The scout year under way, whatever day the tests run, and the next one.
final current = scoutYearOf(DateTime.now());
final years = [
  {'id': 2, 'startYear': current + 1},
  {'id': 1, 'startYear': current},
];
String label(int startYear) => scoutYearLabel(startYear);

Map<String, dynamic> activity(
  int id,
  int yearId,
  String name,
  List<int> sectionIds, {
  bool common = false,
  bool canEdit = false,
}) => {
  'id': id,
  'yearId': yearId,
  'name': name,
  'common': common,
  'sectionIds': sectionIds,
  'canEdit': canEdit,
};

void main() {
  testWidgets(
    'an animateur reads their section’s bank accounts, its IBAN spaced, without changing them',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [
              comptaSection(
                1,
                'Meute Fleur Rouge',
                'louveteaux',
                bankAccounts: [
                  {
                    'id': 7,
                    'name': 'Compte courant',
                    'iban': 'BE68539007547034',
                  },
                ],
              ),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(find.text('Meute Fleur Rouge'), findsOneWidget);
      expect(find.text('Louveteaux · Lecture seule'), findsOneWidget);
      expect(find.text('Compte courant'), findsOneWidget);
      expect(find.text('BE68 5390 0754 7034'), findsOneWidget);
      expect(find.textContaining('Ajouter un compte'), findsNothing);
      expect(find.byTooltip('Modifier Compte courant'), findsNothing);
    },
  );

  testWidgets('a section’s treasurer reads « Comptable » beside it', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (
        200,
        {
          'years': [],
          'activities': [],
          'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: true)],
          'unitTreasurer': false,
          'linked': true,
        },
      ),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    expect(find.text('Louveteaux · Comptable'), findsOneWidget);
    expect(find.text('Aucun compte bancaire enregistré.'), findsOneWidget);
  });

  testWidgets(
    'a member linked to no section’s leaders is told who sees the Compta',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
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
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(
        find.text(
          'Vous n’avez accès à la comptabilité d’aucune section. Elle est ouverte aux animateurs de leur section et au staff d’unité.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a unit staff treasurer adds a section’s bank account, is told when its IBAN is wrong, then edits and deletes it',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var accounts = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux', bankAccounts: accounts),
              comptaSection(2, 'Staff', 'staff', canWrite: true),
            ],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'POST /api/compta/sections/1/bank-accounts': (body) {
          if (body['iban'] == 'BE00 1234') {
            return (400, {'error': 'invalid', 'field': 'iban'});
          }
          accounts = [
            {'id': 7, 'name': body['name'], 'iban': 'BE68539007547034'},
          ];
          return (201, accounts.first);
        },
        'PATCH /api/compta/bank-accounts/7': (body) {
          accounts = [
            {'id': 7, 'name': body['name'], 'iban': 'BE68539007547034'},
          ];
          return (200, accounts.first);
        },
        'DELETE /api/compta/bank-accounts/7': (_) {
          accounts = [];
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');

      await tester.tap(find.text('Ajouter un compte à Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Nouveau compte de Meute'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Intitulé'),
        ' Compte courant ',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'IBAN'),
        'BE00 1234',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Cet IBAN n’est pas valable : vérifiez-le.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'IBAN'),
        'be68 5390 0754 7034',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('POST /api/compta/sections/1/bank-accounts').last,
        {'name': 'Compte courant', 'iban': 'be68 5390 0754 7034'},
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('BE68 5390 0754 7034'), findsOneWidget);

      await tester.tap(find.byTooltip('Modifier Compte courant'));
      await tester.pumpAndSettle();
      expect(find.text('BE68 5390 0754 7034'), findsNWidgets(2));
      await tester.enterText(
        find.widgetWithText(TextField, 'Intitulé'),
        'Compte de la meute',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/bank-accounts/7'), [
        {'name': 'Compte de la meute', 'iban': 'BE68 5390 0754 7034'},
      ]);
      expect(find.text('Compte de la meute'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Compte de la meute'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('DELETE /api/compta/bank-accounts/7'),
        hasLength(1),
      );
      expect(find.text('Aucun compte bancaire enregistré.'), findsNWidgets(2));
    },
  );

  testWidgets(
    'the Compta opens on the scout year under way; another year shows its own activities',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [
              activity(1, 1, 'Week-end de meute', [1]),
              activity(2, 2, 'Camp', [1]),
            ],
            'sections': [comptaSection(1, 'Meute', 'louveteaux')],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(find.text('Activités ${label(current)}'), findsOneWidget);
      expect(find.text('Week-end de meute'), findsOneWidget);
      expect(find.text('Camp'), findsNothing);
      expect(find.textContaining('Ajouter une activité'), findsNothing);

      await tester.tap(find.text(label(current + 1)));
      await tester.pumpAndSettle();
      expect(find.text('Activités ${label(current + 1)}'), findsOneWidget);
      expect(find.text('Camp'), findsOneWidget);
      expect(find.text('Week-end de meute'), findsNothing);
    },
  );

  testWidgets('without any scout year, the Compta says who adds them', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (
        200,
        {
          'years': [],
          'activities': [],
          'sections': [comptaSection(1, 'Meute', 'louveteaux')],
          'unitTreasurer': false,
          'linked': true,
        },
      ),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    expect(
      find.text(
        'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Comptes bancaires'), findsOneWidget);
  });

  testWidgets(
    'a section’s treasurer defines an activity of the year shown, then renames it',
    (tester) async {
      var activities = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': activities,
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux', canWrite: true),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
        'POST /api/compta/sections/1/activities': (body) {
          activities = [
            activity(5, body['yearId'] as int, body['name'] as String, [
              1,
            ], canEdit: true),
          ];
          return (201, activities.first);
        },
        'PATCH /api/compta/activities/5': (body) {
          activities = [
            activity(5, 2, body['name'] as String, [1], canEdit: true),
          ];
          return (200, activities.first);
        },
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      await tester.tap(find.text(label(current + 1)));
      await tester.pumpAndSettle();
      expect(find.text('Aucune activité.'), findsOneWidget);

      await tester.tap(find.text('Ajouter une activité à Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle activité de Meute'), findsOneWidget);
      expect(find.text('Année scoute ${label(current + 1)}'), findsOneWidget);
      expect(find.text('Sections'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Nom'), ' Camp ');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/activities'), [
        {'yearId': 2, 'name': 'Camp'},
      ]);
      expect(find.text('Camp'), findsOneWidget);

      await tester.tap(find.byTooltip('Modifier Camp'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom'),
        'Grand camp',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/activities/5'), [
        {'name': 'Grand camp'},
      ]);
      expect(find.text('Grand camp'), findsOneWidget);
    },
  );

  testWidgets(
    'a unit staff treasurer enters a common activity for the sections they check; it shows in each, and they change its sections',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var activities = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': activities,
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux'),
              comptaSection(2, 'Troupe', 'eclaireurs'),
              comptaSection(3, 'Staff', 'staff', canWrite: true),
            ],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'POST /api/compta/activities': (body) {
          activities = [
            activity(
              7,
              body['yearId'] as int,
              body['name'] as String,
              (body['sectionIds'] as List).cast<int>(),
              common: true,
              canEdit: true,
            ),
          ];
          return (201, activities.first);
        },
        'PATCH /api/compta/activities/7': (body) {
          activities = [
            activity(
              7,
              1,
              body['name'] as String,
              (body['sectionIds'] as List).cast<int>(),
              common: true,
              canEdit: true,
            ),
          ];
          return (200, activities.first);
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');

      await tester.tap(find.text('Nouvelle activité commune'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom'),
        'Souper d’unité',
      );
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enregistrer'),
            )
            .onPressed,
        isNull,
        reason: 'no section checked yet',
      );
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Meute'));
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Troupe'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/activities'), [
        {
          'yearId': 1,
          'name': 'Souper d’unité',
          'sectionIds': [1, 2],
        },
      ]);
      expect(
        find.text('Souper d’unité', skipOffstage: false),
        findsNWidgets(2),
      );
      expect(
        find.text('Activité commune', skipOffstage: false),
        findsNWidgets(2),
      );

      await tester.tap(find.byTooltip('Modifier Souper d’unité').first);
      await tester.pumpAndSettle();
      expect(find.text('Modifier l’activité'), findsOneWidget);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Troupe'));
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Staff'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/activities/7'), [
        {
          'name': 'Souper d’unité',
          'sectionIds': [1, 3],
        },
      ]);
    },
  );

  testWidgets(
    'an animateur reads a common activity of their section without changing it',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [
              activity(7, 1, 'Souper d’unité', [1, 3], common: true),
            ],
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux', canWrite: true),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(find.text('Souper d’unité'), findsOneWidget);
      expect(find.text('Activité commune'), findsOneWidget);
      expect(find.byTooltip('Modifier Souper d’unité'), findsNothing);
      expect(find.text('Nouvelle activité commune'), findsNothing);
      expect(find.text('Ajouter une activité à Meute'), findsOneWidget);
    },
  );

  testWidgets(
    'a unit staff treasurer copies the previous year’s common activities: they are named before, and those already there are said',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var activities = [
        activity(3, 1, 'Souper d’unité', [1, 3], common: true, canEdit: true),
        activity(4, 1, 'Week-end d’unité', [1, 3], common: true, canEdit: true),
        activity(5, 1, 'Camp', [1]),
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': activities,
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux'),
              comptaSection(3, 'Staff', 'staff', canWrite: true),
            ],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'POST /api/compta/activities/copy': (body) {
          activities = [
            ...activities,
            activity(
              6,
              2,
              'Week-end d’unité',
              [1, 3],
              common: true,
              canEdit: true,
            ),
          ];
          return (
            200,
            {
              'copied': ['Week-end d’unité'],
              'kept': ['Souper d’unité'],
            },
          );
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');
      expect(
        find.textContaining('Recopier les activités communes'),
        findsNothing,
        reason: 'the year before ${label(current)} is not in the Compta',
      );

      await tester.tap(find.text(label(current + 1)));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Recopier les activités communes de ${label(current)}'),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(
          '« Souper d’unité », « Week-end d’unité » seront ajoutées à ${label(current + 1)}, avec les mêmes sections. Une activité dont le nom existe déjà dans l’une de ses sections en ${label(current + 1)} n’est pas recopiée.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Recopier'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/activities/copy'), [
        {'fromYearId': 1, 'toYearId': 2},
      ]);
      expect(
        find.text(
          '1 activité commune recopiée dans ${label(current + 1)}. Déjà là : « Souper d’unité ».',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Week-end d’unité', skipOffstage: false),
        findsNWidgets(2),
      );
    },
  );

  testWidgets(
    'the copy is offered neither to a section’s treasurer nor when the year before has no common activity',
    (tester) async {
      Map<String, dynamic> compta(bool unit, List<Map<String, dynamic>> a) => {
        'years': years,
        'activities': a,
        'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: true)],
        'unitTreasurer': unit,
        'linked': true,
      };
      var answer = compta(false, [
        activity(3, 1, 'Souper d’unité', [1], common: true),
      ]);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (200, answer),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      await tester.tap(find.text(label(current + 1)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Recopier'), findsNothing);

      answer = compta(true, [
        activity(5, 1, 'Camp', [1], canEdit: true),
      ]);
      await tester.fling(find.text('Meute'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle activité commune'), findsOneWidget);
      expect(find.textContaining('Recopier'), findsNothing);
    },
  );

  Map<String, dynamic> unlinked() => {
    'years': years,
    'activities': [],
    'sections': [],
    'unitTreasurer': false,
    'linked': false,
  };

  testWidgets(
    'an account linked to no member is told why the Compta is empty and who links it',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (200, unlinked()),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(
        find.text(
          'Votre compte n’est relié à aucun membre de l’unité, la Compta ne sait donc pas encore quelle section est la vôtre. Un administrateur le relie à votre fiche dans le mode admin, onglet « Utilisateurs ».',
        ),
        findsOneWidget,
      );
      expect(find.text('Relier mon compte à un membre'), findsNothing);
    },
  );

  testWidgets(
    'an administrator whose account is linked to no member is taken from the Compta to the users list',
    (tester) async {
      final admin = userJson();
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': admin}),
        'GET /api/compta': (_) => (200, unlinked()),
        'GET /api/admin/users': (_) => (
          200,
          {
            'users': [
              {...admin, 'createdAt': 0},
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: admin, location: '/compta');
      await tester.tap(find.text('Relier mon compte à un membre'));
      await tester.pumpAndSettle();
      expect(find.text('Akela (vous)'), findsOneWidget);
    },
  );

  testWidgets(
    'a unit staff treasurer opens the unit’s categories from the Compta, adds one, is told when its list already has the name, renames and deletes it, then comes back',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var categories = <Map<String, dynamic>>[
        {'id': 1, 'kind': 'income', 'name': 'Cotisations'},
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [comptaSection(2, 'Staff', 'staff', canWrite: true)],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'GET /api/compta/categories': (_) =>
            (200, {'categories': categories, 'unitTreasurer': true}),
        'POST /api/compta/categories': (body) {
          if (body['name'] == 'Cotisations' && body['kind'] == 'income') {
            return (409, {'error': 'category_name_taken'});
          }
          categories = [
            ...categories,
            {'id': 2, 'kind': body['kind'], 'name': body['name']},
          ];
          return (201, categories.last);
        },
        'PATCH /api/compta/categories/2': (body) {
          categories = [
            categories.first,
            {'id': 2, 'kind': 'expense', 'name': body['name']},
          ];
          return (200, categories.last);
        },
        'DELETE /api/compta/categories/2': (_) {
          categories = [categories.first];
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');
      await tester.tap(find.text('Catégories de dépenses et de recettes'));
      await tester.pumpAndSettle();
      expect(find.text('Catégories'), findsOneWidget);
      expect(find.text('Cotisations'), findsOneWidget);
      expect(find.text('Aucune catégorie.'), findsOneWidget);

      await tester.tap(find.text('Ajouter une catégorie de recettes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Cotisations');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Une catégorie de cette liste porte déjà ce nom.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajouter une catégorie de dépenses'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle catégorie de dépenses'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' Nourriture ');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/categories').last, {
        'kind': 'expense',
        'name': 'Nourriture',
      });
      expect(find.text('Aucune catégorie.'), findsNothing);

      await tester.tap(find.byTooltip('Modifier Nourriture'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Nourriture / boissons');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/categories/2'), [
        {'name': 'Nourriture / boissons'},
      ]);
      expect(find.text('Nourriture / boissons'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Nourriture / boissons'));
      await tester.pumpAndSettle();
      expect(
        find.text('Elle disparaîtra de la liste des dépenses de l’unité.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Nourriture / boissons'), findsNothing);
      expect(find.text('Aucune catégorie.'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Staff'), findsOneWidget);
    },
  );

  testWidgets(
    'an animateur reads the unit’s categories without changing them, and is told who defines them',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta/categories': (_) => (
          200,
          {
            'categories': [
              {'id': 1, 'kind': 'expense', 'name': 'Assurance'},
              {'id': 2, 'kind': 'income', 'name': 'Cotisations'},
            ],
            'unitTreasurer': false,
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: raksha,
        location: '/compta/categories',
      );
      expect(find.text('Assurance'), findsOneWidget);
      expect(find.text('Cotisations'), findsOneWidget);
      expect(
        find.textContaining('Les comptables du staff d’unité les définissent.'),
        findsOneWidget,
      );
      expect(find.textContaining('Ajouter une catégorie'), findsNothing);
      expect(find.byTooltip('Modifier Assurance'), findsNothing);
    },
  );

  testWidgets(
    'a unit staff treasurer chooses a section’s default bank account, which every reader sees',
    (tester) async {
      final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);
      var defaultId = 7;
      Map<String, dynamic> account(int id, String name, String iban) => {
        'id': id,
        'name': name,
        'iban': iban,
        'isDefault': id == defaultId,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [
              comptaSection(
                1,
                'Meute',
                'louveteaux',
                bankAccounts: [
                  account(8, 'Compte camp', 'BE62510007547061'),
                  account(7, 'Compte courant', 'BE68539007547034'),
                ],
              ),
            ],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'POST /api/compta/bank-accounts/8/default': (_) {
          defaultId = 8;
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');
      expect(find.text('Compte courant (par défaut)'), findsOneWidget);
      expect(find.byTooltip('Choisir Compte courant par défaut'), findsNothing);

      await tester.tap(find.byTooltip('Choisir Compte camp par défaut'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('POST /api/compta/bank-accounts/8/default'),
        hasLength(1),
      );
      expect(find.text('Compte camp (par défaut)'), findsOneWidget);
      expect(find.text('Compte courant'), findsOneWidget);
    },
  );
}
