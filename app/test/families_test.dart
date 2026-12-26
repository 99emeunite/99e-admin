import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show entry, page;
import 'compta_test.dart' show comptaSection, hathi, menu, raksha;
import 'support.dart';

/// [entry] of a section other than the meute's, as the families' page has it.
Map<String, dynamic> owed(
  Map<String, dynamic> entry,
  String section, {
  int sectionId = 1,
}) => {
  ...entry,
  'sectionId': sectionId,
  'sectionName': section,
  'activityName': 'Camp',
};

Map<String, dynamic> member(
  int id,
  String first,
  String last,
  List<String> sections, [
  List<Map<String, dynamic>> entries = const [],
]) => {
  'id': id,
  'firstName': first,
  'lastName': last,
  'sections': sections,
  'entries': entries,
};

final mowglisDues = entry(
  11,
  'income',
  '2026-11-02',
  3500,
  'Acompte camp',
  creditor: {'id': 9, 'name': 'Mowgli Jungle'},
);

final families = {
  'year': {'id': 1, 'startYear': 2026, 'current': true},
  'families': [
    {
      'key': '1000007',
      'members': [
        member(7, 'Akru', 'Aigle', ['Troupe']),
        member(8, 'Chil', 'Aigle', ['Meute']),
      ],
    },
    {
      'key': '1000001',
      'members': [
        member(1, 'Mowgli', 'Jungle', ['Meute'], [owed(mowglisDues, 'Meute')]),
        member(
          4,
          'Raksha',
          'Louve',
          ['Meute'],
          [
            owed(
              entry(
                12,
                'income',
                '2026-11-02',
                3500,
                'Acompte camp',
                creditor: {'id': 10, 'name': 'Raksha Louve'},
                repaidOn: '2026-11-20',
              ),
              'Meute',
            ),
          ],
        ),
        member(
          3,
          'Kaa',
          'Python',
          ['Troupe'],
          [
            owed(
              entry(
                13,
                'expense',
                '2026-10-03',
                1200,
                'Courses du samedi',
                creditor: {'id': 14, 'name': 'Kaa Python'},
              ),
              'Troupe',
              sectionId: 2,
            ),
          ],
        ),
      ],
    },
  ],
};

Map<String, dynamic> overview({required bool unitStaff}) => {
  'years': [
    {'id': 1, 'startYear': 2026, 'current': true},
  ],
  'activities': [],
  'sections': [comptaSection(1, 'Meute', 'louveteaux')],
  'unitTreasurer': false,
  'unitStaff': unitStaff,
  'linked': true,
};

void main() {
  testWidgets(
    'the unit staff opens the families of the year from the Compta, the most owed first, each with what its members still owe less what the unit owes them, and opens one on each member’s income due and expenses advanced, each opening in its section',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/compta': (_) => (200, overview(unitStaff: true)),
        'GET /api/compta/years/1/families': (_) => (200, families),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(entries: [mowglisDues])),
      });
      await pumpApp(tester, server, user: hathi, location: '/compta');
      await tester.tap(find.byTooltip(menu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Familles'));
      await tester.pumpAndSettle();

      expect(find.text('2026-2027'), findsOneWidget);
      final lines = [
        'À recevoir',
        'Jungle · Louve · Python',
        'Mowgli, Raksha, Kaa · 3 opérations',
        'Aigle',
        'Akru, Chil · aucune opération',
      ];
      final ys = [for (final l in lines) tester.getTopLeft(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      // 35 € still due, 12 € to repay.
      expect(find.text('35,00 €'), findsOneWidget);
      expect(find.text('12,00 €'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Jungle · Louve · Python'),
          matching: find.text('23,00 €'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Aigle'),
          matching: find.textContaining('€'),
        ),
        findsNothing,
      );

      await tester.tap(find.text('Jungle · Louve · Python'));
      await tester.pumpAndSettle();
      expect(find.text('Famille Jungle · Louve · Python'), findsOneWidget);
      final details = [
        'Mowgli Jungle',
        '02/11/2026 · Camp · Meute\nDue, pas encore reçue',
        'Raksha Louve',
        '02/11/2026 · Camp · Meute\nReçue le 20/11/2026',
        'Kaa Python',
        '03/10/2026 · Camp · Troupe\nAvancée, à rembourser',
      ];
      await tester.ensureVisible(find.text(details.last));
      final detailYs = [
        for (final d in details) tester.getTopLeft(find.text(d)).dy,
      ];
      expect(detailYs, orderedEquals([...detailYs]..sort()));
      expect(find.text('Réglé'), findsOneWidget, reason: 'Raksha has paid');
      expect(find.text('−12,00 €'), findsWidgets);

      await tester.ensureVisible(find.text(details[1]));
      await tester.tap(find.text(details[1]));
      await tester.pumpAndSettle();
      expect(find.text('Débiteur · Meute · 2026-2027'), findsOneWidget);
    },
  );

  testWidgets('an animateur outside the unit staff has no families’ page', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/compta': (_) => (200, overview(unitStaff: false)),
    });
    await pumpApp(tester, server, user: raksha, location: '/compta');
    await tester.tap(find.byTooltip(menu));
    await tester.pumpAndSettle();
    expect(find.text('Catégories'), findsOneWidget);
    expect(find.text('Familles'), findsNothing);
  });
}
