import 'dart:math';

import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/compta/balance_figures.dart';
import 'package:admin_scouts/ui/dialogs.dart';
import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'compta_test.dart' show activity, comptaSection, hathi;
import 'pdf_text.dart';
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
  int activityId = 5,
  int receipts = 0,
}) => {
  'id': id,
  'sectionId': 1,
  'kind': kind,
  'date': date,
  'amount': amount,
  'activityId': activityId,
  'categories':
      lines ??
      [
        {'categoryId': null, 'amount': amount},
      ],
  'description': description,
  'counterpartyId': creditor?['id'],
  'counterpartyName': creditor?['name'],
  'personId': creditor?['personId'],
  'partyId': creditor?['partyId'] ?? creditor?['id'],
  'repaidOn': repaidOn,
  'bankAccountId': bankAccountId,
  'receipts': receipts,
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
    'holder': 'Unité scoute 99e',
    'iban': 'BE68539007547034',
    'isDefault': false,
    'openingBalance': 0,
  },
  {
    'id': 8,
    'name': 'Compte camp',
    'holder': 'Meute Fleur Rouge',
    'iban': 'BE62510007547061',
    'isDefault': true,
    'openingBalance': 0,
  },
];

/// What the server answers for the meute's page of 2026-2027, with its one activity, « Camp ».
Map<String, dynamic> page({
  bool canWrite = false,
  bool unitTreasurer = false,
  bool unitStaff = false,
  List<Map<String, dynamic>>? activities,
  List<Map<String, dynamic>> bankAccounts = const [],
  List<Map<String, dynamic>> counterparties = const [],
  List<Map<String, dynamic>> members = const [],
  List<Map<String, dynamic>> entries = const [],
  Map<String, List<String>> totems = const {},
  List<Map<String, dynamic>> transfers = const [],
  List<Map<String, dynamic>>? balances,
  int cashOpeningBalance = 0,
  bool driveLinked = true,
}) => {
  'section': comptaSection(1, 'Meute', 'louveteaux'),
  'year': {'id': 1, 'startYear': 2026, 'current': true},
  'canWrite': canWrite,
  'unitTreasurer': unitTreasurer,
  'unitStaff': unitStaff,
  'driveLinked': driveLinked,
  'activities':
      activities ??
      [
        activity(5, 1, 'Camp', [1]),
      ],
  'categories': categories,
  'bankAccounts': bankAccounts,
  'counterparties': counterparties,
  'members': members,
  'entries': entries,
  'totems': totems,
  'transfers': transfers,
  'balances':
      balances ??
      [
        {'bankAccountId': null, 'amount': 0},
        for (final a in bankAccounts) {'bankAccountId': a['id'], 'amount': 0},
      ],
  'balancesOn': '2026-12-14',
  'cashOpeningBalance': cashOpeningBalance,
};

/// The meute's books of 2026-2027.
FakeServer books({
  required bool canWrite,
  required List<Map<String, dynamic>> Function() entries,
  List<Map<String, dynamic>>? activities,
  List<Map<String, dynamic>> bankAccounts = const [],
  List<Map<String, dynamic>> counterparties = const [],
  Map<String, List<String>> totems = const {},
  List<Map<String, dynamic>> Function()? transfers,
  List<Map<String, dynamic>> members = const [],
  Map<String, (int, Object) Function(Map<String, dynamic>)> more = const {},
  bool driveLinked = true,
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': baloo}),
  'GET /api/compta': (_) => (
    200,
    {
      'years': [
        {'id': 1, 'startYear': 2026, 'current': true},
      ],
      'activities': [
        activity(5, 1, 'Camp', [1]),
      ],
      'sections': [
        comptaSection(
          1,
          'Meute',
          'louveteaux',
          canWrite: canWrite,
          hasBankAccount: bankAccounts.isNotEmpty,
        ),
      ],
      'unitTreasurer': false,
      'linked': true,
      'driveLinked': driveLinked,
    },
  ),
  'GET /api/compta/sections/1/years/1/entries': (_) => (
    200,
    page(
      canWrite: canWrite,
      driveLinked: driveLinked,
      activities: activities,
      bankAccounts: bankAccounts,
      counterparties: counterparties,
      members: members,
      entries: entries(),
      totems: totems,
      transfers: transfers?.call() ?? const [],
    ),
  ),
  ...more,
});

