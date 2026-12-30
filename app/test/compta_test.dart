import 'package:admin_scouts/core/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// [totals] by year id: the section's (income, expenses), in cents; nothing entered in the others.
Map<String, dynamic> comptaSection(
  int id,
  String name,
  String branch, {
  bool canWrite = false,
  bool member = true,
  bool hasBankAccount = false,
  Map<int, (int, int)> totals = const {},
}) => {
  'id': id,
  'name': name,
  'branch': branch,
  'deskCode': null,
  'deskName': null,
  'canWrite': canWrite,
  'member': member,
  'hasBankAccount': hasBankAccount,
  'totals': [
    for (final yearId in [2, 1])
      {
        'yearId': yearId,
        'income': totals[yearId]?.$1 ?? 0,
        'expenses': totals[yearId]?.$2 ?? 0,
      },
  ],
};

final raksha = userJson(id: 3, name: 'Raksha', isAdmin: false);
final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);

/// The scout year under way and the next one.
final current = scoutYearOf(DateTime.now());
final years = [
  {'id': 2, 'startYear': current + 1, 'current': false},
  {'id': 1, 'startYear': current, 'current': true},
];
String label(int startYear) => scoutYearLabel(startYear);

Map<String, dynamic> activity(
  int id,
  int yearId,
  String name,
  List<int> sectionIds, {
  bool common = false,
  bool canEdit = false,
  List<int> closedIn = const [],
  List<int> usedIn = const [],
}) => {
  'id': id,
  'yearId': yearId,
  'name': name,
  'common': common,
  'sectionIds': sectionIds,
  'closedSectionIds': closedIn,
  'usedSectionIds': usedIn,
  'canEdit': canEdit,
};

const menu = 'Catégories, activités communes et familles';

