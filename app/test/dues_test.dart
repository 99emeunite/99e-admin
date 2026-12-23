import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

final hathi = userJson(id: 5, name: 'Hathi', isAdmin: false);
final today = isoDate(DateTime.now());

const year = {'id': 1, 'startYear': 2026, 'current': true};
const rates = {
  'one': 12000,
  'two': 11000,
  'three': 10000,
  'leader': 5000,
  'route': 2500,
};

Map<String, dynamic> member(
  int id,
  String firstName,
  String lastName,
  String section,
  int amount, {
  bool leader = false,
  bool route = false,
  String? totem,
  String? cubTotem,
  List<Map<String, dynamic>> dues = const [],
}) => {
  'id': id,
  'firstName': firstName,
  'lastName': lastName,
  'totem': totem,
  'cubTotem': cubTotem,
  'sections': [section],
  'leader': leader,
  'route': route,
  'amount': amount,
  'dues': dues,
};

/// Mang alone; Mowgli, Gris and Akru three of a family with Raksha, their animatrice, Louve grise
/// in Desk and Raksha in the meute; Chil and Rann two of another with Ikki, their brother of the
/// Route; [generated] those whose dues are incomes, by id.
List<Map<String, dynamic>> families({Set<int> generated = const {}}) {
  Map<String, dynamic> m(
    int id,
    String first,
    String last,
    String section,
    int amount, {
    bool leader = false,
    bool route = false,
    String? totem,
    String? cubTotem,
  }) => member(
    id,
    first,
    last,
    section,
    amount,
    leader: leader,
    route: route,
    totem: totem,
    cubTotem: cubTotem,
    dues: [
      if (generated.contains(id))
        {'entryId': 100 + id, 'amount': amount, 'repaidOn': null},
    ],
  );
  return [
    {
      'key': null,
      'animes': 1,
      'members': [m(9, 'Mang', 'Chauve-souris', 'Troupe', 12000)],
    },
    {
      'key': '1000001',
      'animes': 3,
      'members': [
        m(11, 'Akru', 'Jungle', 'Troupe', 10000, totem: 'Castor'),
        m(10, 'Gris', 'Jungle', 'Meute', 10000),
        m(1, 'Mowgli', 'Jungle', 'Meute', 10000),
        m(
          4,
          'Raksha',
          'Louve',
          'Meute',
          5000,
          leader: true,
          totem: 'Louve grise',
          cubTotem: 'Raksha',
        ),
      ],
    },
    {
      'key': '1000007',
      'animes': 2,
      'members': [
        m(7, 'Chil', 'Milan', 'Troupe', 11000),
        m(12, 'Ikki', 'Milan', 'Clan', 2500, route: true),
        m(8, 'Rann', 'Milan', 'Meute', 11000),
      ],
    },
  ];
}

Map<String, dynamic> yearDues({
  bool canEdit = true,
  Map<String, int> rates = rates,
  int? ratesFrom = 2026,
  Set<int> generated = const {},
}) => {
  'year': year,
  'rates': rates,
  'ratesFrom': ratesFrom,
  'canEdit': canEdit,
  'books': canEdit
      ? {
          'id': 6,
          'name': 'Staff d’unité',
          'branch': 'staff',
          'deskCode': null,
          'deskName': null,
        }
      : null,
  'activities': canEdit
      ? [
          {'id': 30, 'name': 'Camp'},
          {'id': 31, 'name': 'Cotisations 2026'},
        ]
      : [],
  'categories': [
    {'id': 20, 'kind': 'income', 'name': 'Cotisations'},
    {'id': 21, 'kind': 'income', 'name': 'Ventes'},
  ],
  'families': families(generated: generated),
};

Map<String, Object> module({bool unitStaff = true, bool linked = true}) => {
  'years': [year],
  'unitStaff': unitStaff,
  'linked': linked,
};

Future<void> scrollTo(WidgetTester tester, Finder f, {bool up = false}) =>
    tester.scrollUntilVisible(
      f,
      up ? -200 : 200,
      scrollable: find.byType(Scrollable).first,
    );

