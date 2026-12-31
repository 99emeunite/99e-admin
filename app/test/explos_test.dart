import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/explos/host_pill.dart';
import 'package:admin_scouts/ui/members/section_screen.dart';
import 'package:admin_scouts/ui/planning/month_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'support.dart';

final chil = userJson(id: 4, name: 'Chil', isAdmin: false);

const ribambelle = 21;
const meute = 22;
const waingunga = 23;
const troupe = 24;

Map<String, dynamic> host(
  int id,
  String name,
  String branch, {
  bool led = false,
}) => {'id': id, 'name': name, 'branch': branch, 'led': led};

Map<String, dynamic> meeting(
  int? activityId,
  String day, {
  String? toDay,
  String? startsAt = '14:00',
  String? endsAt = '18:00',
  String title = 'Réunion 14-18',
}) => {
  'activityId': activityId,
  'fromDay': day,
  'toDay': toDay ?? day,
  'startsAt': startsAt,
  'endsAt': endsAt,
  'title': title,
};

Map<String, dynamic> activity(
  int id,
  String day, {
  String title = 'Réunion 14-18',
  List<int> sectionIds = const [ribambelle, meute, waingunga, troupe],
}) => {
  'id': id,
  'fromDay': day,
  'toDay': day,
  'startsAt': '14:00',
  'endsAt': '18:00',
  'title': title,
  'sectionIds': sectionIds,
};

Map<String, dynamic> explo(
  int id,
  int personId,
  int sectionId,
  String state,
  List<Map<String, dynamic>> meetings, {
  bool canPlan = true,
  bool canEvaluate = false,
  bool evaluated = false,
  Map<String, dynamic>? feedback,
}) => {
  'id': id,
  'personId': personId,
  'sectionId': sectionId,
  'state': state,
  'meetings': meetings,
  'canPlan': canPlan,
  'canEvaluate': canEvaluate,
  'evaluated': evaluated || feedback != null,
  'feedback': feedback,
};

Map<String, dynamic> pionnier(
  int id,
  String name, {
  String? totem,
  int? year = 1,
  List<String> branches = const ['baladins', 'louveteaux', 'eclaireurs'],
  List<int> sectionIds = const [ribambelle, meute, waingunga, troupe],
}) => {
  'id': id,
  'name': name,
  'totem': totem,
  'year': year,
  'missing': {'branches': branches, 'sectionIds': sectionIds},
};

/// The explos as Chil, who leads the poste, reads them on 15 October 2026: Rama went to the
/// meute and goes to the troupe, Messua went to the meute, Tabaqui to the other one, and Ikki has
/// explored nothing yet.
Map<String, dynamic> page({
  bool reads = true,
  bool linked = true,
  bool plans = true,
  Set<int> led = const {},
  List<Map<String, dynamic>>? pionniers,
  List<Map<String, dynamic>>? explos,
}) => {
  'reads': reads,
  'linked': linked,
  'today': '2026-10-15',
  'hosts': reads
      ? [
          host(
            ribambelle,
            'Ribambelle',
            'baladins',
            led: led.contains(ribambelle),
          ),
          host(meute, 'Meute', 'louveteaux', led: led.contains(meute)),
          host(
            waingunga,
            'Waingunga',
            'louveteaux',
            led: led.contains(waingunga),
          ),
          host(troupe, 'Troupe', 'eclaireurs', led: led.contains(troupe)),
        ]
      : [],
  'postes': reads
      ? [
          {
            'id': 25,
            'name': 'Poste',
            'plans': plans,
            'pionniers':
                pionniers ??
                [
                  pionnier(32, 'Ikki Porc-épic', year: 2),
                  pionnier(
                    33,
                    'Messua Dulia',
                    totem: 'Biche',
                    branches: ['baladins', 'eclaireurs'],
                    sectionIds: [ribambelle, waingunga, troupe],
                  ),
                  pionnier(
                    31,
                    'Rama Buffle',
                    totem: 'Bison placide',
                    branches: ['baladins', 'eclaireurs'],
                    sectionIds: [ribambelle, waingunga, troupe],
                  ),
                  pionnier(
                    34,
                    'Tabaqui Chacal',
                    year: null,
                    branches: ['baladins', 'eclaireurs'],
                    sectionIds: [ribambelle, meute, troupe],
                  ),
                ],
          },
        ]
      : [],
  'explos': reads
      ? explos ??
            [
              explo(
                1,
                31,
                meute,
                'done',
                [meeting(101, '2026-10-04')],
                canPlan: plans,
                feedback: {
                  'text': 'À l’aise avec les louveteaux, a mené un jeu.',
                  'by': 'Baloo',
                  'on': '2026-10-05',
                },
              ),
              explo(2, 31, troupe, 'planned', [
                meeting(103, '2026-10-18'),
                meeting(104, '2026-10-25'),
              ], canPlan: plans),
              explo(3, 33, meute, 'done', [
                meeting(101, '2026-10-04'),
              ], canPlan: plans),
              explo(4, 34, waingunga, 'done', [
                meeting(100, '2026-09-27'),
              ], canPlan: plans),
            ]
      : [],
  'activities': reads && plans
      ? [
          activity(100, '2026-09-27'),
          activity(101, '2026-10-04'),
          activity(
            102,
            '2026-10-11',
            title: 'Réunion Rangers',
            sectionIds: [troupe],
          ),
          activity(103, '2026-10-18'),
          activity(104, '2026-10-25'),
          activity(105, '2026-11-08'),
        ]
      : [],
};

