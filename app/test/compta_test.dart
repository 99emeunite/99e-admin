import 'package:admin_scouts/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Map<String, dynamic> comptaSection(
  int id,
  String name,
  String branch, {
  bool canWrite = false,
}) => {
  'id': id,
  'name': name,
  'branch': branch,
  'deskCode': null,
  'deskName': null,
  'canWrite': canWrite,
};

final raksha = userJson(id: 3, name: 'Raksha', isAdmin: false);
final hathi = userJson(id: 4, name: 'Hathi', isAdmin: false);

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

const menu = 'Catégories et activités communes';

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
          'Vous n’avez accès à la comptabilité d’aucune section. Elle est ouverte aux animateurs de leur section et au staff d’unité.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the Compta opens on the scout year under way: a section opens on its page of that year, or of another year once chosen',
    (tester) async {
      (int, Object) page(int yearId, int startYear) => (
        200,
        {
          'section': comptaSection(1, 'Meute', 'louveteaux'),
          'year': {'id': yearId, 'startYear': startYear},
          'canWrite': false,
          'unitTreasurer': false,
          'activities': [],
          'categories': [],
          'bankAccounts': [],
          'counterparties': [],
          'entries': [],
        },
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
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
      expect(find.text('Meute · ${label(current)}'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label(current + 1)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · ${label(current + 1)}'), findsOneWidget);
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
          'Aucune année scoute pour l’instant : un administrateur les ajoute en mode admin.',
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
