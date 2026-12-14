import 'package:admin_scouts/core/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'compta_test.dart' show activity, comptaSection;
import 'support.dart';

final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);
final today = isoDate(DateUtils.dateOnly(DateTime.now()));

final categories = [
  {'id': 1, 'kind': 'expense', 'name': 'Nourriture / boissons'},
  {'id': 2, 'kind': 'expense', 'name': 'Ticket d’entrée'},
  {'id': 3, 'kind': 'income', 'name': 'Cotisations'},
];

Map<String, dynamic> entry(
  int id,
  String kind,
  String date,
  int amount,
  String description, {
  List<Map<String, dynamic>>? lines,
  String? debtor,
  String? repaidOn,
}) => {
  'id': id,
  'sectionId': 1,
  'kind': kind,
  'date': date,
  'amount': amount,
  'activityId': 5,
  'categories':
      lines ??
      [
        {'categoryId': null, 'amount': amount},
      ],
  'description': description,
  'debtor': debtor,
  'repaidOn': repaidOn,
};

/// The meute's books of 2026-2027, with its one activity, « Camp ».
FakeServer books({
  required bool canWrite,
  required List<Map<String, dynamic>> Function() entries,
  List<Map<String, dynamic>>? activities,
  Map<String, (int, Object) Function(Map<String, dynamic>)> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': baloo}),
  'GET /api/compta': (_) => (
    200,
    {
      'years': [
        {'id': 1, 'startYear': 2026},
      ],
      'activities': [
        activity(5, 1, 'Camp', [1]),
      ],
      'sections': [comptaSection(1, 'Meute', 'louveteaux', canWrite: canWrite)],
      'unitTreasurer': false,
      'linked': true,
    },
  ),
  'GET /api/compta/sections/1/years/1/entries': (_) => (
    200,
    {
      'section': comptaSection(1, 'Meute', 'louveteaux'),
      'year': {'id': 1, 'startYear': 2026},
      'canWrite': canWrite,
      'activities':
          activities ??
          [
            activity(5, 1, 'Camp', [1]),
          ],
      'categories': categories,
      'entries': entries(),
    },
  ),
  ...more,
});

