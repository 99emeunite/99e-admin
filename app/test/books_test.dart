import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/dialogs.dart';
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
  Map<String, dynamic>? creditor,
  String? repaidOn,
  int? bankAccountId,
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
  'counterpartyId': creditor?['id'],
  'counterpartyName': creditor?['name'],
  'repaidOn': repaidOn,
  'bankAccountId': bankAccountId,
};

final raksha = {
  'id': 4,
  'kind': 'expense',
  'personId': 3,
  'name': 'Raksha',
  'email': 'raksha@example.be',
  'iban': 'BE71096123456769',
};

/// The meute's accounts: the camp's is its default.
final accounts = [
  {
    'id': 7,
    'name': 'Compte courant',
    'iban': 'BE68539007547034',
    'isDefault': false,
  },
  {
    'id': 8,
    'name': 'Compte camp',
    'iban': 'BE62510007547061',
    'isDefault': true,
  },
];

/// The meute's books of 2026-2027, with its one activity, « Camp ».
FakeServer books({
  required bool canWrite,
  required List<Map<String, dynamic>> Function() entries,
  List<Map<String, dynamic>>? activities,
  List<Map<String, dynamic>> bankAccounts = const [],
  List<Map<String, dynamic>> counterparties = const [],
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
      'bankAccounts': bankAccounts,
      'counterparties': counterparties,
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
          'counterpartyId': null,
          'repaidOn': null,
          'bankAccountId': null,
        },
      ]);
      expect(find.byType(FormDialog), findsNothing);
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
        of: find.byType(FormDialog),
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
    'an expense advanced by a creditor says whether they were repaid, and the treasurer enters when, and from which account',
    (tester) async {
      var entries = [
        entry(9, 'expense', '2026-10-03', 1250, 'Bricolage', creditor: raksha),
      ];
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: accounts,
        counterparties: [raksha],
        more: {
          'PATCH /api/compta/entries/9': (body) {
            entries = [
              {
                'id': 9,
                'sectionId': 1,
                'kind': 'expense',
                ...body,
                'counterpartyName': 'Raksha',
              },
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
        find.textContaining('Avancée par Raksha · à rembourser'),
        findsOneWidget,
      );

      await tester.tap(find.text('Bricolage'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la dépense'), findsOneWidget);
      expect(find.text('Remboursée depuis'), findsOneWidget);
      await tester.ensureVisible(find.text('Pas encore remboursé'));
      await tester.tap(find.text('Pas encore remboursé'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Remboursé le 10/10/2026'), findsOneWidget);
      await tester.ensureVisible(find.text('Espèces'));
      await tester.tap(find.text('Espèces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compte courant').last);
      await tester.pumpAndSettle();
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
          'counterpartyId': 4,
          'repaidOn': '2026-10-10',
          'bankAccountId': 7,
        },
      ]);
      expect(
        find.textContaining(
          'Avancée par Raksha · remboursée le 10/10/2026 sur Compte courant',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a new expense is paid from the section’s default account unless the treasurer chooses cash',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: accounts,
        more: {
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              ...entries,
              {'id': 9 + entries.length, 'sectionId': 1, ...body},
            ];
            return (201, entries.last);
          },
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      Future<void> enter(String description, {bool cash = false}) async {
        await tester.tap(find.text('Nouvelle dépense'));
        await tester.pumpAndSettle();
        expect(find.text('Payée depuis'), findsOneWidget);
        expect(find.text('Compte camp'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, 'Montant'), '5');
        await tester.enterText(
          find.widgetWithText(TextField, 'Description'),
          description,
        );
        await tester.pump();
        if (cash) {
          await tester.ensureVisible(find.text('Compte camp'));
          await tester.tap(find.text('Compte camp'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Espèces').last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
      }

      await enter('Timbres');
      await enter('Pain', cash: true);
      expect(
        server
            .bodiesOf('POST /api/compta/sections/1/entries')
            .map((b) => b['bankAccountId']),
        [8, null],
      );
      expect(find.textContaining('Payée sur Compte camp'), findsOneWidget);
      expect(find.textContaining('Payée en espèces'), findsOneWidget);
    },
  );

  testWidgets(
    'the treasurer makes one of the unit’s members the creditor of an expense, their name and e-mail address taken from Desk, and adds their IBAN',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        more: {
          'GET /api/compta/people': (_) => (
            200,
            {
              'people': [
                {
                  'id': 3,
                  'firstName': 'Raksha',
                  'lastName': 'Louve',
                  'email': 'raksha@example.be',
                  'totem': null,
                  'sections': ['Meute'],
                  'leader': true,
                  'invited': false,
                  'user': null,
                },
              ],
            },
          ),
          'POST /api/compta/counterparties': (body) =>
              (201, {'id': 4, ...body, 'iban': 'BE71096123456769'}),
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
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '12');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Bricolage',
      );
      await tester.ensureVisible(find.text('Payée par la section'));
      await tester.tap(find.text('Payée par la section'));
      await tester.pumpAndSettle();
      expect(find.text('Personne ne correspond.'), findsOneWidget);
      await tester.tap(find.text('Nouveau créditeur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choisir un membre').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextField, 'raksha@example.be'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'IBAN (facultatif)'),
        'BE71 0961 2345 6769',
      );
      await tester.tap(find.text('Enregistrer').last);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/counterparties'), [
        {
          'kind': 'expense',
          'personId': 3,
          'name': 'Raksha Louve',
          'email': 'raksha@example.be',
          'iban': 'BE71 0961 2345 6769',
        },
      ]);
      expect(find.text('Raksha Louve'), findsOneWidget);
      expect(find.text('Remboursée depuis'), findsOneWidget);

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final sent = server.bodiesOf('POST /api/compta/sections/1/entries');
      expect(
        [sent.single['counterpartyId'], sent.single['repaidOn']],
        [4, null],
      );
    },
  );

  testWidgets('a creditor from outside the unit needs only a name', (
    tester,
  ) async {
    final server = books(
      canWrite: true,
      entries: () => [],
      more: {
        'POST /api/compta/counterparties': (body) => (201, {'id': 5, ...body}),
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
    await tester.ensureVisible(find.text('Payée par la section'));
    await tester.tap(find.text('Payée par la section'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nouveau créditeur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Externe'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nom'),
      'Boulangerie Dupont',
    );
    await tester.pump();
    await tester.tap(find.text('Enregistrer').last);
    await tester.pumpAndSettle();
    expect(server.bodiesOf('POST /api/compta/counterparties'), [
      {
        'kind': 'expense',
        'personId': null,
        'name': 'Boulangerie Dupont',
        'email': null,
        'iban': null,
      },
    ]);
    expect(find.text('Boulangerie Dupont'), findsOneWidget);
  });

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
    await tester.ensureVisible(find.text('Supprimer la recette'));
    await tester.tap(find.text('Supprimer la recette'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(server.bodiesOf('DELETE /api/compta/entries/9'), hasLength(1));
    expect(find.byType(FormDialog), findsNothing);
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
      expect(find.byType(FormDialog), findsNothing);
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

  testWidgets(
    'on a phone, the expense’s description being typed stays above the keyboard',
    (tester) async {
      final dpr = tester.view.devicePixelRatio;
      tester.view.physicalSize = Size(400 * dpr, 800 * dpr);
      addTearDown(tester.view.resetPhysicalSize);
      final server = books(canWrite: true, entries: () => []);
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      await tester.tap(find.text('Nouvelle dépense'));
      await tester.pumpAndSettle();
      final description = find.widgetWithText(TextField, 'Description');
      await tester.ensureVisible(description);
      await tester.pumpAndSettle();
      await tester.tap(description);
      await tester.pump();
      tester.view.viewInsets = FakeViewPadding(bottom: 380 * dpr);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();

      final form = find.descendant(
        of: find.byType(FormDialog),
        matching: find.byType(Scrollable),
      );
      final shown = tester.getRect(form.first);
      expect(shown.bottom, lessThanOrEqualTo(800 - 380));
      final field = tester.getRect(description);
      expect(
        field.top >= shown.top && field.bottom <= shown.bottom,
        isTrue,
        reason: 'the field at $field, the form showing $shown',
      );
    },
  );

  testWidgets(
    'an income may have a debtor, chosen among the unit’s debtors and not its creditors, who owes it the section and says when they repaid it',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final mowgli = {
        'id': 6,
        'kind': 'income',
        'personId': 1,
        'name': 'Mowgli',
        'email': null,
        'iban': null,
      };
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: accounts,
        counterparties: [raksha, mowgli],
        more: {
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              {'id': 9, 'sectionId': 1, ...body, 'counterpartyName': 'Mowgli'},
            ];
            return (201, entries.first);
          },
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      await tester.tap(find.text('Nouvelle recette'));
      await tester.pumpAndSettle();
      expect(find.text('Reçue sur'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '40');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Cotisation',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Aucun débiteur'));
      await tester.tap(find.text('Aucun débiteur'));
      await tester.pumpAndSettle();
      expect(find.text('Débiteur'), findsOneWidget);
      expect(find.text('Nouveau débiteur'), findsOneWidget);
      expect(find.text('Raksha'), findsNothing);
      await tester.tap(find.text('Mowgli'));
      await tester.pumpAndSettle();
      expect(find.text('Remboursement reçu sur'), findsOneWidget);
      expect(find.text('Pas encore remboursé'), findsOneWidget);

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final sent = server.bodiesOf('POST /api/compta/sections/1/entries');
      expect(
        [
          sent.single['kind'],
          sent.single['counterpartyId'],
          sent.single['bankAccountId'],
        ],
        ['income', 6, 8],
      );
      expect(
        find.textContaining('Due par Mowgli · à rembourser'),
        findsOneWidget,
      );
    },
  );
}
