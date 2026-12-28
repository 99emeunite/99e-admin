import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/dues/dues_emails.dart';
import 'package:admin_scouts/ui/dues/dues_payment.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  'solidarity': 1000,
};

const unpaidDue = {'entryId': 101, 'amount': 10000, 'repaidOn': null};
const paidDue = {'entryId': 102, 'amount': 10000, 'repaidOn': '2026-10-20'};

Map<String, dynamic> member(
  int id,
  String firstName,
  String lastName,
  String section,
  int amount, {
  int? ownAmount,
  bool leader = false,
  bool route = false,
  String? totem,
  String? cubTotem,
  List<Map<String, dynamic>> dues = const [],
  List<String>? emailTo,
  int? emailedAt,
  int? remindedAt,
  List<Map<String, dynamic>> solidarity = const [],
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
  'ownAmount': ownAmount,
  'dues': dues,
  'emailTo': emailTo ?? ['${firstName.toLowerCase()}@example.be'],
  'emailedAt': emailedAt,
  'remindedAt': remindedAt,
  'solidarity': solidarity,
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
  'mail': true,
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
  'solidarityPaid': 0,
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

/// The members of the e-mails' dialog are built as they are scrolled to.
Future<void> scrollEmails(WidgetTester tester, Finder f, {bool up = false}) =>
    tester.scrollUntilVisible(
      f,
      up ? -100 : 100,
      scrollable: find
          .descendant(
            of: find.byType(SendDuesDialog),
            matching: find.byType(Scrollable),
          )
          .first,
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
      // Tall enough for the buttons and the members to be built together.
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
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
      // Tall enough for the buttons and the members to be built together.
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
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
      // Tall enough for the buttons and the members to be built together.
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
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
      await tester.enterText(
        find.widgetWithText(TextField, 'Montant solidaire proposé'),
        '15',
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
          'solidarity': 1500,
        },
      ]);
      expect(find.text(euros(5500)), findsWidgets);
      expect(
        find.textContaining('aucun n’est encore enregistré'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'the unit treasurer changes the amount of one member, before their dues are generated and until they are paid, and takes back the rule’s',
    (tester) async {
      int? own;
      var generated = false;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': '1000001',
                'animes': 2,
                'members': [
                  member(
                    1,
                    'Mowgli',
                    'Jungle',
                    'Meute',
                    11000,
                    ownAmount: own,
                    dues: [
                      if (generated) {...unpaidDue, 'amount': own ?? 11000},
                    ],
                  ),
                  member(2, 'Akru', 'Jungle', 'Meute', 10000, dues: [paidDue]),
                ],
              },
            ],
          },
        ),
        'PATCH /api/dues/years/1/members/1/amount': (body) {
          final amount = body['amount'] as int;
          own = amount == 11000 ? null : amount;
          return (200, yearDues());
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      final edit = find.byTooltip('Modifier le montant de Mowgli Jungle');
      expect(
        find.byTooltip('Modifier le montant de Akru Jungle'),
        findsNothing,
        reason: 'paid',
      );
      await tap(edit);
      final field = find.widgetWithText(TextField, 'Montant pour 2026-2027');
      expect(tester.widget<TextField>(field).controller!.text, '110,00');
      expect(find.textContaining('Reprendre celui de la règle'), findsNothing);
      await tester.enterText(field, '60,50');
      await tester.pump();
      await tap(find.text('Enregistrer'));
      expect(
        find.text(
          'Animé · Meute\nPas encore générée · montant d’après la règle : ${euros(11000)}',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Générer 1 cotisation · ${euros(6050)}'),
        findsOneWidget,
      );

      generated = true;
      await tap(edit.hitTestable());
      await tap(find.text('Reprendre celui de la règle : ${euros(11000)}'));
      await tap(find.text('Enregistrer'));
      expect(
        find.text('Animé · Meute\nGénérée, pas encore payée'),
        findsOneWidget,
      );
      expect(edit, findsOneWidget, reason: 'generated, not paid yet');
      expect(server.bodiesOf('PATCH /api/dues/years/1/members/1/amount'), [
        {'amount': 6050},
        {'amount': 11000},
      ]);
    },
  );

  testWidgets(
    'a member set to 0 € cannot be checked nor counted among the dues to generate; a filter shows those whose amount is not the rule’s',
    (tester) async {
      int? own;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': '1000001',
                'animes': 3,
                'members': [
                  member(1, 'Mowgli', 'Jungle', 'Meute', 10000, ownAmount: own),
                  member(2, 'Akru', 'Jungle', 'Meute', 10000),
                  member(
                    3,
                    'Gris',
                    'Jungle',
                    'Meute',
                    10000,
                    ownAmount: 4000,
                    dues: [
                      {...paidDue, 'amount': 4000},
                    ],
                  ),
                ],
              },
            ],
          },
        ),
        'PATCH /api/dues/years/1/members/1/amount': (body) {
          own = body['amount'] as int;
          return (200, yearDues());
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Modifier le montant de Mowgli Jungle'));
      final field = find.widgetWithText(TextField, 'Montant pour 2026-2027');
      for (final wrong in ['', '-5']) {
        await tester.enterText(field, wrong);
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Enregistrer'),
              )
              .onPressed,
          isNull,
          reason: wrong,
        );
      }
      await tester.enterText(field, '0');
      await tester.pump();
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/dues/years/1/members/1/amount'), [
        {'amount': 0},
      ]);

      final mowgli = tester.widget<Checkbox>(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Mowgli Jungle'),
          matching: find.byType(Checkbox),
        ),
      );
      expect((mowgli.value, mowgli.onChanged), (false, null));
      expect(
        find.text(
          'Animé · Meute\nAucune cotisation due · montant d’après la règle : ${euros(10000)}',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Générer 1 cotisation · ${euros(10000)}'),
        findsOneWidget,
      );
      expect(find.text('À générer (1)'), findsOneWidget);

      await tap(find.text('Montant hors règle (2)'));
      expect(find.text('Mowgli Jungle'), findsOneWidget);
      expect(find.text('Gris Jungle'), findsOneWidget);
      expect(find.text('Akru Jungle'), findsNothing);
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
    expect(
      find.byTooltip('Modifier le montant de Mang Chauve-souris'),
      findsNothing,
    );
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
    'the unit treasurer sends their e-mail to each member who has not paid yet, those never sent one checked at first; when one fails, those sent stay so and the others stay to send',
    (tester) async {
      var mowgliSentAt = <int>[];
      var refused = true;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': '1000001',
                'animes': 5,
                'members': [
                  member(
                    1,
                    'Mowgli',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailTo: ['shere@example.be', 'maman@example.be'],
                    emailedAt: mowgliSentAt.lastOrNull,
                  ),
                  member(
                    2,
                    'Akru',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                  ),
                  member(
                    3,
                    'Gris',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailedAt: DateTime(2026, 10, 2).millisecondsSinceEpoch,
                  ),
                  member(
                    4,
                    'Mang',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailTo: [],
                  ),
                  member(5, 'Chil', 'Jungle', 'Meute', 10000, dues: [paidDue]),
                ],
              },
            ],
          },
        ),
        'GET /api/dues/years/1/members/1/emails/dues': (_) => (
          200,
          {
            'to': ['shere@example.be', 'maman@example.be'],
            'subject': 'Cotisation 2026-2027 : Mowgli Jungle',
            'text': 'Chers parents,\n',
            'qrs': [
              {'label': 'QR code de paiement', 'qr': 'BCD'},
              {'label': 'QR code du montant solidaire', 'qr': 'BCD'},
            ],
          },
        ),
        'POST /api/dues/years/1/members/1/emails/dues': (_) {
          mowgliSentAt = [DateTime(2026, 10, 3).millisecondsSinceEpoch];
          return (201, {'to': <String>[], 'sentAt': mowgliSentAt.single});
        },
        'POST /api/dues/years/1/members/2/emails/dues': (_) => refused
            ? (503, {'error': 'mail_unavailable'})
            : (201, {'to': <String>[], 'sentAt': 0}),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      // Tall enough for the buttons and the members to be built together.
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      await scrollTo(tester, find.text('Envoyer les e-mails'));
      expect(
        find.text(
          '4 cotisations générées sont non payées ; 3 membres n’ont pas encore reçu leur e-mail.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Envoyer les e-mails'));
      await tester.pump();
      await tester.tap(find.text('Envoyer les e-mails'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(SendDuesDialog),
          matching: find.text('Chil Jungle'),
        ),
        findsNothing,
        reason: 'has paid',
      );
      expect(
        find.text('shere@example.be, maman@example.be\nPas encore envoyé'),
        findsOneWidget,
      );
      expect(
        find.text('gris@example.be\nDéjà envoyé le 02/10/2026'),
        findsOneWidget,
      );
      await scrollEmails(tester, find.text('Aucune adresse e-mail dans Desk'));
      await scrollEmails(
        tester,
        find.byTooltip('Aperçu de l’e-mail pour Mowgli Jungle'),
        up: true,
      );

      await tester.tap(find.byTooltip('Aperçu de l’e-mail pour Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.text('Chers parents,'), findsOneWidget);
      expect(find.text('QR code du montant solidaire'), findsOneWidget);
      await tester.tap(find.byTooltip('Fermer').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Envoyer (2)'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Akru Jungle : L’e-mail n’est pas parti : le serveur d’envoi l’a refusé ou ne répond pas.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('shere@example.be, maman@example.be\nEnvoyé'),
        findsOneWidget,
      );
      refused = false;
      await tester.tap(find.text('Envoyer (1)'));
      await tester.pumpAndSettle();
      expect(find.text('2 e-mails envoyés.'), findsOneWidget);
      expect(
        [
          for (final r in server.requests)
            if (r.route.startsWith('POST')) r.route,
        ],
        [
          'POST /api/dues/years/1/members/1/emails/dues',
          'POST /api/dues/years/1/members/2/emails/dues',
          'POST /api/dues/years/1/members/2/emails/dues',
        ],
      );
      await scrollTo(tester, find.text('Mowgli Jungle'));
      expect(
        find.text(
          'Animé · Meute\nGénérée, pas encore payée · e-mail envoyé le 03/10/2026',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the unit staff tells who has paid from who has not, shows either alone, and reads the totals paid, still to pay and received in solidarity',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(canEdit: false),
            'solidarityPaid': 3500,
            'families': [
              {
                'key': '1000001',
                'animes': 3,
                'members': [
                  member(
                    1,
                    'Mowgli',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [paidDue],
                  ),
                  member(
                    2,
                    'Akru',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                  ),
                  member(3, 'Gris', 'Jungle', 'Meute', 10000),
                ],
              },
              {
                'key': null,
                'animes': 1,
                'members': [
                  member(
                    9,
                    'Mang',
                    'Chauve-souris',
                    'Troupe',
                    12000,
                    dues: [unpaidDue],
                  ),
                ],
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      Finder figure(String label) => find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first;
      void reads(String label, int cents) => expect(
        find.descendant(of: figure(label), matching: find.text(euros(cents))),
        findsOneWidget,
        reason: label,
      );
      reads('Payées', 10000);
      reads('Non payées', 20000);
      reads('Solidarité reçue', 3500);
      expect(find.text('Animé · Meute\nPayée le 20/10/2026'), findsOneWidget);

      List<String> shown() => [
        for (final t in tester.widgetList<NameWithTotem>(
          find.byType(NameWithTotem),
        ))
          t.name,
      ];
      Future<void> show(String label) async {
        await tester.tap(find.text(label));
        await tester.pump();
      }

      await show('Payé (1)');
      expect(shown(), ['Mowgli Jungle']);
      await show('Non payé (2)');
      expect(shown(), ['Akru Jungle', 'Mang Chauve-souris']);
      await tester.enterText(
        find.widgetWithText(TextField, 'Rechercher un membre'),
        'mowgli',
      );
      await tester.pump();
      expect(shown(), isEmpty);
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pump();
      await show('À générer (1)');
      expect(shown(), ['Gris Jungle']);
      await show('Tous (4)');
      expect(shown(), hasLength(4));
      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.byType(PaymentDialog), findsNothing, reason: 'reads only');
    },
  );

  testWidgets(
    'the unit treasurer records a member’s dues paid with a solidarity amount, then takes both back',
    (tester) async {
      var paid = false;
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
                'animes': 1,
                'members': [
                  member(
                    9,
                    'Mang',
                    'Chauve-souris',
                    'Troupe',
                    12000,
                    dues: [paid ? paidDue : unpaidDue],
                    solidarity: [
                      if (paid)
                        {
                          'entryId': 150,
                          'amount': 1500,
                          'paidOn': '2026-10-20',
                        },
                    ],
                  ),
                ],
              },
            ],
          },
        ),
        'PATCH /api/compta/entries/101/repaid': (body) {
          paid = true;
          return (200, <String, dynamic>{});
        },
        'PATCH /api/compta/entries/102/repaid': (_) =>
            (200, <String, dynamic>{}),
        'POST /api/dues/years/1/members/9/solidarity': (_) =>
            (201, <String, dynamic>{}),
        'DELETE /api/compta/entries/150': (_) => (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 2000));
      await tester.pump();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Mang Chauve-souris'));
      expect(find.text('Cotisation : ${euros(10000)}'), findsOneWidget);
      await tap(find.text('Montant solidaire'));
      final amount = find.widgetWithText(TextField, 'Montant solidaire reçu');
      expect(tester.widget<TextField>(amount).controller!.text, '10,00');
      await tester.enterText(amount, '15');
      await tester.pump();
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/compta/entries/101/repaid'), [
        {'repaidOn': today},
      ]);
      expect(server.bodiesOf('POST /api/dues/years/1/members/9/solidarity'), [
        {'date': today, 'amount': 1500},
      ]);
      expect(
        find.text(
          'Animé · Troupe\nPayée le 20/10/2026 · montant d’après la règle : ${euros(12000)} · solidarité : ${euros(1500)}',
        ),
        findsOneWidget,
      );

      await tap(find.text('Mang Chauve-souris'));
      await tap(find.text('Non payée'));
      expect(server.bodiesOf('PATCH /api/compta/entries/102/repaid'), [
        {'repaidOn': null},
      ]);
      await tap(find.text('Mang Chauve-souris'));
      await tap(find.byTooltip('Supprimer le montant solidaire'));
      await tap(find.text('Supprimer'));
      expect(server.bodiesOf('DELETE /api/compta/entries/150'), hasLength(1));
    },
  );

  testWidgets(
    'the unit treasurer sends one member who has not paid yet their next e-mail from their row, once read: the first one, then a reminder; none to who has paid or has no address',
    (tester) async {
      final sentAt = DateTime(2026, 10, 2).millisecondsSinceEpoch;
      int? emailedAt;
      int? remindedAt;
      var refused = true;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': '1000001',
                'animes': 3,
                'members': [
                  member(
                    1,
                    'Mowgli',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailedAt: emailedAt,
                    remindedAt: remindedAt,
                  ),
                  member(
                    2,
                    'Akru',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailTo: [],
                  ),
                  member(3, 'Chil', 'Jungle', 'Meute', 10000, dues: [paidDue]),
                ],
              },
            ],
          },
        ),
        for (final (kind, text) in [
          ('dues', 'Chers parents,'),
          ('dues_reminder', 'Sauf erreur de notre part'),
        ])
          'GET /api/dues/years/1/members/1/emails/$kind': (_) => (
            200,
            {
              'to': ['mowgli@example.be'],
              'subject': 'Cotisation 2026-2027 : Mowgli Jungle',
              'text': text,
              'qrs': [],
            },
          ),
        'POST /api/dues/years/1/members/1/emails/dues': (_) {
          if (refused) return (503, {'error': 'mail_unavailable'});
          emailedAt = sentAt;
          return (
            201,
            {
              'to': ['mowgli@example.be'],
              'sentAt': sentAt,
            },
          );
        },
        'POST /api/dues/years/1/members/1/emails/dues_reminder': (_) {
          remindedAt = sentAt;
          return (
            201,
            {
              'to': ['mowgli@example.be'],
              'sentAt': sentAt,
            },
          );
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      List<String> posts() => [
        for (final r in server.requests)
          if (r.route.startsWith('POST')) r.route.split('/').last,
      ];
      final first = find.byTooltip('Envoyer l’e-mail pour Mowgli Jungle');
      final reminder = find.byTooltip('Envoyer un rappel pour Mowgli Jungle');
      final send = find.widgetWithText(FilledButton, 'Envoyer');

      expect(reminder, findsNothing);
      expect(find.byTooltip('Envoyer l’e-mail pour Chil Jungle'), findsNothing);
      final noAddress = find.ancestor(
        of: find.byTooltip('Aucune adresse e-mail dans Desk pour Akru Jungle'),
        matching: find.byType(IconButton),
      );
      expect(tester.widget<IconButton>(noAddress).onPressed, isNull);

      await tap(first);
      expect(find.text('À mowgli@example.be'), findsOneWidget);
      expect(find.text('Chers parents,'), findsOneWidget);
      await tap(find.byTooltip('Annuler'));
      expect(posts(), isEmpty, reason: 'only read');

      await tap(first);
      await tap(send);
      expect(
        find.text(
          'L’e-mail n’est pas parti : le serveur d’envoi l’a refusé ou ne répond pas.',
        ),
        findsOneWidget,
      );
      refused = false;
      await tap(send);
      expect(find.text('E-mail envoyé à mowgli@example.be.'), findsOneWidget);
      expect(posts(), ['dues', 'dues']);
      expect(first, findsNothing);

      await tap(reminder);
      expect(find.text('Sauf erreur de notre part'), findsOneWidget);
      await tap(send);
      expect(posts(), ['dues', 'dues', 'dues_reminder']);
      expect(reminder, findsOneWidget, reason: 'as many as are needed');
      expect(
        find.text(
          'Animé · Meute\nGénérée, pas encore payée · e-mail envoyé le 02/10/2026 · rappel envoyé le 02/10/2026',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a reminder goes at first to those sent the first e-mail and no reminder yet, and its text is changed apart',
    (tester) async {
      final sent = DateTime(2026, 10, 2).millisecondsSinceEpoch;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (
          200,
          {
            ...yearDues(),
            'families': [
              {
                'key': '1000001',
                'animes': 4,
                'members': [
                  member(
                    1,
                    'Mowgli',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailedAt: sent,
                  ),
                  member(
                    2,
                    'Akru',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                    emailedAt: sent,
                    remindedAt: DateTime(2026, 11, 3).millisecondsSinceEpoch,
                  ),
                  member(
                    3,
                    'Gris',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [unpaidDue],
                  ),
                  member(
                    4,
                    'Chil',
                    'Jungle',
                    'Meute',
                    10000,
                    dues: [paidDue],
                    emailedAt: sent,
                  ),
                ],
              },
            ],
          },
        ),
        for (final id in [1, 2, 3])
          'POST /api/dues/years/1/members/$id/emails/dues_reminder': (_) =>
              (201, {'to': <String>[], 'sentAt': sent}),
        'GET /api/dues/templates/dues_reminder': (_) => (
          200,
          {
            'subject': 'Rappel',
            'body': '{QR cotisation}',
            'default': {'subject': 'Rappel', 'body': '{QR cotisation}'},
          },
        ),
        'PATCH /api/dues/templates/dues_reminder': (body) => (200, body),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      Future<void> tap(Finder f) async {
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Envoyer un rappel'));
      expect(find.text('Envoyer (1)'), findsOneWidget);
      expect(
        find.text(
          'akru@example.be\nPremier e-mail envoyé le 02/10/2026 · dernier rappel le 03/11/2026',
        ),
        findsOneWidget,
      );
      await scrollEmails(
        tester,
        find.text(
          'gris@example.be\nPremier e-mail pas encore envoyé · pas encore de rappel',
        ),
      );
      await tap(find.text('Envoyer (1)'));
      List<String> posts() => [
        for (final r in server.requests)
          if (r.route.startsWith('POST')) r.route,
      ];
      expect(posts(), [
        'POST /api/dues/years/1/members/1/emails/dues_reminder',
      ]);

      await tap(find.text('Envoyer un rappel'));
      final dialog = find.byType(SendDuesDialog);
      await tap(
        find.descendant(of: dialog, matching: find.text('Tout cocher')),
      );
      await tap(find.text('Envoyer (3)'));
      expect(posts(), hasLength(4));

      await tap(find.text('Modifier le rappel'));
      await tap(find.text('Aux parents d’un animé'));
      await tester.enterText(find.widgetWithText(TextField, 'Objet'), 'Encore');
      await tester.pump();
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/dues/templates/dues_reminder'), [
        {'subject': 'Encore', 'body': '{QR cotisation}'},
      ]);
    },
  );

  testWidgets(
    'the unit treasurer changes the text of the e-mails to the animateurs, the Route and the unit staff, reads which field is unknown, and takes back the first text',
    (tester) async {
      const original = {
        'subject': 'Cotisation {année}',
        'body': 'Bonjour {QR cotisation}',
      };
      var refused = true;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, yearDues()),
        'GET /api/dues/templates/dues_themself': (_) => (
          200,
          {
            'subject': 'Objet changé',
            'body': '{QR cotisation}',
            'default': original,
          },
        ),
        'PATCH /api/dues/templates/dues_themself': (body) => refused
            ? (
                400,
                {
                  'error': 'dues_template_fields',
                  'fields': ['montant du'],
                },
              )
            : (200, {...body, 'default': original}),
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await scrollTo(tester, find.text('Modifier le texte'));
      await tester.ensureVisible(find.text('Modifier le texte'));
      await tester.pump();
      await tester.tap(find.text('Modifier le texte'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Aux animateurs, à la Route et au staff d’unité'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Message'),
        '{QR cotisation} {montant du}',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Champs inconnus, ou QR code dans l’objet : {montant du}.'),
        findsOneWidget,
      );
      final reset = find.text('Reprendre le texte d’origine');
      await tester.ensureVisible(reset);
      await tester.tap(reset);
      refused = false;
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/dues/templates/dues_themself'), [
        {'subject': 'Objet changé', 'body': '{QR cotisation} {montant du}'},
        original,
      ]);
      expect(find.text('Texte enregistré.'), findsOneWidget);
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
