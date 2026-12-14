import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

Finder logo(String asset) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName == asset,
);

void main() {
  testWidgets(
    'a new section is sent with its name and branch, and listed with its branch’s logo',
    (tester) async {
      var sections = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/users': (_) => (200, {'users': []}),
        'GET /api/admin/sections': (_) => (200, {'sections': sections}),
        'POST /api/admin/sections': (body) {
          sections = [
            {'id': 1, ...body},
          ];
          return (201, sections.single);
        },
      });
      await pumpApp(tester, server, user: userJson());
      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sections'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune section pour l’instant.'), findsOneWidget);

      await tester.tap(find.text('Nouvelle section'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Nom'), ' Seeonee ');
      await tester.tap(find.text('Louveteaux'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(server.bodiesOf('POST /api/admin/sections'), [
        {'name': 'Seeonee', 'branch': 'louveteaux'},
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.widgetWithText(ListTile, 'Seeonee'), findsOneWidget);
      expect(find.text('Louveteaux'), findsOneWidget);
      expect(logo('assets/logos/louveteaux.png'), findsOneWidget);
    },
  );

  testWidgets('the route and the unit staff show the app’s logo', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/admin/sections': (_) => (
        200,
        {
          'sections': [
            {'id': 1, 'name': 'Clan', 'branch': 'route'},
            {'id': 2, 'name': 'Staff d’unité', 'branch': 'staff'},
          ],
        },
      ),
    });
    await pumpApp(
      tester,
      server,
      user: userJson(),
      location: '/admin/sections',
    );
    expect(find.text('Route'), findsOneWidget);
    expect(logo('assets/logos/unite.png'), findsNWidgets(2));
  });

  testWidgets(
    'a name already taken keeps the dialog open and says so; changed, the section is saved',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/admin/sections': (_) => (
          200,
          {
            'sections': [
              {'id': 3, 'name': 'Troupe', 'branch': 'eclaireurs'},
            ],
          },
        ),
        'PATCH /api/admin/sections/3': (body) => body['name'] == 'Clan'
            ? (409, {'error': 'section_name_taken'})
            : (200, {'id': 3, ...body}),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/sections',
      );
      expect(find.text('Éclaireurs'), findsOneWidget);

      await tester.tap(find.text('Troupe'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la section'), findsOneWidget);
      await tester.enterText(field('Nom'), 'Clan');
      await tester.tap(find.text('Route'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('Une section porte déjà ce nom.'), findsOneWidget);

      await tester.enterText(field('Nom'), 'Poste');
      await tester.tap(find.text('Pionniers'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/sections/3'), [
        {'name': 'Clan', 'branch': 'route'},
        {'name': 'Poste', 'branch': 'pionniers'},
      ]);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets('a section is deleted once confirmed', (tester) async {
    var sections = [
      {'id': 4, 'name': 'Ribambelle', 'branch': 'baladins'},
    ];
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/admin/sections': (_) => (200, {'sections': sections}),
      'DELETE /api/admin/sections/4': (_) {
        sections = [];
        return (200, {'ok': true});
      },
    });
    await pumpApp(
      tester,
      server,
      user: userJson(),
      location: '/admin/sections',
    );
    await tester.tap(find.byTooltip('Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Supprimer la section Ribambelle ?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(find.text('Aucune section pour l’instant.'), findsOneWidget);
  });
}