/// The meute's page of 2026-2027 as [user] opens it, on the tab named.
Future<void> openTab(
  WidgetTester tester,
  FakeServer server,
  Map<String, dynamic> user,
  String tab,
) async {
  await pumpApp(
    tester,
    server,
    user: user,
    location: '/compta/sections/1/years/1',
  );
  await tester.tap(find.text(tab));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

/// The page of the meute's « Camp » as [user] opens it.
Future<void> openCamp(
  WidgetTester tester,
  FakeServer server,
  Map<String, dynamic> user,
) => pumpApp(
  tester,
  server,
  user: user,
  location: '/compta/sections/1/years/1/activities/5',
);

/// The meute's books with three activities, which [order] answers for their order.
FakeServer threeActivities({
  bool canWrite = true,
  (int, Object) Function(Map<String, dynamic>)? order,
}) {
  var activities = [
    activity(5, 1, 'Camp', [1]),
    activity(6, 1, 'Hike', [1]),
    activity(7, 1, 'Souper d’unité', [1, 2], common: true),
  ];
  return books(
    canWrite: canWrite,
    entries: () => [],
    more: {
      'GET /api/compta/sections/1/years/1/entries': (_) =>
          (200, page(canWrite: canWrite, activities: activities)),
      'PATCH /api/compta/sections/1/years/1/activities/order':
          order ??
          (body) {
            activities = [
              for (final id in body['activityIds'] as List)
                activities.firstWhere((a) => a['id'] == id),
            ];
            return (200, {'ok': true});
          },
    },
  );
}

/// Opens the order of the activities and drags the last one above the first.
Future<void> dragLastFirst(WidgetTester tester) async {
  await tapText(tester, 'Réordonner');
  final handles = find.byIcon(LineIcons.dotsSixVertical);
  final up = tester.getCenter(handles.first) - tester.getCenter(handles.last);
  await tester.timedDrag(
    handles.last,
    up - const Offset(0, 20),
    const Duration(milliseconds: 500),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a section’s treasurer drags its activities into another order, which its page and its PDF then follow',
    (tester) async {
      final server = threeActivities();
      final files = FakeFilePick([]);
      await pumpApp(
        tester,
        server,
        user: baloo,
        files: files,
        location: '/compta/sections/1/years/1',
      );
      await dragLastFirst(tester);
      await tapText(tester, 'Enregistrer');
      expect(
        server.bodiesOf(
          'PATCH /api/compta/sections/1/years/1/activities/order',
        ),
        [
          {
            'activityIds': [7, 5, 6],
          },
        ],
      );
      expect(find.text('Ordre des activités'), findsNothing);
      double top(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(top('Souper d’unité'), lessThan(top('Camp')));
      expect(top('Camp'), lessThan(top('Hike')));

      await tester.tap(find.byTooltip('Exporter en PDF'));
      await tester.pumpAndSettle();
      // The fonts are read from the disk.
      await tester.runAsync(() async {
        await tester.tap(find.text('Résumé'));
        while (files.saved.isEmpty) {
          await tester.pump();
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      await tester.pumpAndSettle();
      final text = pdfText(files.saved.single.pdf);
      for (final part in [
        text.substring(0, text.indexOf('Détail des activités')),
        text.substring(text.indexOf('Détail des activités')),
      ]) {
        expect(
          part,
          matches(RegExp('Souper d’unité.*Camp.*Hike', dotAll: true)),
        );
      }
    },
  );

  testWidgets(
    'an order the section’s activities no longer fit is not saved, and says why',
    (tester) async {
      await pumpApp(
        tester,
        threeActivities(
          order: (_) => (400, {'error': 'invalid', 'field': 'activityIds'}),
        ),
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      await dragLastFirst(tester);
      await tapText(tester, 'Enregistrer');
      expect(
        find.text(
          'Les activités de la section ont changé entre-temps : ferme cette fenêtre et recommence.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'who only reads a section’s books does not order its activities',
    (tester) async {
      await pumpApp(
        tester,
        threeActivities(canWrite: false),
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      expect(find.text('3 activités'), findsOneWidget);
      expect(find.text('Réordonner'), findsNothing);
    },
  );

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
              {'id': 9, 'sectionId': 1, 'receipts': 0, ...body},
            ];
            return (201, entries.first);
          },
        },
      );
      await pumpApp(tester, server, user: baloo, location: '/compta');
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · 2026-2027'), findsOneWidget);

      await tester.tap(find.text('Dépense'));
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
      expect(find.text('+0,00 € · −42,50 €'), findsOneWidget);
      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      expect(find.text('Courses du samedi'), findsOneWidget);
      expect(find.textContaining(' · Autre\n'), findsOneWidget);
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
              (201, {'id': 9, 'sectionId': 1, 'receipts': 0, ...body}),
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Dépense'));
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
                'receipts': 0,
                ...body,
                'counterpartyName': 'Raksha',
              },
            ];
            return (200, entries.first);
          },
        },
      );
      await openCamp(tester, server, baloo);
      expect(
        find.textContaining('Avancée par Raksha · à rembourser'),
        findsOneWidget,
      );

      await tester.tap(find.text('Bricolage'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la dépense'), findsOneWidget);
      expect(find.text('Remboursée depuis'), findsNothing);
      await tester.ensureVisible(find.text('Pas encore remboursé'));
      await tester.tap(find.text('Pas encore remboursé'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Remboursé le 10/10/2026'), findsOneWidget);
      expect(find.text('Remboursée depuis'), findsOneWidget);
      await tester.ensureVisible(find.text('Espèces'));
      await tester.tap(find.text('Espèces'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Compte courant (BE68 5390 0754 7034)').last);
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
    'a new expense is paid from the section’s default account unless the treasurer chooses another or cash, each account offered as « Compte » with its IBAN and shown as « Compte » on the expense',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: [
          ...accounts,
          {
            'id': 9,
            'name': '99e Unité',
            'holder': 'Unité scoute 99e',
            'iban': 'BE71096123456769',
            'isDefault': false,
            'openingBalance': 0,
          },
        ],
        more: {
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              ...entries,
              {
                'id': 9 + entries.length,
                'sectionId': 1,
                'receipts': 0,
                ...body,
              },
            ];
            return (201, entries.last);
          },
        },
      );
      await openCamp(tester, server, baloo);
      Future<void> enter(String description, {String? from}) async {
        await tester.tap(find.text('Dépense'));
        await tester.pumpAndSettle();
        expect(find.text('Payée depuis'), findsOneWidget);
        expect(find.text('Compte camp (BE62 5100 0754 7061)'), findsOneWidget);
        await tester.enterText(find.widgetWithText(TextField, 'Montant'), '5');
        await tester.enterText(
          find.widgetWithText(TextField, 'Description'),
          description,
        );
        await tester.pump();
        if (from != null) {
          await tester.ensureVisible(
            find.text('Compte camp (BE62 5100 0754 7061)'),
          );
          await tester.tap(find.text('Compte camp (BE62 5100 0754 7061)'));
          await tester.pumpAndSettle();
          expect(
            find.text('Compte 99e Unité (BE71 0961 2345 6769)'),
            findsWidgets,
          );
          expect(
            find.text('Compte courant (BE68 5390 0754 7034)'),
            findsWidgets,
          );
          await tester.tap(find.text(from).last);
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
      }

      await enter('Timbres');
      await enter('Pain', from: 'Espèces');
      await enter('Cordes', from: 'Compte 99e Unité (BE71 0961 2345 6769)');
      expect(
        server
            .bodiesOf('POST /api/compta/sections/1/entries')
            .map((b) => b['bankAccountId']),
        [8, null, 9],
      );
      expect(find.textContaining('Payée sur Compte camp'), findsOneWidget);
      expect(find.textContaining('Payée en espèces'), findsOneWidget);
      expect(find.textContaining('Payée sur Compte 99e Unité'), findsOneWidget);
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
              (201, {'id': 9, 'sectionId': 1, 'receipts': 0, ...body}),
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Dépense'));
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
      expect(find.text('Payée depuis'), findsNothing);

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
    await openCamp(tester, server, baloo);
    await tester.tap(find.text('Dépense'));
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
    await openCamp(tester, server, baloo);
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
    expect(find.text('Aucune dépense ni recette'), findsOneWidget);
  });

  testWidgets(
    'a treasurer selects several expenses and incomes of an activity and moves them to another open one, then deletes others once confirmed',
    (tester) async {
      var entries = [
        entry(9, 'income', '2026-11-04', 4000, 'Vente de gaufres'),
        entry(10, 'expense', '2026-11-03', 1200, 'Farine'),
        entry(11, 'expense', '2026-11-02', 3000, 'Bus'),
        for (final (id, name) in const [(12, 'Mowgli'), (13, 'Rama')])
          {
            ...entry(id, 'income', '2026-11-01', 500, 'Goûter'),
            'counterpartyId': id,
            'counterpartyName': name,
            'batchId': 12,
          },
      ];
      final server = books(
        canWrite: true,
        entries: () => entries,
        activities: [
          activity(5, 1, 'Camp', [1]),
          activity(6, 1, 'Hike', [1]),
          activity(7, 1, 'Fête', [1], closedIn: [1]),
        ],
        more: {
          'POST /api/compta/sections/1/entries/move': (body) {
            entries = [
              for (final e in entries)
                (body['entryIds'] as List).contains(e['id'])
                    ? {...e, 'activityId': body['activityId']}
                    : e,
            ];
            return (200, {'ok': true});
          },
          'POST /api/compta/sections/1/entries/delete': (body) {
            entries = [
              for (final e in entries)
                if (!(body['entryIds'] as List).contains(e['id'])) e,
            ];
            return (200, {'ok': true});
          },
        },
      );
      await openCamp(tester, server, baloo);
      Future<void> tap(Finder what) async {
        await tester.ensureVisible(what);
        await tester.pumpAndSettle();
        await tester.tap(what);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Sélectionner'));
      expect(find.text('0 sélectionnée'), findsOneWidget);
      await tap(find.text('Vente de gaufres'));
      await tap(find.text('Farine'));
      expect(find.text('2 sélectionnées'), findsOneWidget);
      await tap(find.byTooltip('Déplacer vers une autre activité'));
      expect(find.text('Déplacer 2 opérations vers…'), findsOneWidget);
      expect(find.text('Fête'), findsNothing);
      await tap(find.text('Hike'));
      expect(server.bodiesOf('POST /api/compta/sections/1/entries/move'), [
        {
          'entryIds': [9, 10],
          'activityId': 6,
        },
      ]);
      expect(find.text('2 opérations déplacées vers Hike.'), findsOneWidget);
      expect(find.text('Farine'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);

      // Once the message no longer covers the last lines.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Bus'));
      await tester.longPress(find.text('Bus'));
      await tester.pumpAndSettle();
      expect(find.text('1 sélectionnée'), findsOneWidget);
      await tap(find.byType(Checkbox).last);
      expect(find.text('3 sélectionnées'), findsOneWidget);
      await tap(find.text('Goûter'));
      await tap(find.text('Rama'));
      expect(find.text('2 sélectionnées'), findsOneWidget);
      await tap(find.byTooltip('Supprimer'));
      expect(find.text('Supprimer 2 opérations ?'), findsOneWidget);
      expect(
        find.text(
          '1 dépense et 1 recette disparaîtront de la comptabilité de la section.',
        ),
        findsOneWidget,
      );
      await tap(find.widgetWithText(FilledButton, 'Supprimer'));
      expect(server.bodiesOf('POST /api/compta/sections/1/entries/delete'), [
        {
          'entryIds': [11, 12],
        },
      ]);
      expect(find.text('Bus'), findsNothing);
      expect(find.text('1 opération'), findsOneWidget);
    },
  );

  testWidgets(
    'the back button ends a selection before it leaves the activity; a refused deletion keeps it and says why',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [entry(9, 'expense', '2026-11-04', 4000, 'Bus')],
        more: {
          'POST /api/compta/sections/1/entries/delete': (_) =>
              (409, {'error': 'activity_closed'}),
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Sélectionner'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tout sélectionner'));
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Aucune autre activité ouverte où déplacer'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Cette activité est clôturée'),
        findsOneWidget,
      );
      expect(find.text('1 sélectionnée'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('1 sélectionnée'), findsNothing);
      expect(find.text('Camp'), findsOneWidget);
    },
  );

  testWidgets(
    'neither an animateur nor the treasurer of a closed activity selects its entries',
    (tester) async {
      for (final (canWrite, closedIn) in [
        (false, <int>[]),
        (true, [1]),
      ]) {
        final server = books(
          canWrite: canWrite,
          entries: () => [entry(9, 'expense', '2026-11-04', 4000, 'Bus')],
          activities: [
            activity(5, 1, 'Camp', [1], closedIn: closedIn),
          ],
        );
        await openCamp(tester, server, baloo);
        expect(find.text('Sélectionner'), findsNothing);
        await tester.longPress(find.text('Bus'));
        await tester.pumpAndSettle();
        expect(find.byType(Checkbox), findsNothing);
      }
    },
  );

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
      await openCamp(tester, server, baloo);
      expect(find.text('−42,50 €'), findsOneWidget);
      // The income and its one category.
      expect(find.text('120,00 €'), findsNWidgets(2));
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
    'a treasurer whose section has no activity that year enters no expense, but adds an activity',
    (tester) async {
      final server = books(canWrite: true, entries: () => [], activities: []);
      await openTab(tester, server, baloo, 'Activités');
      expect(find.text('Aucune activité'), findsOneWidget);
      expect(find.text('Ajouter une activité à Meute'), findsOneWidget);
      expect(find.text('Dépense'), findsNothing);
    },
  );

  testWidgets(
    'on a phone, the expense’s description being typed stays above the keyboard',
    (tester) async {
      final dpr = tester.view.devicePixelRatio;
      tester.view.physicalSize = Size(400 * dpr, 800 * dpr);
      addTearDown(tester.view.resetPhysicalSize);
      final server = books(canWrite: true, entries: () => []);
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Dépense'));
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
    'a treasurer charges a new income to each member of the section ticked, nobody to start with, filtered by role, each due by them, all on one line that opens on each',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: accounts,
        members: [
          for (final (id, name, leader) in [
            (2, 'Baloo Ours', true),
            (1, 'Mowgli Jungle', false),
            (3, 'Shanti Village', false),
          ])
            {'id': id, 'name': name, 'sectionName': 'Meute', 'leader': leader},
        ],
        more: {
          'POST /api/compta/sections/1/member-incomes': (body) {
            entries = [
              for (final (i, name) in ['Mowgli Jungle', 'Baloo Ours'].indexed)
                {
                  'id': 9 + i,
                  'sectionId': 1,
                  'kind': 'income',
                  'receipts': 0,
                  ...body,
                  'counterpartyName': name,
                  'batchId': 9,
                }..remove('personIds'),
            ];
            return (201, {'entries': entries});
          },
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Recette'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '35');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Acompte camp',
      );
      await tester.pump();
      expect(find.text('Aucun débiteur'), findsNothing);
      await tester.ensureVisible(find.text('Un débiteur'));
      await tester.tap(find.text('Un débiteur'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun débiteur'), findsOneWidget);

      await tester.tap(find.text('Des membres'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun débiteur'), findsNothing);
      expect(
        find.widgetWithText(TextField, 'Montant par membre'),
        findsOneWidget,
      );
      expect(find.text('Reçue sur'), findsNothing);
      expect(find.text('Paiement reçu sur'), findsNothing);
      expect(find.text('0 sur 3'), findsOneWidget, reason: 'nobody ticked');
      expect(find.text('Toutes les sections'), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Enregistrer');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await tapText(tester, 'Animés');
      expect(find.text('Baloo Ours'), findsNothing);
      await tapText(tester, 'Meute');
      expect(find.text('2 sur 2'), findsOneWidget);
      expect(
        find.text('2 recettes de 35,00 € · 70,00 € en tout'),
        findsOneWidget,
      );
      await tapText(tester, 'Shanti Village');
      expect(find.text('1 sur 2'), findsOneWidget);

      await tapText(tester, 'Animateurs');
      expect(find.text('Mowgli Jungle'), findsNothing);
      expect(
        find.text(
          '1 recette de 35,00 € · 35,00 € en tout, dont 1 hors du filtre',
        ),
        findsOneWidget,
      );
      await tapText(tester, 'Baloo Ours');
      await tapText(tester, 'Tous');
      expect(find.text('2 sur 3'), findsOneWidget);

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/member-incomes'), [
        {
          'date': today,
          'amount': 3500,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 3500},
          ],
          'description': 'Acompte camp',
          'counterpartyId': null,
          'repaidOn': null,
          'bankAccountId': 8,
          'personIds': [1, 2],
        },
      ]);
      expect(find.text('Acompte camp'), findsOneWidget);
      expect(find.textContaining('2 membres · 2 non payées'), findsOneWidget);
      expect(find.text('+70,00 €'), findsOneWidget);
      expect(find.text('Mowgli Jungle'), findsNothing);

      await tester.tap(find.text('Acompte camp'));
      await tester.pumpAndSettle();
      expect(find.text('Baloo Ours'), findsOneWidget);
      expect(find.text('Mowgli Jungle'), findsOneWidget);
      expect(find.text('non payée'), findsNWidgets(2));
      expect(find.text('+35,00 €'), findsNWidgets(2));
      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la recette'), findsOneWidget);
    },
  );

  testWidgets(
    'the dues generated at once are on one line named after the year, which opens on what each member’s amount is for',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [
          for (final (i, (name, amount, description)) in const [
            (
              'Baloo Ours',
              5000,
              'Cotisation 2026-2027 - Baloo Ours (Animateur)',
            ),
            ('Akela Loup', 11000, 'Cotisation 2026-2027 - Akela Loup (2)'),
            (
              'Mowgli Jungle',
              12000,
              'Cotisation 2026-2027 - Mowgli Jungle (1)',
            ),
            // Generated before the label named the member.
            ('Rama Loup', 5000, 'Cotisation 2026-2027 : animateur'),
          ].indexed)
            {
              'id': 9 + i,
              'sectionId': 1,
              'kind': 'income',
              'receipts': 0,
              'date': today,
              'amount': amount,
              'activityId': 5,
              'categories': [
                {'categoryId': null, 'amount': amount},
              ],
              'description': description,
              'counterpartyId': 20 + i,
              'counterpartyName': name,
              'repaidOn': null,
              'bankAccountId': null,
              'batchId': 9,
            },
        ],
      );
      await openCamp(tester, server, baloo);
      expect(find.textContaining('(Animateur)'), findsNothing);
      await tester.tap(find.text('Cotisation 2026-2027'));
      await tester.pumpAndSettle();

      String under(String name) => tester
          .widgetList<Text>(
            find.descendant(
              of: find.widgetWithText(ListTile, name),
              matching: find.byType(Text),
            ),
          )
          .map((t) => t.data!)
          .elementAt(1);
      expect(under('Akela Loup'), '(2) · non payée');
      expect(under('Baloo Ours'), '(Animateur) · non payée');
      expect(under('Mowgli Jungle'), '(1) · non payée');
      expect(under('Rama Loup'), 'animateur · non payée');
    },
  );

  testWidgets(
    'an income may have a debtor, chosen among the unit’s debtors and not its creditors, who owes it the section and says when they paid it, and on which account only once they have',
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
              {
                'id': 9,
                'sectionId': 1,
                'receipts': 0,
                ...body,
                'counterpartyName': 'Mowgli',
              },
            ];
            return (201, entries.first);
          },
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Recette'));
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
      expect(find.text('Pas encore payée'), findsOneWidget);
      expect(find.text('Reçue sur'), findsNothing);
      expect(find.text('Paiement reçu sur'), findsNothing);
      await tester.ensureVisible(find.text('Pas encore payée'));
      await tester.tap(find.text('Pas encore payée'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Paiement reçu sur'), findsOneWidget);
      await tester.tap(find.byTooltip('Pas encore payée'));
      await tester.pumpAndSettle();
      expect(find.text('Paiement reçu sur'), findsNothing);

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
      expect(find.textContaining('Due par Mowgli · non payée'), findsOneWidget);
    },
  );

  testWidgets(
    'the section’s animateurs are its creditors without being added: choosing one adds them to the unit’s list, their name and e-mail address taken from Desk',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        counterparties: [
          {
            'id': null,
            'kind': 'expense',
            'personId': 3,
            'name': 'Raksha Louve',
            'email': 'raksha@example.be',
            'iban': null,
          },
          {
            'id': null,
            'kind': 'income',
            'personId': 1,
            'name': 'Mowgli Jungle',
            'email': null,
            'iban': null,
          },
        ],
        more: {
          'POST /api/compta/counterparties': (body) =>
              (201, {'id': 4, ...body}),
          'POST /api/compta/sections/1/entries': (body) =>
              (201, {'id': 9, 'sectionId': 1, 'receipts': 0, ...body}),
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Dépense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '12');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Bricolage',
      );
      await tester.ensureVisible(find.text('Payée par la section'));
      expect(find.text('Raksha Louve'), findsNothing);
      await tester.tap(find.text('Payée par la section'));
      await tester.pumpAndSettle();
      expect(find.text('Mowgli Jungle'), findsNothing);
      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/counterparties'), [
        {
          'kind': 'expense',
          'personId': 3,
          'name': 'Raksha Louve',
          'email': 'raksha@example.be',
          'iban': null,
        },
      ]);
      expect(find.text('Raksha Louve'), findsOneWidget);
      expect(find.text('Payée depuis'), findsNothing);

      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      expect(find.text('Raksha Louve'), findsNWidgets(2), reason: 'once');
      await tester.tap(find.text('Raksha Louve').last);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/counterparties'), hasLength(1));

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final sent = server.bodiesOf('POST /api/compta/sections/1/entries');
      expect(sent.single['counterpartyId'], 4);
    },
  );

  for (final branch in ['route', 'iama']) {
    testWidgets(
      'the Route’s members, all held for animateurs, are charged together under its name, without a filter by role (branch $branch)',
      (tester) async {
        final server = books(
          canWrite: true,
          entries: () => [],
          more: {
            'GET /api/compta/sections/1/years/1/entries': (_) => (
              200,
              {
                ...page(
                  canWrite: true,
                  members: [
                    for (final (id, name, leader) in [
                      (1, 'Chil Milan', true),
                      (2, 'Ikki Milan', true),
                    ])
                      {
                        'id': id,
                        'name': name,
                        'sectionName': 'Clan',
                        'leader': leader,
                      },
                  ],
                ),
                'section': comptaSection(1, 'Clan', branch),
              },
            ),
          },
        );
        await openCamp(tester, server, baloo);
        await tester.tap(find.text('Recette'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Des membres'));
        await tester.tap(find.text('Des membres'));
        await tester.pumpAndSettle();
        expect(find.text('0 sur 2'), findsOneWidget);
        expect(find.text('Animateurs'), findsNothing);
        expect(find.text('Animés'), findsNothing);
        expect(find.text('Chil Milan'), findsOneWidget);
        expect(find.text('Ikki Milan'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'a treasurer charges an income to members of several sections, that of the books open shown first even to one of the unit staff, filtered by section and by role, whoever is ticked in two sections owing one',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        members: [
          for (final (id, name, section, leader) in [
            (1, 'Mowgli Jungle', 'Meute', false),
            (2, 'Baloo Ours', 'Meute', true),
            (5, 'Kaa Python', 'Troupe', true),
            (2, 'Baloo Ours', 'Staff d’unité', true),
            (6, 'Bagheera Panthère', 'Staff d’unité', true),
          ])
            {'id': id, 'name': name, 'sectionName': section, 'leader': leader},
        ],
        more: {
          'POST /api/compta/sections/1/member-incomes': (body) =>
              (201, {'entries': []}),
        },
      );
      await openCamp(tester, server, hathi);
      await tester.tap(find.text('Recette'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '40');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Cotisation',
      );
      await tapText(tester, 'Des membres');
      expect(find.text('0 sur 2'), findsOneWidget);
      expect(find.text('Mowgli Jungle'), findsOneWidget);
      expect(find.text('Bagheera Panthère'), findsNothing);
      await tapText(tester, 'Baloo Ours');
      await tapText(tester, 'Mowgli Jungle');

      Future<void> filter(String from, String to) async {
        final section = find.widgetWithText(
          DropdownButtonFormField<String>,
          from,
        );
        await tester.ensureVisible(section);
        await tester.tap(section);
        await tester.pumpAndSettle();
        await tester.tap(find.text(to).last);
        await tester.pumpAndSettle();
      }

      await filter('Meute', 'Staff d’unité');
      expect(find.text('1 sur 2'), findsOneWidget);
      expect(find.text('Mowgli Jungle'), findsNothing);
      await tapText(tester, 'Animés');
      expect(find.text('Aucun membre ne correspond.'), findsOneWidget);
      await tapText(tester, 'Tous');

      await filter('Staff d’unité', 'Toutes les sections');
      expect(find.text('2 sur 2'), findsOneWidget);
      expect(find.text('1 sur 2'), findsOneWidget);
      expect(find.text('0 sur 1'), findsOneWidget);
      expect(
        find.text('2 recettes de 40,00 € · 80,00 € en tout'),
        findsOneWidget,
      );

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        server
            .bodiesOf('POST /api/compta/sections/1/member-incomes')
            .single['personIds'],
        [2, 1],
      );
    },
  );

  testWidgets(
    'an animateur reads their section’s cash and bank accounts under « Banque », each with what it holds, its IBAN spaced, without changing them',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) => (
          200,
          page(
            bankAccounts: accounts,
            balances: [
              {'bankAccountId': null, 'amount': -650},
              {'bankAccountId': 7, 'amount': 123000},
              {'bankAccountId': 8, 'amount': 0},
            ],
          ),
        ),
      });
      await openTab(tester, server, baloo, 'Banque');
      expect(find.textContaining('Soldes au 14/12/2026'), findsOneWidget);
      expect(find.text('Caisse'), findsOneWidget);
      expect(find.text(euros(-650)), findsOneWidget);
      expect(find.text(euros(123000)), findsOneWidget);
      expect(find.text(euros(0)), findsOneWidget);
      expect(find.text('Compte courant'), findsOneWidget);
      expect(find.text('BE68 5390 0754 7034'), findsOneWidget);
      expect(find.text('Compte camp (par défaut)'), findsOneWidget);
      expect(find.text('Titulaire : Meute Fleur Rouge'), findsOneWidget);
      expect(find.textContaining('Ajouter un compte'), findsNothing);
      expect(find.byTooltip('Modifier Compte courant'), findsNothing);
      expect(find.byTooltip('Choisir Compte courant par défaut'), findsNothing);
    },
  );

  testWidgets(
    'a unit staff treasurer adds a section’s bank account under « Banque », with its holder, is told when its IBAN is wrong, then edits it, what it held at first included, and deletes it',
    (tester) async {
      var accounts = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(unitTreasurer: true, bankAccounts: accounts)),
        'POST /api/compta/sections/1/bank-accounts': (body) {
          if (body['iban'] == 'BE00 1234') {
            return (400, {'error': 'invalid', 'field': 'iban'});
          }
          accounts = [
            {
              'id': 7,
              'name': body['name'],
              'holder': body['holder'],
              'iban': 'BE68539007547034',
              'openingBalance': body['openingBalance'],
            },
          ];
          return (201, accounts.first);
        },
        'PATCH /api/compta/bank-accounts/7': (body) {
          accounts = [
            {
              'id': 7,
              'name': body['name'],
              'holder': body['holder'],
              'iban': 'BE68539007547034',
              'openingBalance': body['openingBalance'],
            },
          ];
          return (200, accounts.first);
        },
        'DELETE /api/compta/bank-accounts/7': (_) {
          accounts = [];
          return (200, {'ok': true});
        },
      });
      await openTab(tester, server, hathi, 'Banque');
      expect(find.text('Aucun compte bancaire enregistré.'), findsOneWidget);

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
      final save = find.widgetWithText(FilledButton, 'Enregistrer');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(
        find.widgetWithText(TextField, 'Titulaire'),
        'Unité scoute 99e',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Cet IBAN n’est pas valable : vérifie-le.'),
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
        {
          'name': 'Compte courant',
          'holder': 'Unité scoute 99e',
          'iban': 'be68 5390 0754 7034',
          'openingBalance': 0,
        },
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
      await tester.enterText(
        find.widgetWithText(TextField, 'Solde initial'),
        '1 250,5',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/bank-accounts/7'), [
        {
          'name': 'Compte de la meute',
          'holder': 'Unité scoute 99e',
          'iban': 'BE68 5390 0754 7034',
          'openingBalance': 125050,
        },
      ]);
      expect(find.text('Compte de la meute'), findsOneWidget);
      expect(find.text('Solde initial : ${euros(125050)}'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Compte de la meute'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('DELETE /api/compta/bank-accounts/7'),
        hasLength(1),
      );
      expect(find.text('Aucun compte bancaire enregistré.'), findsOneWidget);
    },
  );

  testWidgets(
    'a unit staff treasurer sets what a section’s cash held at first, below zero too; the section’s treasurer cannot',
    (tester) async {
      var opening = 0;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(unitTreasurer: true, cashOpeningBalance: opening)),
        'PATCH /api/compta/sections/1/cash': (body) {
          opening = body['openingBalance'] as int;
          return (200, body);
        },
      });
      await openTab(tester, server, hathi, 'Banque');
      await tester.tap(
        find.byTooltip('Modifier le solde initial de la caisse'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Solde initial'),
        'douze',
      );
      await tester.pump();
      expect(
        find.text('Un montant, précédé de « - » s’il est négatif'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Solde initial'),
        '-12,5',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/sections/1/cash'), [
        {'openingBalance': -1250},
      ]);
      expect(
        find.text('Espèces · solde initial : ${euros(-1250)}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a section’s treasurer cannot change what its cash or accounts held at first',
    (tester) async {
      await openTab(
        tester,
        books(canWrite: true, entries: () => [], bankAccounts: accounts),
        baloo,
        'Banque',
      );
      expect(
        find.byTooltip('Modifier le solde initial de la caisse'),
        findsNothing,
      );
      expect(find.byTooltip('Modifier Compte courant'), findsNothing);
    },
  );

  testWidgets(
    'a unit staff treasurer chooses a section’s default bank account, which every reader sees',
    (tester) async {
      var defaultId = 7;
      Map<String, dynamic> account(int id, String name, String iban) => {
        'id': id,
        'name': name,
        'iban': iban,
        'isDefault': id == defaultId,
        'openingBalance': 0,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta/sections/1/years/1/entries': (_) => (
          200,
          page(
            unitTreasurer: true,
            bankAccounts: [
              account(8, 'Compte camp', 'BE62510007547061'),
              account(7, 'Compte courant', 'BE68539007547034'),
            ],
          ),
        ),
        'POST /api/compta/bank-accounts/8/default': (_) {
          defaultId = 8;
          return (200, {'ok': true});
        },
      });
      await openTab(tester, server, hathi, 'Banque');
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

  testWidgets(
    'a section’s page opens on its activities, each with its income, expenses and balance, and an activity on its own expenses and income',
    (tester) async {
      final server = books(
        canWrite: false,
        activities: [
          activity(5, 1, 'Camp', [1]),
          activity(6, 1, 'Hike d’hiver', [1]),
          activity(7, 1, 'Souper d’unité', [1, 3], common: true),
        ],
        entries: () => [
          entry(12, 'expense', '2026-12-12', 40000, 'Acompte terrain'),
          entry(11, 'income', '2026-12-05', 77000, 'Acomptes de camp'),
          entry(
            10,
            'expense',
            '2026-12-01',
            12850,
            'Location de la salle',
            activityId: 6,
          ),
        ],
      );
      await pumpApp(tester, server, user: baloo, location: '/compta');
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.text('770,00 €'), findsOneWidget);
      expect(find.text('528,50 €'), findsOneWidget);
      expect(find.text('241,50 €'), findsOneWidget);
      expect(find.text('3 activités'), findsOneWidget);
      expect(find.text('+770,00 € · −400,00 €'), findsOneWidget);
      expect(find.text('370,00 €'), findsOneWidget);
      expect(find.text('+0,00 € · −128,50 €'), findsOneWidget);
      expect(find.text('−128,50 €'), findsOneWidget);
      expect(find.text('+0,00 € · −0,00 €'), findsOneWidget);
      expect(find.text('Acompte terrain'), findsNothing);

      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · 2026-2027'), findsOneWidget);
      for (final f in ['770,00 €', '400,00 €', '370,00 €']) {
        expect(
          find.descendant(
            of: find.byType(BalanceFigures),
            matching: find.text(f),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('2 opérations'), findsOneWidget);
      expect(find.text('Acompte terrain'), findsOneWidget);
      expect(find.text('12/12/2026 · Autre\nPayée en espèces'), findsOneWidget);
      expect(find.text('Acomptes de camp'), findsOneWidget);
      expect(find.text('Location de la salle'), findsNothing);
      expect(find.text('Dépense'), findsNothing);
      expect(find.byTooltip('Modifier Camp'), findsNothing);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('3 activités'), findsOneWidget);
    },
  );

  testWidgets(
    'an activity with income its debtors still owe or expenses still to repay its creditors gives its actual balance beside the one expected once all are settled',
    (tester) async {
      final mowgli = {'id': 6, 'name': 'Mowgli'};
      final server = books(
        canWrite: false,
        entries: () => [
          entry(
            14,
            'income',
            '2026-12-05',
            77000,
            'Camp de Mowgli',
            creditor: mowgli,
          ),
          entry(13, 'income', '2026-12-04', 10000, 'Cotisation'),
          entry(
            12,
            'expense',
            '2026-12-03',
            40000,
            'Acompte terrain',
            creditor: raksha,
          ),
          entry(
            11,
            'expense',
            '2026-12-02',
            5000,
            'Bricolage',
            creditor: raksha,
            repaidOn: '2026-12-10',
          ),
        ],
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      expect(
        find.text(
          '+${euros(87000)} · −${euros(45000)}\nBilan actuel : ${euros(5000)}, espéré : ${euros(42000)}',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      for (final (label, amount) in [
        ('Bilan espéré', euros(42000)),
        ('À recevoir', euros(77000)),
        ('Non payé', euros(40000)),
        ('Bilan actuel', euros(5000)),
      ]) {
        expect(
          find.descendant(
            of: find
                .ancestor(of: find.text(label), matching: find.byType(Column))
                .first,
            matching: find.text(amount),
          ),
          findsOneWidget,
          reason: label,
        );
      }
    },
  );

  testWidgets(
    'under « Tiers », each person is listed once whether they owe the section, are owed or both, the most outstanding first; a search finds them, and they open on their own income and expenses',
    (tester) async {
      final mowgli = {'id': 6, 'name': 'Mowgli'};
      final mowgliOwed = {'id': 8, 'partyId': 6, 'name': 'Mowgli'};
      final kaa = {'id': 9, 'name': 'Kaa'};
      final server = books(
        canWrite: false,
        entries: () => [
          entry(
            16,
            'expense',
            '2026-12-07',
            10000,
            'Bois du feu de camp',
            creditor: mowgliOwed,
          ),
          entry(
            15,
            'income',
            '2026-12-06',
            77000,
            'Camp de Mowgli',
            creditor: mowgli,
          ),
          entry(
            14,
            'income',
            '2026-12-05',
            3000,
            'Cotisation de Mowgli',
            creditor: mowgli,
            repaidOn: '2026-12-08',
          ),
          entry(
            13,
            'expense',
            '2026-12-04',
            2000,
            'Timbres',
            creditor: kaa,
            repaidOn: '2026-12-09',
          ),
          entry(
            12,
            'expense',
            '2026-12-03',
            40000,
            'Acompte terrain',
            creditor: raksha,
          ),
          entry(
            11,
            'expense',
            '2026-12-02',
            5000,
            'Bricolage',
            creditor: raksha,
            repaidOn: '2026-12-10',
          ),
          entry(10, 'expense', '2026-12-01', 1250, 'Courses'),
        ],
      );
      await openTab(tester, server, baloo, 'Tiers');
      for (final (label, amount) in [
        ('À recevoir', 77000),
        ('Non payé', 50000),
      ]) {
        expect(
          find.descendant(
            of: find
                .ancestor(of: find.text(label), matching: find.byType(Column))
                .first,
            matching: find.text(euros(amount)),
          ),
          findsOneWidget,
          reason: label,
        );
      }
      expect(find.text('Mowgli'), findsOneWidget);
      expect(
        find.text(
          '2 recettes · ${euros(3000)} reçus sur ${euros(80000)}\n1 dépense · ${euros(0)} payés sur ${euros(10000)}',
        ),
        findsOneWidget,
      );
      expect(find.text(euros(67000)), findsOneWidget);
      expect(
        find.text('2 dépenses · ${euros(5000)} payés sur ${euros(45000)}'),
        findsOneWidget,
      );
      expect(find.text(euros(-40000)), findsOneWidget);
      expect(
        find.text('1 dépense · ${euros(2000)} payés sur ${euros(2000)}'),
        findsOneWidget,
      );
      expect(find.text('Réglé'), findsOneWidget);
      final tops = [
        for (final name in ['Mowgli', 'Raksha', 'Kaa'])
          tester.getTopLeft(find.text(name)).dy,
      ];
      expect(tops, orderedEquals([...tops]..sort()), reason: 'the most first');
      expect(
        find.byTooltip('Envoyer un récapitulatif'),
        findsNothing,
        reason: 'for its treasurers only',
      );

      await tester.enterText(find.byType(TextField), 'raks');
      await tester.pumpAndSettle();
      expect(find.text('Raksha'), findsOneWidget);
      expect(find.text('Mowgli'), findsNothing);
      expect(find.text('Kaa'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Bagheera');
      await tester.pumpAndSettle();
      expect(
        find.text('Aucun tiers ne correspond à cette recherche.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(TextField), 'mowgli');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Mowgli'));
      await tester.pumpAndSettle();
      expect(
        find.text('Débiteur et créditeur · Meute · 2026-2027'),
        findsOneWidget,
      );
      for (final (label, amount) in [
        ('Dû', 80000),
        ('Reçu', 3000),
        ('Reste dû', 77000),
        ('Avancé', 10000),
        ('Remboursé', 0),
        ('Reste à rembourser', 10000),
      ]) {
        expect(
          find.descendant(
            of: find
                .ancestor(of: find.text(label), matching: find.byType(Column))
                .first,
            matching: find.text(euros(amount)),
          ),
          findsOneWidget,
          reason: label,
        );
      }
      expect(find.text('3 opérations'), findsOneWidget);
      expect(find.text('Camp de Mowgli'), findsOneWidget);
      expect(find.text('Cotisation de Mowgli'), findsOneWidget);
      expect(find.text('Bois du feu de camp'), findsOneWidget);
      expect(find.text('Acompte terrain'), findsNothing);
      expect(find.text('Dans les autres sections'), findsNothing);
      expect(
        server.requests.where((r) => r.route.endsWith('/6/entries')),
        isEmpty,
        reason: 'outside the unit staff, no other section is read',
      );

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Mowgli'), findsOneWidget);
    },
  );

  testWidgets(
    'a search under « Tiers » finds a member by their totem or their louveteau totem, whatever the accents, and shows both beside their name',
    (tester) async {
      final server = books(
        canWrite: false,
        totems: {
          '3': ['Hermine rusée', 'Chil'],
        },
        entries: () => [
          entry(12, 'expense', '2026-12-03', 400, 'Terrain', creditor: raksha),
          entry(
            11,
            'expense',
            '2026-12-02',
            500,
            'Pain',
            creditor: {'id': 9, 'name': 'Boulangerie'},
          ),
        ],
      );
      await openTab(tester, server, baloo, 'Tiers');
      for (final (typed, found) in [
        ('hermine RUSEE', ['Raksha · Hermine rusée · Chil']),
        ('chil raksha', ['Raksha · Hermine rusée · Chil']),
        ('boul', ['Boulangerie']),
        ('akela', <String>[]),
      ]) {
        await tester.enterText(
          find.widgetWithText(TextField, 'Rechercher un tiers'),
          typed,
        );
        await tester.pumpAndSettle();
        expect(
          [
            for (final name in ['Raksha · Hermine rusée · Chil', 'Boulangerie'])
              if (find.text(name).evaluate().isNotEmpty) name,
          ],
          found,
          reason: typed,
        );
      }
    },
  );

  testWidgets(
    'a treasurer finds a creditor, and a member to make one, by their totem or their louveteau totem, shown beside their name',
    (tester) async {
      Map<String, dynamic> member(int id, String name, String? cubTotem) => {
        'id': id,
        'firstName': name,
        'lastName': 'Louve',
        'email': null,
        'totem': null,
        'cubTotem': cubTotem,
        'sections': ['Meute'],
        'leader': true,
        'invited': false,
        'user': null,
      };
      final server = books(
        canWrite: true,
        entries: () => [],
        counterparties: [
          raksha,
          {...raksha, 'id': null, 'personId': 5, 'name': 'Bagheera'},
        ],
        totems: {
          '3': ['Hermine rusée'],
          '5': ['Chil'],
        },
        more: {
          'GET /api/compta/people': (_) => (
            200,
            {
              'people': [member(7, 'Kaa', 'Ikki'), member(8, 'Hathi', null)],
            },
          ),
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Dépense'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Payée par la section'));
      await tester.tap(find.text('Payée par la section'));
      await tester.pumpAndSettle();
      final search = find.widgetWithText(TextField, 'Rechercher');
      await tester.enterText(search, 'rusee');
      await tester.pumpAndSettle();
      expect(find.text('Raksha · Hermine rusée'), findsOneWidget);
      expect(find.text('Bagheera · Chil'), findsNothing);
      await tester.enterText(search, 'chil');
      await tester.pumpAndSettle();
      expect(find.text('Raksha · Hermine rusée'), findsNothing);
      expect(find.text('Bagheera · Chil'), findsOneWidget);

      await tester.tap(find.text('Nouveau créditeur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choisir un membre').last);
      await tester.pumpAndSettle();
      await tester.enterText(search.last, 'ikki');
      await tester.pumpAndSettle();
      expect(find.text('Kaa Louve · Ikki'), findsOneWidget);
      expect(find.text('Hathi Louve'), findsNothing);
    },
  );

  testWidgets(
    'the page of someone listed by another of their counterparties is theirs all the same',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [
          entry(
            12,
            'expense',
            '2026-12-03',
            40000,
            'Acompte terrain',
            creditor: {'id': 7, 'partyId': 4, 'name': 'Raksha'},
          ),
        ],
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1/counterparties/4',
      );
      expect(find.text('Créditeur · Meute · 2026-2027'), findsOneWidget);
      expect(find.text('Acompte terrain'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff sees on someone’s page their income and expenses of the other sections too, which open on that section’s page',
    (tester) async {
      final mowgli = {'id': 6, 'name': 'Mowgli'};
      final cotisation = entry(
        20,
        'income',
        '2026-10-01',
        4000,
        'Cotisation',
        creditor: mowgli,
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(unitStaff: true, entries: [cotisation])),
        'GET /api/compta/years/1/counterparties/6/entries': (_) => (
          200,
          {
            'entries': [
              {
                ...entry(
                  31,
                  'expense',
                  '2026-11-03',
                  2500,
                  'Bois',
                  creditor: {'id': 8, 'partyId': 6, 'name': 'Mowgli'},
                ),
                'sectionId': 2,
                'sectionName': 'Troupe',
                'activityName': 'Hike',
              },
              {
                ...entry(
                  30,
                  'income',
                  '2026-10-20',
                  12000,
                  'Hike',
                  creditor: mowgli,
                ),
                'sectionId': 2,
                'sectionName': 'Troupe',
                'activityName': 'Hike',
              },
              {...cotisation, 'sectionName': 'Meute', 'activityName': 'Camp'},
            ],
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: hathi,
        location: '/compta/sections/1/years/1/counterparties/6',
      );
      expect(find.text('Dans les autres sections'), findsOneWidget);
      expect(find.text('Cotisation'), findsOneWidget, reason: 'once');
      expect(
        find.text('03/11/2026 · Hike · Troupe\nAvancée, à rembourser'),
        findsOneWidget,
      );
      expect(
        find.text('20/10/2026 · Hike · Troupe\nDue, pas encore reçue'),
        findsOneWidget,
      );
      for (final (label, amount) in [
        ('À recevoir', 12000),
        ('Non payé', 2500),
      ]) {
        expect(
          find.descendant(
            of: find
                .ancestor(of: find.text(label), matching: find.byType(Column))
                .first,
            matching: find.text(euros(amount)),
          ),
          findsOneWidget,
          reason: label,
        );
      }

      await tester.scrollUntilVisible(find.text('Bois'), 200);
      await tester.tap(find.text('Bois'));
      await tester.pumpAndSettle();
      expect(
        server.requests.map((r) => r.route),
        contains('GET /api/compta/sections/2/years/1/entries'),
      );
    },
  );

  testWidgets(
    'a section with no debtor nor creditor of the year says so under « Tiers », with nothing to search',
    (tester) async {
      await openTab(
        tester,
        books(canWrite: false, entries: () => []),
        baloo,
        'Tiers',
      );
      expect(
        find.text('Aucune recette due ni dépense due à un tiers en 2026-2027.'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
    },
  );

  testWidgets(
    'a treasurer enters an expense from an activity’s page, the activity’s from the start',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        activities: [
          activity(5, 1, 'Camp', [1]),
          activity(6, 1, 'Hike d’hiver', [1]),
        ],
        entries: () => entries,
        more: {
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              {'id': 9, 'sectionId': 1, 'receipts': 0, ...body},
            ];
            return (201, entries.first);
          },
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1/activities/6',
      );
      expect(find.text('Hike d’hiver'), findsOneWidget);
      expect(find.text('Aucune dépense ni recette'), findsOneWidget);

      await tester.tap(find.text('Dépense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '20');
      await tester.enterText(
        find.widgetWithText(TextField, 'Description'),
        'Tickets de train',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        server
            .bodiesOf('POST /api/compta/sections/1/entries')
            .single['activityId'],
        6,
      );
      expect(find.text('1 opération'), findsOneWidget);
      expect(find.text('Tickets de train'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Meute · 2026-2027'), findsOneWidget);
      expect(find.text('+0,00 € · −20,00 €'), findsOneWidget);
    },
  );

  testWidgets(
    'a section’s treasurer adds an activity of the year under « Activités », and renames it and deletes it on its page',
    (tester) async {
      var activities = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true, activities: activities)),
        'POST /api/compta/sections/1/activities': (body) {
          activities = [
            activity(5, body['yearId'] as int, body['name'] as String, [
              1,
            ], canEdit: true),
          ];
          return (201, activities.first);
        },
        'DELETE /api/compta/activities/5': (_) {
          activities = [];
          return (200, {'ok': true});
        },
        'PATCH /api/compta/activities/5': (body) {
          activities = [
            activity(5, 1, body['name'] as String, [1], canEdit: true),
          ];
          return (200, activities.first);
        },
      });
      await openTab(tester, server, baloo, 'Activités');
      expect(find.text('Aucune activité'), findsOneWidget);
      expect(find.text('Dépense'), findsNothing);

      await tester.tap(find.text('Ajouter une activité à Meute'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle activité de Meute'), findsOneWidget);
      expect(find.text('Année scoute 2026-2027'), findsOneWidget);
      expect(find.text('Sections'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Nom'), ' Camp ');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/activities'), [
        {'yearId': 1, 'name': 'Camp'},
      ]);
      expect(find.text('1 activité'), findsOneWidget);

      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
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

      await tester.tap(find.byTooltip('Supprimer Grand camp'));
      await tester.pumpAndSettle();
      expect(
        find.text('Elle disparaîtra de la comptabilité de la section Meute.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('DELETE /api/compta/activities/5'), hasLength(1));
      expect(find.text('Meute · 2026-2027'), findsOneWidget);
      expect(find.text('Aucune activité'), findsOneWidget);
    },
  );

  testWidgets(
    'a section’s treasurer closes an activity on its page, once confirmed: it takes no more expense or income and is read as closed among the section’s activities, until they reopen it',
    (tester) async {
      var closed = false;
      Map<String, dynamic> camp() =>
          activity(5, 1, 'Camp', [1], closedIn: [if (closed) 1]);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true, activities: [camp()])),
        'PATCH /api/compta/sections/1/activities/5/closed': (body) {
          closed = body['closed'] as bool;
          return (200, camp());
        },
      });
      await openTab(tester, server, baloo, 'Activités');
      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      expect(find.text('Dépense'), findsOneWidget);

      await tester.tap(find.text('Clôturer l’activité'));
      await tester.pumpAndSettle();
      expect(find.text('Clôturer l’activité Camp ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Clôturer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('PATCH /api/compta/sections/1/activities/5/closed'),
        [
          {'closed': true},
        ],
      );
      expect(find.text('Activité clôturée'), findsOneWidget);
      expect(find.text('Dépense'), findsNothing);
      expect(find.text('Clôturer l’activité'), findsNothing);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(
        find.text('Clôturée\n+${euros(0)} · −${euros(0)}'),
        findsOneWidget,
      );
      expect(find.text('Dépense'), findsNothing);

      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rouvrir'));
      await tester.pumpAndSettle();
      expect(
        server
            .bodiesOf('PATCH /api/compta/sections/1/activities/5/closed')
            .last,
        {'closed': false},
      );
      expect(find.text('Activité clôturée'), findsNothing);
      expect(find.text('Dépense'), findsOneWidget);
    },
  );

  testWidgets(
    'a section’s treasurer closes a common activity in their section only, being told the other sections’ stay open',
    (tester) async {
      final server = books(
        canWrite: true,
        activities: [
          activity(6, 1, 'Souper d’unité', [1, 2], common: true),
        ],
        entries: () => [],
        more: {
          'PATCH /api/compta/sections/1/activities/6/closed': (_) =>
              (200, activity(6, 1, 'Souper d’unité', [1, 2], common: true)),
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1/activities/6',
      );
      await tester.tap(find.text('Clôturer l’activité'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(
          'Les autres sections de cette activité commune ne sont pas concernées.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Clôturer'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('PATCH /api/compta/sections/1/activities/6/closed'),
        [
          {'closed': true},
        ],
      );
    },
  );

  testWidgets(
    'an income of a closed activity is paid, not repaid: on its line, in its form, and where it waits for a connection',
    (tester) async {
      final server = books(
        canWrite: true,
        activities: [
          activity(5, 1, 'Camp', [1], closedIn: [1]),
        ],
        entries: () => [
          entry(
            9,
            'income',
            '2026-10-03',
            4000,
            'Acompte camp',
            creditor: {'id': 6, 'name': 'Mowgli'},
          ),
        ],
        bankAccounts: accounts,
      );
      await openCamp(tester, server, baloo);
      expect(find.textContaining('Due par Mowgli · non payée'), findsOneWidget);
      server.offline = true;
      await tester.tap(find.text('Acompte camp'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'L’activité Camp est clôturée : seule la date de paiement peut encore changer.',
        ),
        findsOneWidget,
      );
      expect(find.text('Date de paiement'), findsOneWidget);
      await tester.ensureVisible(find.text('Pas encore payée'));
      await tester.tap(find.text('Pas encore payée'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Payée le 10/10/2026'), findsOneWidget);
      expect(find.text('Paiement reçu sur'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Due par Mowgli · payée le 10/10/2026 en espèces'),
        findsOneWidget,
      );
      await tester.tap(find.textContaining('1 saisie en attente'));
      await tester.pumpAndSettle();
      expect(
        find.text('Recette : Acompte camp · paiement du 10/10/2026'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'an expense of a closed activity shows all it says, and its treasurer changes only the day its creditor was repaid, nor deletes it',
    (tester) async {
      var entries = [
        entry(9, 'expense', '2026-10-03', 1250, 'Bricolage', creditor: raksha),
      ];
      final server = books(
        canWrite: true,
        activities: [
          activity(5, 1, 'Camp', [1], closedIn: [1]),
        ],
        entries: () => entries,
        bankAccounts: accounts,
        counterparties: [raksha],
        more: {
          'PATCH /api/compta/entries/9/repaid': (body) {
            entries = [
              entry(
                9,
                'expense',
                '2026-10-03',
                1250,
                'Bricolage',
                creditor: raksha,
                repaidOn: body['repaidOn'] as String?,
              ),
            ];
            return (200, entries.first);
          },
        },
      );
      await openCamp(tester, server, baloo);
      await tester.tap(find.text('Bricolage'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'L’activité Camp est clôturée : seule la date de remboursement peut encore changer.',
        ),
        findsOneWidget,
      );
      for (final field in ['Montant', 'Description']) {
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, field))
              .enabled,
          isFalse,
          reason: field,
        );
      }
      expect(find.text('Répartir sur une autre catégorie'), findsNothing);
      expect(find.byTooltip('Aucun créditeur'), findsNothing);
      expect(find.text('Supprimer la dépense'), findsNothing);

      await tester.ensureVisible(find.text('Pas encore remboursé'));
      await tester.tap(find.text('Pas encore remboursé'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('10'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/entries/9/repaid'), [
        {'repaidOn': '2026-10-10'},
      ]);
      expect(server.bodiesOf('PATCH /api/compta/entries/9'), isEmpty);
      expect(
        find.textContaining(
          'Avancée par Raksha · remboursée le 10/10/2026 en espèces',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('a new expense is entered in an activity not closed only', (
    tester,
  ) async {
    final server = books(
      canWrite: true,
      activities: [
        activity(5, 1, 'Camp', [1], closedIn: [1]),
        activity(6, 1, 'Hike d’hiver', [1]),
      ],
      entries: () => [],
    );
    await openTab(tester, server, baloo, 'Activités');
    await tester.tap(find.text('Dépense'));
    await tester.pumpAndSettle();
    final dialog = find.byType(FormDialog);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Hike d’hiver')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hike d’hiver'), findsWidgets);
    expect(
      find.descendant(of: dialog, matching: find.text('Camp')),
      findsNothing,
    );
  });

  testWidgets(
    'a common activity is read beside the section’s own, with nothing saying it is common, and changed by no one on its page, a unit staff treasurer included',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta/sections/1/years/1/entries': (_) => (
          200,
          page(
            unitTreasurer: true,
            activities: [
              activity(5, 1, 'Camp', [1]),
              activity(
                7,
                1,
                'Souper d’unité',
                [1, 3],
                common: true,
                canEdit: true,
              ),
            ],
          ),
        ),
      });
      await openTab(tester, server, hathi, 'Activités');
      expect(find.text('Camp'), findsOneWidget);
      expect(find.textContaining('Activité commune'), findsNothing);
      expect(find.textContaining('Ajouter une activité'), findsNothing);

      await tester.tap(find.text('Souper d’unité'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Activité commune'), findsNothing);
      expect(find.byTooltip('Modifier Souper d’unité'), findsNothing);
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Modifier Camp'), findsNothing);
    },
  );

  /// The camp's tickets of 80 € and food of 20 € under « Autre », food of 20 €, and its 300 € of
  /// cotisations; the week-end's 50 € of food.
  List<Map<String, dynamic>> campAndWeekEnd() => [
    entry(
      1,
      'expense',
      '2026-10-03',
      10000,
      'Pairi Daiza',
      lines: [
        {'categoryId': 2, 'amount': 8000},
        {'categoryId': null, 'amount': 2000},
      ],
    ),
    entry(
      2,
      'expense',
      '2026-10-04',
      2000,
      'Courses',
      lines: [
        {'categoryId': 1, 'amount': 2000},
      ],
    ),
    entry(
      3,
      'income',
      '2026-10-01',
      30000,
      'Cotisations du camp',
      lines: [
        {'categoryId': 3, 'amount': 30000},
      ],
    ),
    entry(
      4,
      'expense',
      '2026-11-07',
      5000,
      'Courses du week-end',
      activityId: 6,
      lines: [
        {'categoryId': 1, 'amount': 5000},
      ],
    ),
  ];

  final campAndWeekEndActivities = [
    activity(5, 1, 'Camp', [1]),
    activity(6, 1, 'Week-end', [1]),
  ];

  /// The texts of the lines under [heading], top to bottom.
  List<String> shares(WidgetTester tester, String heading) {
    double topOf(Finder f) => tester.getTopLeft(f).dy;
    final top = topOf(find.text(heading));
    final next = [
      for (final h in find.textContaining('par catégorie').evaluate())
        topOf(find.byWidget(h.widget)),
    ].where((dy) => dy > top).fold(double.infinity, min);
    final lines = [
      for (final e
          in find
              .byWidgetPredicate(
                (w) => w is Row && w.textBaseline == TextBaseline.alphabetic,
              )
              .evaluate())
        (
          dy: topOf(find.byWidget(e.widget)),
          text: [
            for (final t
                in find
                    .descendant(
                      of: find.byWidget(e.widget),
                      matching: find.byType(Text),
                    )
                    .evaluate())
              (t.widget as Text).data,
          ].join(' '),
        ),
    ].where((l) => l.dy > top && l.dy < next).toList();
    lines.sort((a, b) => a.dy.compareTo(b.dy));
    return [for (final l in lines) l.text];
  }

  testWidgets(
    'under « Catégories », a section’s expenses of the year are split among their categories, the largest first, and its income apart',
    (tester) async {
      final server = books(
        canWrite: false,
        activities: campAndWeekEndActivities,
        entries: campAndWeekEnd,
      );
      await openTab(tester, server, baloo, 'Catégories');
      expect(shares(tester, 'Dépenses par catégorie'), [
        'Ticket d’entrée 80,00 € 47 %',
        'Nourriture / boissons 70,00 € 41 %',
        'Autre 20,00 € 12 %',
      ]);
      expect(shares(tester, 'Recettes par catégorie'), [
        'Cotisations 300,00 € 100 %',
      ]);
    },
  );

  testWidgets(
    'an activity’s page splits only its own expenses and income among their categories',
    (tester) async {
      final server = books(
        canWrite: false,
        activities: campAndWeekEndActivities,
        entries: campAndWeekEnd,
      );
      await openTab(tester, server, baloo, 'Activités');
      await tester.tap(find.text('Camp'));
      await tester.pumpAndSettle();
      expect(shares(tester, 'Dépenses par catégorie'), [
        'Ticket d’entrée 80,00 € 67 %',
        'Autre 20,00 € 17 %',
        'Nourriture / boissons 20,00 € 17 %',
      ]);
      expect(shares(tester, 'Recettes par catégorie'), [
        'Cotisations 300,00 € 100 %',
      ]);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Week-end'));
      await tester.pumpAndSettle();
      expect(shares(tester, 'Dépenses par catégorie'), [
        'Nourriture / boissons 50,00 € 100 %',
      ]);
      expect(find.text('Recettes par catégorie'), findsNothing);
    },
  );

  testWidgets(
    'a category of a few euros among hundreds reads « < 1 % », not « 0 % »',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [
          entry(
            1,
            'expense',
            '2026-10-03',
            100000,
            'Camp',
            lines: [
              {'categoryId': 1, 'amount': 99600},
              {'categoryId': 2, 'amount': 400},
            ],
          ),
        ],
      );
      await openTab(tester, server, baloo, 'Catégories');
      expect(shares(tester, 'Dépenses par catégorie'), [
        'Nourriture / boissons 996,00 € 100 %',
        'Ticket d’entrée 4,00 € < 1 %',
      ]);
    },
  );

  group('deposits, withdrawals and transfers', () {
    Map<String, dynamic> transfer(
      int id,
      String date,
      int amount,
      int? from,
      int? to, [
      String? description,
    ]) => {
      'id': id,
      'sectionId': 1,
      'date': date,
      'amount': amount,
      'fromAccountId': from,
      'toAccountId': to,
      'description': description,
    };

    testWidgets(
      'a section’s treasurer deposits its cash on its default account beside its activities, the deposit listed among its deposits and withdrawals, the latest first',
      (tester) async {
        var transfers = [transfer(3, '2026-09-20', 5000, 7, null)];
        final server = books(
          canWrite: true,
          entries: () => [],
          bankAccounts: accounts,
          transfers: () => transfers,
          more: {
            'POST /api/compta/sections/1/transfers': (body) {
              transfers = [
                {'id': 4, 'sectionId': 1, ...body, 'date': '2026-11-02'},
                ...transfers,
              ];
              return (201, transfers.first);
            },
          },
        );
        await openTab(tester, server, baloo, 'Activités');
        expect(find.text('Retrait'), findsOneWidget);
        expect(find.textContaining('Compte courant → Caisse'), findsOneWidget);

        await tester.tap(find.byTooltip('Dépôt ou retrait'));
        await tester.pumpAndSettle();
        expect(find.text('Nouveau dépôt'), findsOneWidget);
        expect(
          find.text('Compte camp (BE62 5100 0754 7061)'),
          findsOneWidget,
          reason: 'its default',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Montant'),
          '120',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Description (facultative)'),
          'Cotisations en espèces',
        );
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        final sent = server.bodiesOf('POST /api/compta/sections/1/transfers');
        final date = sent.single['date'] as String;
        expect(
          date.compareTo('2026-09-01') >= 0 && date.compareTo('2027-09-01') < 0,
          isTrue,
          reason: 'a date in the scout year: $date',
        );
        expect({...sent.single}..remove('date'), {
          'amount': 12000,
          'fromAccountId': null,
          'toAccountId': 8,
          'description': 'Cotisations en espèces',
        });

        await tester.binding.setSurfaceSize(const Size(400, 1000));
        await tester.pumpAndSettle();
        final deposit = find.text('Cotisations en espèces');
        expect(
          find.textContaining('Dépôt · Caisse → Compte camp'),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(deposit).dy <
              tester.getTopLeft(find.text('Retrait')).dy,
          isTrue,
          reason: 'the latest first',
        );
      },
    );

    testWidgets(
      'a treasurer turns a deposit into a withdrawal, moves money between two different accounts, and deletes one once confirmed',
      (tester) async {
        final server = books(
          canWrite: true,
          entries: () => [],
          bankAccounts: accounts,
          transfers: () => [transfer(3, '2026-09-20', 5000, null, 7)],
          more: {
            'PATCH /api/compta/transfers/3': (body) =>
                (200, {'id': 3, 'sectionId': 1, ...body}),
            'POST /api/compta/sections/1/transfers': (body) =>
                (201, {'id': 4, 'sectionId': 1, ...body}),
            'DELETE /api/compta/transfers/3': (_) => (200, {'ok': true}),
          },
        );
        await openTab(tester, server, baloo, 'Activités');
        await tester.tap(find.text('Dépôt'));
        await tester.pumpAndSettle();
        expect(find.text('Modifier le dépôt'), findsOneWidget);
        await tester.tap(find.text('Retrait'));
        await tester.pumpAndSettle();
        expect(find.text('Modifier le retrait'), findsOneWidget);
        expect(
          find.text('Compte courant (BE68 5390 0754 7034)'),
          findsOneWidget,
        );
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('PATCH /api/compta/transfers/3'), [
          {
            'date': '2026-09-20',
            'amount': 5000,
            'fromAccountId': 7,
            'toAccountId': null,
            'description': null,
          },
        ]);

        await tester.tap(find.byTooltip('Dépôt ou retrait'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Transfert'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Montant'), '30');
        await tester.tap(
          find.text('Compte courant (BE68 5390 0754 7034)').last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Compte camp (BE62 5100 0754 7061)').last);
        await tester.pumpAndSettle();
        expect(find.text('Choisis deux comptes différents.'), findsOneWidget);
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/compta/sections/1/transfers'),
          isEmpty,
        );

        await tester.tap(find.text('Compte camp (BE62 5100 0754 7061)').last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Compte courant (BE68 5390 0754 7034)').last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(
          [
            for (final b in server.bodiesOf(
              'POST /api/compta/sections/1/transfers',
            ))
              [b['amount'], b['fromAccountId'], b['toAccountId']],
          ],
          [
            [3000, 8, 7],
          ],
        );

        await tester.tap(find.text('Dépôt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Supprimer le dépôt'));
        await tester.pumpAndSettle();
        expect(find.text('Supprimer ce dépôt ?'), findsOneWidget);
        await tester.tap(find.text('Supprimer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('DELETE /api/compta/transfers/3'), hasLength(1));
      },
    );

    testWidgets(
      'without a bank account a section has nothing to deposit to, on its page as on the Compta',
      (tester) async {
        final server = books(canWrite: true, entries: () => []);
        await pumpApp(tester, server, user: baloo, location: '/compta');
        expect(find.text('Dépense'), findsOneWidget);
        expect(find.byTooltip('Dépôt ou retrait'), findsNothing);

        await tester.tap(find.text('Meute'));
        await tester.pumpAndSettle();
        expect(find.text('Meute · 2026-2027'), findsOneWidget);
        expect(find.text('Dépense'), findsOneWidget);
        expect(find.byTooltip('Dépôt ou retrait'), findsNothing);
      },
    );

    testWidgets(
      'from the Compta, a treasurer deposits a section’s cash on its default account: it is told, with the way to the section’s deposits and withdrawals',
      (tester) async {
        var transfers = <Map<String, dynamic>>[];
        final server = books(
          canWrite: true,
          entries: () => [],
          bankAccounts: accounts,
          transfers: () => transfers,
          more: {
            'POST /api/compta/sections/1/transfers': (body) {
              transfers = [
                {'id': 4, 'sectionId': 1, ...body},
              ];
              return (201, transfers.single);
            },
          },
        );
        await pumpApp(tester, server, user: baloo, location: '/compta');
        await tester.tap(find.byTooltip('Dépôt ou retrait'));
        await tester.pumpAndSettle();
        expect(find.text('Nouveau dépôt'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Montant'),
          '120',
        );
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(
          {...server.bodiesOf('POST /api/compta/sections/1/transfers').single}
            ..remove('date'),
          {
            'amount': 12000,
            'fromAccountId': null,
            'toAccountId': 8,
            'description': null,
          },
        );
        expect(
          find.text('Enregistré parmi les dépôts et retraits de Meute.'),
          findsOneWidget,
        );

        await tester.tap(find.text('Voir'));
        await tester.pumpAndSettle();
        expect(find.text('Meute · 2026-2027'), findsOneWidget);
        expect(find.text('Dépôts et retraits'), findsOneWidget);
        expect(find.text('Dépôt'), findsOneWidget);
        expect(find.textContaining('Caisse → Compte camp'), findsOneWidget);
      },
    );

    testWidgets(
      'a section with one bank account and no activity yet deposits or withdraws, but has no transfer between accounts',
      (tester) async {
        await openTab(
          tester,
          books(
            canWrite: true,
            entries: () => [],
            activities: [],
            bankAccounts: [accounts.first],
          ),
          baloo,
          'Activités',
        );
        expect(find.text('Dépense'), findsNothing);
        await tester.tap(find.text('Dépôt ou retrait'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<SegmentedButton<TransferKind>>(
                find.byType(SegmentedButton<TransferKind>),
              )
              .segments
              .last
              .enabled,
          isFalse,
        );
      },
    );
  });
}