void main() {
  testWidgets('an animateur reads « Lecture seule » beside their section', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (
        200,
        {
          'years': years,
          'activities': [],
          'sections': [comptaSection(1, 'Meute Fleur Rouge', 'louveteaux')],
          'unitTreasurer': false,
          'linked': true,
        },
      ),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    expect(find.text('Meute Fleur Rouge'), findsOneWidget);
    expect(find.text('Louveteaux · Lecture seule'), findsOneWidget);
    expect(find.text('Tes sections'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Dépense'), findsNothing);
  });

  testWidgets('a section’s treasurer reads « Comptable » beside it', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (
        200,
        {
          'years': years,
          'activities': [],
          'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: true)],
          'unitTreasurer': false,
          'linked': true,
        },
      ),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    expect(find.text('Louveteaux · Comptable'), findsOneWidget);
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
          'Tu n’as accès à la comptabilité d’aucune section. Elle est ouverte aux animateurs de leur section et au staff d’unité.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the Compta opens on the scout year an administrator made current, even before it starts: a section opens on its page of that year, or of another year once chosen',
    (tester) async {
      (int, Object) page(int yearId, int startYear) => (
        200,
        {
          'section': comptaSection(1, 'Meute', 'louveteaux'),
          'year': {
            'id': yearId,
            'startYear': startYear,
            'current': yearId == 2,
          },
          'canWrite': false,
          'unitTreasurer': false,
          'activities': [],
          'categories': [],
          'bankAccounts': [],
          'counterparties': [],
          'members': [],
          'entries': [],
          'transfers': [],
          'balances': [
            {'bankAccountId': null, 'amount': 0},
          ],
          'balancesOn': '2026-12-14',
          'cashOpeningBalance': 0,
        },
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [
              {'id': 2, 'startYear': current + 1, 'current': true},
              {'id': 1, 'startYear': current, 'current': false},
            ],
            'activities': [],
            'sections': [comptaSection(1, 'Meute', 'louveteaux')],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
        'GET /api/compta/sections/1/years/1/entries': (_) => page(1, current),
        'GET /api/compta/sections/1/years/2/entries': (_) =>
            page(2, current + 1),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · ${label(current + 1)}'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Année précédente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · ${label(current)}'), findsOneWidget);
    },
  );

  testWidgets(
    'the Compta shows each section’s income, expenses and balance of the year chosen, a balance below zero with its sign',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [],
            'sections': [
              comptaSection(
                1,
                'Meute',
                'louveteaux',
                totals: {1: (234000, 181245), 2: (0, 4250)},
              ),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      expect(find.text('Recettes'), findsOneWidget);
      expect(find.text('2\u00a0340,00\u00a0€'), findsOneWidget);
      expect(find.text('1\u00a0812,45\u00a0€'), findsOneWidget);
      expect(find.text('527,55\u00a0€'), findsOneWidget);

      await tester.tap(find.byTooltip('Année suivante'));
      await tester.pumpAndSettle();
      expect(find.text('0,00\u00a0€'), findsOneWidget);
      expect(find.text('42,50\u00a0€'), findsOneWidget);
      expect(find.text('−42,50\u00a0€'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff reads its own sections under « Tes sections », above the others',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [],
            'sections': [
              comptaSection(3, 'Staff', 'staff'),
              comptaSection(1, 'Meute', 'louveteaux', member: false),
              comptaSection(2, 'Troupe', 'eclaireurs', member: false),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');
      final tops = [
        for (final text in [
          'Tes sections',
          'Staff',
          'Autres sections',
          'Meute',
          'Troupe',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(tops, [...tops]..sort());
    },
  );

  testWidgets(
    'a section’s treasurer enters an expense from the Compta, and the section’s balance follows',
    (tester) async {
      var expenses = 0;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [
              activity(5, 1, 'Camp', [1]),
            ],
            'sections': [
              comptaSection(
                1,
                'Meute',
                'louveteaux',
                canWrite: true,
                totals: {1: (0, expenses)},
              ),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
        'GET /api/compta/sections/1/years/1/entries': (_) => (
          200,
          {
            'section': comptaSection(1, 'Meute', 'louveteaux'),
            'year': {'id': 1, 'startYear': current, 'current': true},
            'canWrite': true,
            'unitTreasurer': false,
            'activities': [
              activity(5, 1, 'Camp', [1]),
            ],
            'categories': [],
            'bankAccounts': [],
            'counterparties': [],
            'members': [],
            'entries': [],
            'transfers': [],
            'balances': [
              {'bankAccountId': null, 'amount': 0},
            ],
            'balancesOn': '2026-12-14',
            'cashOpeningBalance': 0,
          },
        ),
        'POST /api/compta/sections/1/entries': (body) {
          expenses = body['amount'] as int;
          return (201, {'id': 9, 'sectionId': 1, 'receipts': 0, ...body});
        },
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      await tester.tap(find.widgetWithText(FilledButton, 'Dépense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '42,5');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Courses du samedi',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final sent = server
          .bodiesOf('POST /api/compta/sections/1/entries')
          .single;
      expect(
        [sent['kind'], sent['amount'], sent['activityId']],
        ['expense', 4250, 5],
      );
      expect(find.text('Louveteaux · Comptable'), findsOneWidget);
      expect(find.text('−42,50\u00a0€'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Recette'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle recette'), findsOneWidget);
    },
  );

  testWidgets(
    'a treasurer whose section has no activity that year is told on the Compta to add one first',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [
              activity(5, 2, 'Camp', [1]),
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
      expect(
        find.text(
          'Ajoute d’abord une activité à Meute pour ${label(current)}, dans l’onglet « Activités » de la section : chaque dépense ou recette est celle d’une activité.',
        ),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Dépense'), findsNothing);

      await tester.tap(find.byTooltip('Année suivante'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Dépense'), findsOneWidget);
    },
  );

  testWidgets(
    'without any scout year, the Compta says who adds them and no section opens',
    (tester) async {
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
          'Aucune année scoute pour l’instant : un administrateur les ajoute dans Membres.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Retour'), findsNothing);
    },
  );

  testWidgets(
    'the Compta’s menu offers the categories to a section’s treasurer, not the common activities',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [],
            'sections': [
              comptaSection(1, 'Meute', 'louveteaux', canWrite: true),
            ],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: raksha, location: '/compta');
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      expect(find.text('Catégories'), findsOneWidget);
      expect(find.text('Activités communes'), findsNothing);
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
          'Ton compte n’est relié à aucun membre de l’unité, la Compta ne sait donc pas encore quelle section est la tienne. Un administrateur le relie à ta fiche dans le mode admin, onglet « Utilisateurs ».',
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
            'users': [accountJson(admin)],
          },
        ),
        'GET /api/admin/invites': (_) => (200, {'invites': []}),
      });
      await pumpApp(tester, server, user: admin, location: '/compta');
      await tester.tap(find.text('Relier mon compte à un membre'));
      await tester.pumpAndSettle();
      expect(find.text('Akela (toi)'), findsOneWidget);
    },
  );

  testWidgets(
    'a unit staff treasurer opens the unit’s categories from the Compta, adds one, is told when its list already has the name, renames and deletes it, then comes back',
    (tester) async {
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
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Catégories'));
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
}