void main() {
  testWidgets(
    'a member of the Route whose section is named « Route » too reads « Route » once',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': null,
                'animes': 0,
                'members': [
                  member(12, 'Ikki', 'Milan', 'Route', 2500, route: true),
                ],
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await scrollTo(tester, find.text('Ikki Milan'));
      expect(find.text('Route\nPas encore générée'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff previews each member’s dues by family; the unit treasurer generates those checked, all at first, as incomes of the unit staff’s books',
    (tester) async {
      var generated = <int>{};
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, yearDues(generated: generated)),
        'POST /api/dues/years/1/generate': (body) {
          generated = {...(body['personIds'] as List).cast<int>()};
          return (201, yearDues(generated: generated));
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      expect(
        find.text('8 membres n’ont pas encore de cotisation pour 2026-2027.'),
        findsOneWidget,
      );
      expect(
        find.text('Générer 8 cotisations · ${euros(71500)}'),
        findsOneWidget,
      );
      await scrollTo(tester, find.text('Famille Jungle · Louve'));
      expect(
        find.text('3 animés dans l’unité : ${euros(10000)} chacun'),
        findsOneWidget,
      );
      await scrollTo(tester, find.text('Raksha Louve · Raksha'));
      expect(
        find.text('Animateur · Meute\nPas encore générée'),
        findsOneWidget,
      );
      expect(find.text(euros(5000)), findsWidgets);
      await scrollTo(tester, find.text('Ikki Milan'));
      expect(find.text('Route · Clan\nPas encore générée'), findsOneWidget);
      expect(
        find.text('Deux animés dans l’unité : ${euros(11000)} chacun'),
        findsOneWidget,
      );

      await scrollTo(
        tester,
        find.text('Générer 8 cotisations · ${euros(71500)}'),
        up: true,
      );
      final mang = find.descendant(
        of: find.widgetWithText(ListTile, 'Mang Chauve-souris'),
        matching: find.byType(Checkbox),
      );
      await tester.ensureVisible(mang);
      await tester.tap(mang);
      await tester.pump();
      final button = find.text('Générer 7 cotisations · ${euros(59500)}');
      await scrollTo(tester, button, up: true);
      await tester.pump();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Cotisations 2026'), findsOneWidget, reason: 'by name');
      await tester.tap(find.widgetWithText(FilledButton, 'Générer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/dues/years/1/generate'), [
        {
          'date': today,
          'activityId': 31,
          'categoryId': 20,
          'personIds': [11, 10, 1, 4, 7, 12, 8],
        },
      ]);
      await scrollTo(
        tester,
        find.text('Un membre n’a pas encore de cotisation pour 2026-2027.'),
        up: true,
      );
      expect(
        find.text('Générer 1 cotisation · ${euros(12000)}'),
        findsOneWidget,
        reason: 'Mang, checked again',
      );
      await scrollTo(tester, find.text('Mowgli Jungle'));
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Mowgli Jungle'),
          matching: find.text('Animé · Meute\nGénérée, pas encore payée'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the unit staff searches the preview by first name, surname, totem or louveteau totem: it shows whole the families of the members it finds, and highlights them; the members checked stay so',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, yearDues()),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      final search = find.widgetWithText(TextField, 'Rechercher un membre');
      Future<void> type(String query) async {
        await tester.ensureVisible(search);
        await tester.enterText(search, query);
        await tester.pump();
      }

      String nameOf(ListTile t) => switch (t.title) {
        NameWithTotem(:final name, :final totem) => [name, ?totem].join(' · '),
        _ => '',
      };
      Iterable<ListTile> tiles() =>
          tester.widgetList<ListTile>(find.byType(ListTile));
      Iterable<String> shown() => tiles().map(nameOf);
      Iterable<String> highlighted() =>
          tiles().where((t) => t.selected).map(nameOf);
      const jungle = [
        'Akru Jungle · Castor',
        'Gris Jungle',
        'Mowgli Jungle',
        'Raksha Louve · Raksha',
      ];

      await scrollTo(tester, search);
      await type('castor');
      expect(shown(), jungle);
      expect(highlighted(), ['Akru Jungle · Castor']);
      expect(find.text('Famille Jungle · Louve'), findsOneWidget);
      expect(
        find.text('3 animés dans l’unité : ${euros(10000)} chacun'),
        findsOneWidget,
      );
      await type('louve grise');
      expect(shown(), jungle);
      expect(highlighted(), [
        'Raksha Louve · Raksha',
      ], reason: 'her totem in Desk');
      await type('RAKSHA');
      expect(highlighted(), ['Raksha Louve · Raksha']);
      await type('jungle');
      expect(shown(), jungle);
      expect(highlighted(), [
        'Akru Jungle · Castor',
        'Gris Jungle',
        'Mowgli Jungle',
      ]);
      await type('chil milan');
      expect(shown(), ['Chil Milan', 'Ikki Milan', 'Rann Milan']);
      expect(highlighted(), ['Chil Milan']);
      await type('mang');
      expect(shown(), ['Mang Chauve-souris'], reason: 'alone');
      expect(highlighted(), ['Mang Chauve-souris']);
      await type('chil');
      await tester.tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Chil Milan'),
          matching: find.byType(Checkbox),
        ),
      );
      await tester.pump();
      await type('loup');
      expect(shown(), isEmpty);
      expect(find.text('Aucun membre ne correspond.'), findsOneWidget);

      await tester.tap(find.byTooltip('Effacer'));
      await tester.pump();
      expect(find.text('Aucun membre ne correspond.'), findsNothing);
      expect(shown(), isNotEmpty);
      expect(highlighted(), isEmpty, reason: 'nothing searched');
      expect(
        find.text('Générer 7 cotisations · ${euros(60500)}'),
        findsOneWidget,
        reason: 'all but Chil',
      );
    },
  );

  testWidgets(
    'the unit treasurer unchecks every member at once, even those a search hides, to generate the dues of a few; or checks them all again',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, yearDues()),
        'POST /api/dues/years/1/generate': (_) =>
            (201, yearDues(generated: {7})),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      final uncheckAll = find.widgetWithText(TextButton, 'Tout décocher');
      final checkAll = find.widgetWithText(TextButton, 'Tout cocher');
      bool enabled(Finder f) => tester.widget<TextButton>(f).enabled;
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      final search = find.widgetWithText(TextField, 'Rechercher un membre');
      await scrollTo(tester, search);
      expect(enabled(checkAll), isFalse, reason: 'all checked at first');
      await tester.enterText(search, 'chil');
      await tester.pump();
      await tap(uncheckAll);
      expect(find.text('Générer 0 cotisation · ${euros(0)}'), findsOneWidget);
      expect(enabled(uncheckAll), isFalse);

      await tap(checkAll);
      expect(
        find.text('Générer 8 cotisations · ${euros(71500)}'),
        findsOneWidget,
      );

      await tap(uncheckAll);
      await tap(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Chil Milan'),
          matching: find.byType(Checkbox),
        ),
      );
      await tap(find.text('Générer 1 cotisation · ${euros(11000)}'));
      await tap(find.widgetWithText(FilledButton, 'Générer'));
      expect(
        server.bodiesOf('POST /api/dues/years/1/generate').single['personIds'],
        [7],
      );
    },
  );

  testWidgets(
    'the unit treasurer changes a year’s amounts, until then those of the year before',
    (tester) async {
      var current = yearDues(ratesFrom: 2025);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, current),
        'PATCH /api/dues/years/1/rates': (body) {
          current = yearDues(rates: body.cast<String, int>());
          return (200, current);
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      expect(
        find.text(
          'Ceux de 2025-2026 : aucun n’est encore enregistré pour 2026-2027.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Modifier les montants'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Un animateur'),
        '55',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Un membre de la Route'),
        '30',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/dues/years/1/rates'), [
        {
          'one': 12000,
          'two': 11000,
          'three': 10000,
          'leader': 5500,
          'route': 3000,
        },
      ]);
      expect(find.text(euros(5500)), findsWidgets);
      expect(
        find.textContaining('aucun n’est encore enregistré'),
        findsNothing,
      );
    },
  );

  testWidgets('the unit staff reads the dues without changing them', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': hathi}),
      'GET /api/dues': (_) => (200, module()),
      'GET /api/dues/years/1': (_) =>
          (200, yearDues(canEdit: false, generated: {1})),
    });
    await pumpApp(tester, server, user: hathi, location: '/dues');
    expect(find.byType(Checkbox), findsNothing);
    expect(find.textContaining('Générer'), findsNothing);
    expect(find.text('Modifier les montants'), findsNothing);
    await scrollTo(tester, find.text('Mowgli Jungle'));
    expect(
      find.text('Animé · Meute\nGénérée, pas encore payée'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a member out of the unit staff is told the Cotisations are the unit staff’s',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module(unitStaff: false)),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      expect(
        find.text(
          'Les Cotisations sont ouvertes au staff d’unité ; ses comptables les génèrent.',
        ),
        findsOneWidget,
      );
      expect(server.requests.last.route, 'GET /api/dues');
    },
  );

  testWidgets(
    'on a phone, « Tout décocher » and « Tout cocher » are side by side, every member checked or none',
    (tester) async {
      // The app's own font: the default one of the tests is too wide for the two to fit on a phone.
      const family = 'BarlowSemiCondensed';
      await tester.runAsync(
        () =>
            (FontLoader(family)..addFont(
                  rootBundle.load('assets/fonts/$family-SemiBold.ttf'),
                ))
                .load(),
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, yearDues()),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(412, 2000));
      await tester.pump();
      final uncheckAll = find.text('Tout décocher');
      final checkAll = find.text('Tout cocher');
      expect(tester.getCenter(uncheckAll).dy, tester.getCenter(checkAll).dy);
      await tester.tap(uncheckAll);
      await tester.pumpAndSettle();
      expect(find.text('Générer 0 cotisation · ${euros(0)}'), findsOneWidget);
      expect(tester.getCenter(uncheckAll).dy, tester.getCenter(checkAll).dy);
    },
  );
}