FakeServer server({
  Map<String, dynamic> Function()? explos,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': chil}),
  'GET /api/explos': (_) => (200, (explos ?? page)()),
  ...more,
});

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

bool enabled(WidgetTester tester, String button) =>
    tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(button),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .onPressed !=
    null;

/// « Meute ✓ », « Troupe … », « Ribambelle »: the sections of whatever [within] holds, those
/// explored ticked, those where an explo is planned followed by dots.
List<String> pills(WidgetTester tester, Finder within) => [
  for (final pill in tester.widgetList<HostPill>(
    find.descendant(of: within, matching: find.byType(HostPill)),
  ))
    '${pill.host.name}${switch (pill.state) {
      ExploState.done => ' ✓',
      ExploState.planned => ' …',
      _ => '',
    }}',
];

Finder card(String name) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is NameWithTotem && w.name == name),
  matching: find.byType(Card),
);

/// « Réunion 14-18 | 14-18 · Meute : Rama Buffle » for each activity the month lists.
List<String> listed(WidgetTester tester) => [
  for (final bar in tester.widgetList<EventBar>(find.byType(EventBar)))
    '${bar.title} | ${bar.detail}',
];

/// The pionniers a dialog offers, in its order, « Rama Buffle ✓ » for one that is ticked.
List<String> offered(WidgetTester tester) => [
  for (final tile in tester.widgetList<CheckboxListTile>(
    find.byType(CheckboxListTile),
  ))
    '${(tile.title! as NameWithTotem).name}${tile.value! ? ' ✓' : ''}',
];

Finder row(String name) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is NameWithTotem && w.name == name),
  matching: find.byType(CheckboxListTile),
);

Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

