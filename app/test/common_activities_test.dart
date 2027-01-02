import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show dragLastFirst, tapText;
import 'compta_test.dart'
    show activity, comptaSection, current, hathi, label, menu, years;
import 'support.dart';

void main() {
  testWidgets(
    'a unit staff treasurer opens the common activities of the year shown from the Compta, enters one for the sections they check, changes its sections and deletes it',
    (tester) async {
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
        'DELETE /api/compta/activities/7': (_) {
          activities = [];
          return (200, {'ok': true});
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
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Activités communes'));
      await tester.pumpAndSettle();
      expect(
        find.text('Activités communes · ${label(current)}'),
        findsOneWidget,
      );
      expect(
        find.text('Aucune activité commune en ${label(current)}.'),
        findsOneWidget,
      );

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
      expect(find.text('Souper d’unité'), findsOneWidget);
      expect(find.text('Meute, Troupe'), findsOneWidget);

      await tester.tap(find.byTooltip('Modifier Souper d’unité'));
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
      expect(find.text('Meute, Staff'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Souper d’unité'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Elle disparaîtra de la comptabilité de toutes ses sections.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('DELETE /api/compta/activities/7'), hasLength(1));
      expect(find.text('Souper d’unité'), findsNothing);
    },
  );

  for (final (using, known, message, done) in [
    (
      [1, 2],
      true,
      'Elle ne peut pas être supprimée : des dépenses ou des recettes y sont liées (Meute et Troupe).\n\n'
          'À la place, elle peut devenir une activité non commune dans chacune de ces sections, avec ses dépenses et ses recettes.\n\n'
          'Elle disparaîtra de la comptabilité des autres sections (Staff).',
      '« Souper d’unité » n’est plus une activité commune : elle reste dans les activités de Meute et Troupe.',
    ),
    (
      [1],
      false,
      'Elle ne peut pas être supprimée : des dépenses ou des recettes y sont liées (Meute).\n\n'
          'À la place, elle peut devenir une activité non commune de cette section, avec ses dépenses et ses recettes.\n\n'
          'Elle disparaîtra de la comptabilité des autres sections (Troupe et Staff).',
      '« Souper d’unité » n’est plus une activité commune : elle reste dans les activités de Meute.',
    ),
  ]) {
    testWidgets(
      'deleting a common activity used by ${using.length} of its sections${known ? ' offers at once' : ', since the page was loaded, then offers'} to make it one of their own instead, which is done once confirmed',
      (tester) async {
        var activities = [
          activity(
            7,
            1,
            'Souper d’unité',
            [1, 2, 3],
            common: true,
            canEdit: true,
            usedIn: known ? using : [],
          ),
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
                comptaSection(2, 'Troupe', 'eclaireurs'),
                comptaSection(3, 'Staff', 'staff', canWrite: true),
              ],
              'unitTreasurer': true,
              'linked': true,
            },
          ),
          'DELETE /api/compta/activities/7': (_) =>
              (409, {'error': 'activity_in_use', 'sectionIds': using}),
          'POST /api/compta/activities/7/split': (_) {
            activities = [
              for (final s in using) activity(7 + s, 1, 'Souper d’unité', [s]),
            ];
            return (200, {'ok': true});
          },
        });
        await pumpApp(
          tester,
          server,
          user: hathi,
          location: '/compta/years/1/activities',
        );
        Future<void> delete() async {
          await tester.tap(find.byTooltip('Supprimer Souper d’unité'));
          await tester.pumpAndSettle();
          if (known) return;
          await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
          await tester.pumpAndSettle();
        }

        await delete();
        expect(
          find.text('Transformer l’activité Souper d’unité ?'),
          findsOneWidget,
        );
        expect(find.text(message), findsOneWidget);
        expect(
          server.bodiesOf('DELETE /api/compta/activities/7'),
          hasLength(known ? 0 : 1),
        );
        await tester.tap(find.text('Annuler'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/compta/activities/7/split'), isEmpty);
        expect(find.text('Souper d’unité'), findsOneWidget);

        await delete();
        await tester.tap(find.text('Transformer'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/compta/activities/7/split'),
          hasLength(1),
        );
        expect(find.text('Souper d’unité'), findsNothing);
        expect(find.text(done), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a unit staff treasurer drags the common activities of the year into another order, which the page then follows',
    (tester) async {
      var activities = [
        activity(6, 1, 'Hike d’unité', [1, 2], common: true, canEdit: true),
        activity(7, 1, 'Souper d’unité', [1, 2], common: true, canEdit: true),
        activity(8, 2, 'Fête d’unité', [1, 2], common: true, canEdit: true),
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
              comptaSection(2, 'Troupe', 'eclaireurs'),
            ],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
        'PATCH /api/compta/years/1/activities/order': (body) {
          activities = [
            for (final id in body['activityIds'] as List)
              activities.firstWhere((a) => a['id'] == id),
          ];
          return (200, {'ok': true});
        },
      });
      await pumpApp(
        tester,
        server,
        user: hathi,
        location: '/compta/years/1/activities',
      );
      await dragLastFirst(tester);
      await tapText(tester, 'Enregistrer');
      expect(server.bodiesOf('PATCH /api/compta/years/1/activities/order'), [
        {
          'activityIds': [7, 6],
        },
      ]);
      expect(find.text('Ordre des activités'), findsNothing);
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(top('Souper d’unité'), lessThan(top('Hike d’unité')));
    },
  );

  testWidgets('a common activity says in which of its sections it is closed', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': hathi}),
      'GET /api/compta': (_) => (
        200,
        {
          'years': years,
          'activities': [
            activity(
              3,
              1,
              'Souper d’unité',
              [1, 2, 3],
              common: true,
              closedIn: [1, 3],
            ),
          ],
          'sections': [
            comptaSection(1, 'Meute', 'louveteaux'),
            comptaSection(2, 'Troupe', 'eclaireurs'),
            comptaSection(3, 'Staff', 'staff', canWrite: true),
          ],
          'unitTreasurer': true,
          'linked': true,
        },
      ),
    });
    await pumpApp(tester, server, user: hathi, location: '/compta');
    await tester.tap(find.byTooltip(menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activités communes'));
    await tester.pumpAndSettle();
    expect(
      find.text('Meute, Troupe, Staff\nClôturée pour Meute, Staff'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a unit staff treasurer copies the previous year’s common activities: they are named before, and those already there are said',
    (tester) async {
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
      await pumpApp(
        tester,
        server,
        user: hathi,
        location: '/compta/years/2/activities',
      );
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
      expect(find.text('Week-end d’unité'), findsOneWidget);
      expect(find.text('Meute, Staff'), findsOneWidget);
    },
  );

  testWidgets(
    'the copy is not offered when the year before has no common activity or is not in the Compta; a section’s treasurer reads the common activities without changing them',
    (tester) async {
      Map<String, dynamic> compta(bool unit) => {
        'years': years,
        'activities': [
          activity(3, 2, 'Souper d’unité', [1], common: true, canEdit: unit),
          activity(4, 2, 'Week-end d’unité', [1], common: true, canEdit: unit),
          activity(5, 1, 'Camp', [1]),
        ],
        'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: true)],
        'unitTreasurer': unit,
        'linked': true,
      };
      var answer = compta(true);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (200, answer),
      });
      await pumpApp(
        tester,
        server,
        user: hathi,
        location: '/compta/years/2/activities',
      );
      expect(find.text('Nouvelle activité commune'), findsOneWidget);
      expect(find.text('Réordonner'), findsOneWidget);
      expect(find.byTooltip('Modifier Souper d’unité'), findsOneWidget);
      expect(
        find.textContaining('Recopier'),
        findsNothing,
        reason: '${label(current)} has no common activity',
      );

      answer = compta(false);
      await tester.fling(
        find.text('Souper d’unité'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.text('Souper d’unité'), findsOneWidget);
      expect(
        find.textContaining('Les comptables du staff d’unité les définissent.'),
        findsOneWidget,
      );
      expect(find.text('Nouvelle activité commune'), findsNothing);
      expect(find.text('Réordonner'), findsNothing);
      expect(find.byTooltip('Modifier Souper d’unité'), findsNothing);
    },
  );

  testWidgets(
    'the common activities of the earliest scout year have none to copy',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': years,
            'activities': [
              activity(
                3,
                1,
                'Souper d’unité',
                [1],
                common: true,
                canEdit: true,
              ),
            ],
            'sections': [comptaSection(1, 'Meute', 'louveteaux')],
            'unitTreasurer': true,
            'linked': true,
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: hathi,
        location: '/compta/years/1/activities',
      );
      expect(find.text('Souper d’unité'), findsOneWidget);
      expect(find.textContaining('Recopier'), findsNothing);
    },
  );
}