void main() {
  testWidgets(
    'a section’s treasurer opens its books of the year from the Compta and enters an expense, under « Autre » unless they choose a category',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        entries: () => entries,
        more: {
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              {'id': 9, 'sectionId': 1, ...body},
            ];
            return (201, entries.first);
          },
        },
      );
      await pumpApp(tester, server, user: baloo, location: '/compta');
      await tester.tap(find.text('Dépenses et recettes 2026-2027'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · 2026-2027'), findsOneWidget);
      expect(
        find.text('Aucune dépense ni recette en 2026-2027.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Nouvelle dépense'));
      await tester.pumpAndSettle();
      expect(find.text('Autre'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '42,5');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        ' Courses du samedi ',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/entries'), [
        {
          'kind': 'expense',
          'date': today,
          'amount': 4250,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 4250},
          ],
          'description': 'Courses du samedi',
          'debtor': null,
          'repaidOn': null,
        },
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Courses du samedi'), findsOneWidget);
      expect(find.text('−42,50 €'), findsNWidgets(2));
      expect(find.textContaining('Camp\nAutre'), findsOneWidget);
    },
  );

  testWidgets(
    'an expense split among categories is saved once their amounts make its own, the rest to spread being said',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        more: {
          'POST /api/compta/sections/1/entries': (body) =>
              (201, {'id': 9, 'sectionId': 1, ...body}),
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      await tester.tap(find.text('Nouvelle dépense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '100');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Journée à Pairi Daiza',
      );
      await tester.tap(find.text('Autre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ticket d’entrée').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Répartir sur une autre catégorie'));
      await tester.pumpAndSettle();

      final amounts = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(TextField, 'Montant'),
      );
      expect(amounts, findsNWidgets(3));
      expect(find.text('100,00'), findsOneWidget);
      await tester.enterText(amounts.at(1), '80');
      await tester.enterText(amounts.at(2), '15');
      await tester.pump();
      expect(find.text('Reste à répartir : 5,00 €'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Enregistrer');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await tester.enterText(amounts.at(2), '20');
      await tester.pump();
      expect(find.textContaining('Reste à répartir'), findsNothing);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(
        server
            .bodiesOf('POST /api/compta/sections/1/entries')
            .single['categories'],
        [
          {'categoryId': 2, 'amount': 8000},
          {'categoryId': null, 'amount': 2000},
        ],
      );
    },
  );

  testWidgets(
    'an expense advanced by someone says whether they were repaid, and the treasurer enters when',
    (tester) async {
      var entries = [
        entry(9, 'expense', '2026-10-03', 1250, 'Bricolage', debtor: 'Raksha'),
      ];
      final server = books(
        canWrite: true,
        entries: () => entries,
        more: {
          'PATCH /api/compta/entries/9': (body) {
            entries = [
              {'id': 9, 'sectionId': 1, 'kind': 'expense', ...body},
            ];
            return (200, entries.first);
          },
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      expect(
        find.textContaining('Débiteur : Raksha · pas encore remboursé'),
        findsOneWidget,
      );

      await tester.tap(find.text('Bricolage'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la dépense'), findsOneWidget);
      await tester.ensureVisible(find.text('Pas encore remboursé'));
      await tester.tap(find.text('Pas encore remboursé'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Remboursé le 10/10/2026'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/entries/9'), [
        {
          'date': '2026-10-03',
          'amount': 1250,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 1250},
          ],
          'description': 'Bricolage',
          'debtor': 'Raksha',
          'repaidOn': '2026-10-10',
        },
      ]);
      expect(
        find.textContaining('Débiteur : Raksha · remboursé le 10/10/2026'),
        findsOneWidget,
      );
    },
  );

  testWidgets('the treasurer deletes an entry once confirmed', (tester) async {
    var entries = [entry(9, 'income', '2026-11-02', 4000, 'Cotisation')];
    final server = books(
      canWrite: true,
      entries: () => entries,
      more: {
        'DELETE /api/compta/entries/9': (_) {
          entries = [];
          return (200, {'ok': true});
        },
      },
    );
    await pumpApp(
      tester,
      server,
      user: baloo,
      location: '/compta/sections/1/years/1',
    );
    expect(find.text('+40,00 €'), findsOneWidget);
    await tester.tap(find.text('Cotisation'));
    await tester.pumpAndSettle();
    expect(find.text('Modifier la recette'), findsOneWidget);
    await tester.tap(find.text('Supprimer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(server.bodiesOf('DELETE /api/compta/entries/9'), hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(
      find.text('Aucune dépense ni recette en 2026-2027.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'an animateur reads the section’s expenses and income, its totals and their categories, without entering any',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [
          entry(
            10,
            'income',
            '2026-11-02',
            12000,
            'Cotisations',
            lines: [
              {'categoryId': 3, 'amount': 12000},
            ],
          ),
          entry(
            9,
            'expense',
            '2026-10-03',
            4250,
            'Courses',
            lines: [
              {'categoryId': 1, 'amount': 3000},
              {'categoryId': null, 'amount': 1250},
            ],
          ),
        ],
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      expect(find.text('−42,50 €'), findsOneWidget);
      expect(find.text('120,00 €'), findsOneWidget);
      expect(find.text('77,50 €'), findsOneWidget);
      expect(
        find.textContaining('Nourriture / boissons 30,00 € · Autre 12,50 €'),
        findsOneWidget,
      );
      expect(find.text('Nouvelle dépense'), findsNothing);
      await tester.tap(find.text('Courses'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'a treasurer whose section has no activity that year is told to add one first',
    (tester) async {
      final server = books(canWrite: true, entries: () => [], activities: []);
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      expect(
        find.textContaining(
          'Ajoutez d’abord une activité à Meute pour 2026-2027',
        ),
        findsOneWidget,
      );
      expect(find.text('Nouvelle dépense'), findsNothing);
    },
  );
}