void main() {
  testWidgets(
    'each pionnier of a poste is listed with their totem, their year and the sections that take pionniers in as pills, full once explored, and nothing else: neither their explos nor what a section wrote',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      expect(find.text('Poste'), findsOneWidget);
      expect(
        tester
            .widget<NameWithTotem>(
              find.descendant(
                of: card('Rama Buffle'),
                matching: find.byType(NameWithTotem),
              ),
            )
            .totem,
        'Bison placide',
      );
      expect(
        find.descendant(
          of: card('Rama Buffle'),
          matching: find.text('1re année'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card('Ikki Porc-épic'),
          matching: find.text('2e année'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: card('Tabaqui Chacal'),
          matching: find.textContaining('année'),
        ),
        findsNothing,
      );
      expect(pills(tester, card('Rama Buffle')), [
        'Ribambelle',
        'Meute ✓',
        'Waingunga',
        'Troupe …',
      ]);
      expect(pills(tester, card('Ikki Porc-épic')), [
        'Ribambelle',
        'Meute',
        'Waingunga',
        'Troupe',
      ]);
      expect(
        tester
            .widgetList<Text>(
              find.descendant(
                of: card('Rama Buffle'),
                matching: find.byType(Text),
              ),
            )
            .length,
        // The name, the year and the four sections.
        6,
      );
      expect(find.textContaining('Reste à explorer'), findsNothing);
      expect(find.textContaining('Retour de'), findsNothing);
      expect(find.text('Planifier une explo'), findsNothing);
      expect(find.text('Meute accueille'), findsNothing);
    },
  );

  testWidgets(
    'a pionnier opens on all their explos: what is left to explore, whole branches first, then each explo with its activities and what the section wrote of it',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, card('Rama Buffle'));
      expect(find.text('Poste · 1re année'), findsOneWidget);
      expect(pills(tester, find.byType(Scaffold).last), [
        'Ribambelle',
        'Meute ✓',
        'Waingunga',
        'Troupe …',
      ]);
      for (final text in [
        'Reste à explorer : les baladins et les éclaireurs.',
        'Meute · faite',
        'dim. 04/10 · 14:00 – 18:00 · Réunion 14-18',
        'Retour de Baloo, le 05/10/2026',
        'À l’aise avec les louveteaux, a mené un jeu.',
        'Troupe · prévue',
        'dim. 25/10 · 14:00 – 18:00 · Réunion 14-18',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Waingunga · faite'), findsNothing);

      await press(tester, find.byTooltip('Retour'));
      await press(tester, card('Ikki Porc-épic'));
      expect(
        find.text(
          'Reste à explorer : les baladins, les louveteaux et les éclaireurs.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aucune explo pour l’instant.'), findsOneWidget);
    },
  );

  testWidgets(
    'the pionniers are searched by their name and by their totem, whatever the capitals and the accents',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      List<String> shown() => [
        for (final name in tester.widgetList<NameWithTotem>(
          find.descendant(
            of: find.byType(Card),
            matching: find.byType(NameWithTotem),
          ),
        ))
          name.name,
      ];
      expect(shown(), [
        'Ikki Porc-épic',
        'Messua Dulia',
        'Rama Buffle',
        'Tabaqui Chacal',
      ]);
      final search = find.widgetWithText(
        TextField,
        'Rechercher un pionnier par nom ou par totem',
      );
      await tester.enterText(search, 'BISON');
      await tester.pumpAndSettle();
      expect(shown(), ['Rama Buffle']);
      await tester.enterText(search, 'porc epic');
      await tester.pumpAndSettle();
      expect(shown(), ['Ikki Porc-épic']);
      await tester.enterText(search, 'dulia mes');
      await tester.pumpAndSettle();
      expect(shown(), ['Messua Dulia']);
      await tester.enterText(search, 'kaa');
      await tester.pumpAndSettle();
      expect(shown(), isEmpty);
      expect(find.text('Aucun pionnier ne correspond.'), findsOneWidget);
      expect(find.text('Poste'), findsNothing);
      await press(tester, find.byTooltip('Effacer'));
      expect(shown(), hasLength(4));
    },
  );

  testWidgets(
    'once every branch is explored the sections left are named, then nothing is left; an explo whose activities left the calendar is to plan again, or taken away by who plans once confirmed',
    (tester) async {
      final asked = server(
        explos: () => page(
          pionniers: [
            pionnier(32, 'Ikki Porc-épic', branches: [], sectionIds: []),
            pionnier(31, 'Rama Buffle', branches: [], sectionIds: [waingunga]),
          ],
          explos: [explo(3, 31, waingunga, 'undated', [])],
        ),
        more: {
          'DELETE /api/explos/3': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos/people/32');
      expect(find.text('Toutes les sections explorées.'), findsOneWidget);
      await press(tester, find.byTooltip('Retour'));
      await wholePage(tester);
      expect(pills(tester, card('Rama Buffle'))[2], 'Waingunga');
      await press(tester, card('Rama Buffle'));
      expect(
        find.text('Toutes les branches explorées ; reste Waingunga.'),
        findsOneWidget,
      );
      expect(find.text('Waingunga · à replanifier'), findsOneWidget);
      expect(
        find.text('Ses activités ont quitté le calendrier.'),
        findsOneWidget,
      );

      await press(tester, find.text('Retirer'));
      expect(
        find.textContaining('L’explo de Rama Buffle (Waingunga)'),
        findsOneWidget,
      );
      await press(tester, find.text('Annuler'));
      expect(asked.bodiesOf('DELETE /api/explos/3'), isEmpty);
      await press(tester, find.text('Retirer'));
      await press(tester, find.text('Retirer').last);
      expect(asked.bodiesOf('DELETE /api/explos/3'), hasLength(1));
    },
  );

  for (final linked in [true, false]) {
    testWidgets(
      'whoever leads no section reads why the page is closed to them${linked ? '' : ', or that their account is linked to no member'}',
      (tester) async {
        await pumpApp(
          tester,
          server(explos: () => page(reads: false, linked: linked)),
          user: chil,
          location: '/explos',
        );
        expect(
          find.textContaining(
            linked
                ? 'ouvertes aux animateurs, à la Route et au staff d’unité'
                : 'relié à aucun membre',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'who plans starts from the month’s meetings, weekends and camps, on a grid then in a list: each tells who explores which section there, the section in a pill of the colour of its branch, its bar says « Planifier », and the month turns to the next',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      expect(find.text('Envoyer en explo'), findsOneWidget);
      expect(find.text('octobre 2026'), findsOneWidget);
      expect(find.byTooltip('Grille du mois'), findsOneWidget);
      expect(listed(tester), [
        'Réunion 14-18 | 14-18',
        'Réunion Rangers | 14-18',
        'Réunion 14-18 | 14-18',
        'Réunion 14-18 | 14-18',
      ]);

      expect(
        find.descendant(
          of: find.byType(EventBar),
          matching: find.text('Planifier'),
        ),
        findsNWidgets(4),
      );

      /// « Meute (louveteaux) » for each section an activity of the list tells of.
      List<String> sent(int bar) => [
        for (final pill in tester.widgetList<SectionPill>(
          find.descendant(
            of: find.ancestor(
              of: find.byType(EventBar).at(bar),
              matching: find.byType(DayRow),
            ),
            matching: find.byType(SectionPill),
          ),
        ))
          '${pill.host.name} (${pill.host.branch.name})',
      ];

      expect(sent(0), ['Meute (louveteaux)']);
      expect(find.text('Messua Dulia, Rama Buffle'), findsOneWidget);
      expect(sent(1), isEmpty);
      expect(sent(2), ['Troupe (eclaireurs)']);
      expect(find.text('Rama Buffle'), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('Envoyer en explo')).dy,
        lessThan(tester.getTopLeft(find.text('Poste')).dy),
      );

      await press(tester, find.byTooltip('Mois suivant'));
      expect(find.text('novembre 2026'), findsOneWidget);
      expect(listed(tester), ['Réunion 14-18 | 14-18']);
      expect(find.byType(SectionPill), findsNothing);
      await press(tester, find.byTooltip('Mois suivant'));
      expect(
        find.text('Ni réunion, ni weekend, ni camp ce mois-ci.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'an activity opens on its sections, then on the pionniers to send to the one chosen, each with their totem, their year and the sections they explored: first those already sent to that section at the activity, then those who have none in the branch, then those who have none in the section, and last those sent to another section at the activity; they are searched by name and by totem',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.text('Planifier').last);
      expect(find.text('Envoyer en explo'), findsNWidgets(2));
      expect(find.text('dim. 25/10 · 14:00 – 18:00'), findsOneWidget);
      expect(
        [
          for (final chip in tester.widgetList<ChoiceChip>(
            find.byType(ChoiceChip),
          ))
            (chip.label as Text).data,
        ],
        ['Ribambelle', 'Meute', 'Waingunga', 'Troupe · 1'],
      );
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(enabled(tester, 'Enregistrer'), isFalse);

      await press(tester, chip('Waingunga'));
      expect(offered(tester), [
        'Ikki Porc-épic',
        'Messua Dulia',
        'Tabaqui Chacal',
        'Rama Buffle',
      ]);
      expect(
        tester
            .widget<NameWithTotem>(
              find.descendant(
                of: row('Rama Buffle'),
                matching: find.byType(NameWithTotem),
              ),
            )
            .totem,
        'Bison placide',
      );
      expect(
        find.descendant(
          of: row('Rama Buffle'),
          matching: find.text('1re année · à cette activité : Troupe'),
        ),
        findsOneWidget,
      );
      expect(pills(tester, row('Rama Buffle')), ['Meute ✓', 'Troupe …']);
      expect(pills(tester, row('Tabaqui Chacal')), ['Waingunga ✓']);
      expect(
        find.descendant(
          of: row('Ikki Porc-épic'),
          matching: find.text('2e année · aucune explo jusqu’ici'),
        ),
        findsOneWidget,
      );

      await press(tester, chip('Troupe · 1'));
      expect(offered(tester), [
        'Rama Buffle ✓',
        'Ikki Porc-épic',
        'Messua Dulia',
        'Tabaqui Chacal',
      ]);
      await press(tester, chip('Meute'));
      expect(offered(tester), [
        'Ikki Porc-épic',
        'Tabaqui Chacal',
        'Messua Dulia',
        'Rama Buffle',
      ]);

      final search = find.widgetWithText(
        TextField,
        'Rechercher par nom ou par totem',
      );
      await tester.enterText(search, 'bison');
      await tester.pumpAndSettle();
      expect(offered(tester), ['Rama Buffle']);
      await tester.enterText(search, 'dul mes');
      await tester.pumpAndSettle();
      expect(offered(tester), ['Messua Dulia']);
      await tester.enterText(search, 'kaa');
      await tester.pumpAndSettle();
      expect(find.text('Aucun pionnier ne correspond.'), findsOneWidget);
      await press(tester, find.byTooltip('Effacer'));
      expect(offered(tester), hasLength(4));
    },
  );

  testWidgets(
    'pionniers are ticked for a section, then for another, and saved together: each section counts those it takes in, a pionnier ticked for another section leaves the first, and one unticked no longer goes',
    (tester) async {
      final asked = server(
        more: {
          'PATCH /api/explos/activities/104': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.byType(EventBar).last);
      await press(tester, chip('Waingunga'));
      await press(tester, row('Ikki Porc-épic'));
      await press(tester, row('Messua Dulia'));
      expect(chip('Waingunga · 2'), findsOneWidget);
      expect(enabled(tester, 'Enregistrer'), isTrue);

      await press(tester, chip('Meute'));
      // Sent to the other meute a moment ago: where they stood in the list, and said so.
      expect(offered(tester)[0], 'Ikki Porc-épic');
      expect(
        find.descendant(
          of: row('Ikki Porc-épic'),
          matching: find.textContaining('à cette activité : Waingunga'),
        ),
        findsOneWidget,
      );
      await press(tester, row('Rama Buffle'));
      await press(tester, row('Messua Dulia'));
      expect(chip('Meute · 2'), findsOneWidget);
      expect(chip('Waingunga · 1'), findsOneWidget);
      expect(chip('Troupe'), findsOneWidget);
      await press(tester, row('Messua Dulia'));
      expect(chip('Meute · 1'), findsOneWidget);

      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/activities/104'), [
        {
          'pionniers': [
            {'personId': 31, 'sectionId': meute},
            {'personId': 32, 'sectionId': waingunga},
          ],
        },
      ]);
      expect(find.byType(CheckboxListTile), findsNothing);
    },
  );

  testWidgets(
    'an activity of a single section opens on its pionniers at once, and an explo the section wrote of that would lose its last activity is refused in words',
    (tester) async {
      final asked = server(
        more: {
          'PATCH /api/explos/activities/102': (_) => (200, {'ok': true}),
          'PATCH /api/explos/activities/101': (_) =>
              (409, {'error': 'explo_evaluated', 'name': 'Rama Buffle'}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.byType(EventBar).at(1));
      expect(find.byType(ChoiceChip), findsOneWidget);
      expect(offered(tester), hasLength(4));
      await press(tester, row('Tabaqui Chacal'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/activities/102'), [
        {
          'pionniers': [
            {'personId': 34, 'sectionId': troupe},
          ],
        },
      ]);

      await press(tester, find.byType(EventBar).first);
      await press(tester, chip('Meute · 2'));
      await press(tester, row('Rama Buffle'));
      await press(tester, find.text('Enregistrer'));
      expect(
        find.text(
          'La section a écrit son retour sur l’explo de Rama Buffle, qui n’a que cette activité : elle y reste tant que le retour est là.',
        ),
        findsOneWidget,
      );
      expect(asked.bodiesOf('PATCH /api/explos/activities/101'), [
        {
          'pionniers': [
            {'personId': 33, 'sectionId': meute},
          ],
        },
      ]);
    },
  );

  testWidgets(
    'who only reads has no calendar to plan from, and the feedback they may not read is only said to be written',
    (tester) async {
      await pumpApp(
        tester,
        server(
          explos: () => page(
            plans: false,
            explos: [
              explo(
                1,
                31,
                meute,
                'done',
                [meeting(101, '2026-10-04')],
                canPlan: false,
                evaluated: true,
              ),
            ],
          ),
        ),
        user: chil,
        location: '/explos',
      );
      await wholePage(tester);
      expect(find.text('Envoyer en explo'), findsNothing);
      expect(find.byType(EventBar), findsNothing);
      await press(tester, card('Rama Buffle'));
      expect(
        find.textContaining('La section a écrit son retour'),
        findsOneWidget,
      );
      expect(find.text('Écrire un retour'), findsNothing);
      expect(find.text('Modifier le retour'), findsNothing);
    },
  );

  testWidgets(
    'the animateurs of a section read first the pionniers it takes in, those to come and those it has yet to write of, the soonest first; they write how an explo went, change it, and it is saved as written',
    (tester) async {
      final asked = server(
        explos: () => page(
          plans: false,
          led: {meute},
          explos: [
            explo(
              1,
              31,
              meute,
              'done',
              [meeting(101, '2026-10-04')],
              canPlan: false,
              canEvaluate: true,
            ),
            explo(2, 32, meute, 'planned', [
              meeting(103, '2026-10-18'),
            ], canPlan: false),
            explo(3, 32, troupe, 'planned', [
              meeting(104, '2026-10-25'),
            ], canPlan: false),
            explo(
              4,
              32,
              meute,
              'done',
              [meeting(null, '2026-09-27')],
              canPlan: false,
              canEvaluate: true,
              feedback: {
                'text': 'Très bien.',
                'by': 'Raksha',
                'on': '2026-09-28',
              },
            ),
          ],
        ),
        more: {
          'PATCH /api/explos/1/feedback': (_) => (200, {'ok': true}),
          'PATCH /api/explos/4/feedback': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      final hosted = find.widgetWithText(Card, 'Rama Buffle · faite');
      expect(find.text('Meute accueille'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Meute accueille')).dy,
        lessThan(tester.getTopLeft(find.text('Poste')).dy),
      );
      expect(
        find.descendant(
          of: hosted,
          matching: find.text('Ikki Porc-épic · prévue'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.text('Rama Buffle · faite')).dy,
        lessThan(tester.getTopLeft(find.text('Ikki Porc-épic · prévue')).dy),
      );
      // Neither the explo in another section, nor the one already written of.
      for (final state in ['faite', 'prévue']) {
        expect(
          find.descendant(
            of: hosted,
            matching: find.textContaining(' · $state'),
          ),
          findsOneWidget,
        );
      }
      expect(find.text('Ikki Porc-épic · faite'), findsNothing);

      await press(tester, find.text('Écrire un retour').first);
      expect(find.text('Retour d’explo'), findsOneWidget);
      expect(find.text('Meute · dim. 04/10 · 14:00 – 18:00'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Comment ça s’est passé ?'),
        ' A mené un jeu.\nDoit oser prendre la parole. ',
      );
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/1/feedback'), [
        {'text': 'A mené un jeu.\nDoit oser prendre la parole.'},
      ]);

      // The one already written of is among the pionnier's explos.
      await press(tester, card('Ikki Porc-épic'));
      await press(tester, find.text('Modifier le retour'));
      expect(find.text('Très bien.'), findsNWidgets(2));
      expect(
        find.text('Enregistré vide, le retour est retiré.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Comment ça s’est passé ?'),
        '',
      );
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/4/feedback'), [
        {'text': ''},
      ]);
    },
  );

  testWidgets('a unit without pionniers says so, and a poste without any too', (
    tester,
  ) async {
    var postes = <Map<String, dynamic>>[];
    await pumpApp(
      tester,
      server(explos: () => {...page(explos: []), 'postes': postes}),
      user: chil,
      location: '/explos',
    );
    expect(
      find.text('L’unité n’a pas de section de pionniers cette année.'),
      findsOneWidget,
    );
    postes = [
      {'id': 25, 'name': 'Poste', 'plans': true, 'pionniers': []},
    ];
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(
      find.text('Aucun pionnier dans cette section cette année.'),
      findsOneWidget,
    );
  });
}
