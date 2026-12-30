import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/explos/explos_screen.dart';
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
  List<String> branches = const ['baladins', 'louveteaux', 'eclaireurs'],
  List<int> sectionIds = const [ribambelle, meute, waingunga, troupe],
}) => {
  'id': id,
  'name': name,
  'missing': {'branches': branches, 'sectionIds': sectionIds},
};

/// The explos as Chil, who leads the poste, reads them on 15 October 2026: Rama went to the
/// meute and goes to the troupe, Ikki has explored nothing yet.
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
                  pionnier(32, 'Ikki Porc-épic'),
                  pionnier(
                    31,
                    'Rama Buffle',
                    branches: ['baladins', 'eclaireurs'],
                    sectionIds: [ribambelle, waingunga, troupe],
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

Finder card(String name) => find.widgetWithText(Card, name);

/// The activities a dialog offers, « dim. 18/10 · 14:00 – 18:00 ✓ » for one that is chosen.
List<String> offered(WidgetTester tester) => [
  for (final tile in tester.widgetList<CheckboxListTile>(
    find.byType(CheckboxListTile),
  ))
    '${(tile.title! as Text).data}${tile.value! ? ' ✓' : ''}',
];

void main() {
  testWidgets(
    'each pionnier of a poste is listed with the sections that take pionniers in as pills, full once explored; what is left to explore is told, whole branches first, then sections; then their explos, with their meetings and what the section wrote',
    (tester) async {
      await pumpApp(tester, server(), user: chil, location: '/explos');
      await wholePage(tester);
      expect(find.text('Poste'), findsOneWidget);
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
        find.text(
          'Reste à explorer : les baladins, les louveteaux et les éclaireurs.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Reste à explorer : les baladins et les éclaireurs.'),
        findsOneWidget,
      );
      expect(find.text('Meute · faite'), findsOneWidget);
      expect(
        find.text('dim. 04/10 · 14:00 – 18:00 · Réunion 14-18'),
        findsOneWidget,
      );
      expect(find.text('Retour de Baloo, le 05/10/2026'), findsOneWidget);
      expect(
        find.text('À l’aise avec les louveteaux, a mené un jeu.'),
        findsOneWidget,
      );
      expect(find.text('Troupe · prévue'), findsOneWidget);
      expect(
        find.text('dim. 25/10 · 14:00 – 18:00 · Réunion 14-18'),
        findsOneWidget,
      );
      expect(find.text('Planifier une explo'), findsNWidgets(2));
      expect(find.text('Meute accueille'), findsNothing);
    },
  );

  testWidgets(
    'once every branch is explored the sections left are named, then nothing is left; an explo whose activities left the calendar is to plan again',
    (tester) async {
      await pumpApp(
        tester,
        server(
          explos: () => page(
            pionniers: [
              pionnier(32, 'Ikki Porc-épic', branches: [], sectionIds: []),
              pionnier(
                31,
                'Rama Buffle',
                branches: [],
                sectionIds: [waingunga],
              ),
            ],
            explos: [explo(3, 31, waingunga, 'undated', [])],
          ),
        ),
        user: chil,
        location: '/explos',
      );
      await wholePage(tester);
      expect(
        find.text('Toutes les branches explorées ; reste Waingunga.'),
        findsOneWidget,
      );
      expect(find.text('Toutes les sections explorées.'), findsOneWidget);
      expect(find.text('Waingunga · à replanifier'), findsOneWidget);
      expect(
        find.text('Ses activités ont quitté le calendrier.'),
        findsOneWidget,
      );
      expect(pills(tester, card('Rama Buffle'))[2], 'Waingunga');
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
    'who plans chooses a section, then among its activities to come in the calendar, those over apart, but those the pionnier is already at in another section; the explo is saved with the section and the activities chosen',
    (tester) async {
      final asked = server(
        more: {
          'POST /api/explos': (_) => (201, {'id': 3}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(
        tester,
        find.descendant(
          of: card('Rama Buffle'),
          matching: find.text('Planifier une explo'),
        ),
      );
      expect(find.text('Rama Buffle'), findsNWidgets(2));
      expect(
        find.text('Pas encore explorées : Ribambelle, Waingunga, Troupe.'),
        findsOneWidget,
      );
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(enabled(tester, 'Enregistrer'), isFalse);

      await press(tester, find.widgetWithText(ChoiceChip, 'Ribambelle'));
      expect(offered(tester), ['dim. 08/11 · 14:00 – 18:00']);
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.text('Activités passées'));
      expect(offered(tester), [
        'dim. 08/11 · 14:00 – 18:00',
        'dim. 27/09 · 14:00 – 18:00',
      ]);
      await press(tester, find.text('dim. 08/11 · 14:00 – 18:00'));
      await press(tester, find.text('dim. 27/09 · 14:00 – 18:00'));
      expect(enabled(tester, 'Enregistrer'), isTrue);

      // Another section: what was chosen for the first is not kept.
      await press(tester, find.widgetWithText(ChoiceChip, 'Waingunga'));
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.text('dim. 08/11 · 14:00 – 18:00'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/explos'), [
        {
          'personId': 31,
          'sectionId': waingunga,
          'activityIds': [105],
        },
      ]);
      expect(find.text('Planifier une explo'), findsNWidgets(2));
    },
  );

  testWidgets(
    'the meetings of an explo are changed among those of its section, the ones it holds ticked, and an activity the pionnier is at elsewhere is refused in words',
    (tester) async {
      var refuses = true;
      final asked = server(
        more: {
          'PATCH /api/explos/2': (_) => refuses
              ? (409, {'error': 'explo_meeting_taken'})
              : (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.byTooltip('Modifier l’explo').last);
      expect(find.text('Modifier l’explo'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(offered(tester), [
        'dim. 18/10 · 14:00 – 18:00 ✓',
        'dim. 25/10 · 14:00 – 18:00 ✓',
        'dim. 08/11 · 14:00 – 18:00',
      ]);
      await press(tester, find.text('dim. 18/10 · 14:00 – 18:00'));
      await press(tester, find.text('dim. 08/11 · 14:00 – 18:00'));
      await press(tester, find.text('Enregistrer'));
      expect(
        find.text(
          'Ce pionnier est déjà en explo dans une autre section à l’une de ces activités.',
        ),
        findsOneWidget,
      );
      refuses = false;
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/2').last, {
        'activityIds': [104, 105],
      });
      expect(find.text('Modifier l’explo'), findsNothing);
    },
  );

  testWidgets(
    'an activity an explo holds that the calendar no longer offers for explos, a meeting become a souper, stays among those to choose, ticked, and is saved with the others',
    (tester) async {
      final asked = server(
        explos: () => page(
          explos: [
            explo(2, 31, troupe, 'planned', [
              meeting(103, '2026-10-18'),
              meeting(
                110,
                '2026-10-24',
                startsAt: '18:30',
                endsAt: '22:00',
                title: 'Souper Rangers',
              ),
            ]),
          ],
        ),
        more: {
          'PATCH /api/explos/2': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.byTooltip('Modifier l’explo'));
      expect(offered(tester), [
        'dim. 18/10 · 14:00 – 18:00 ✓',
        'sam. 24/10 · 18:30 – 22:00 ✓',
        'dim. 25/10 · 14:00 – 18:00',
        'dim. 08/11 · 14:00 – 18:00',
      ]);
      await press(tester, find.text('dim. 25/10 · 14:00 – 18:00'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/explos/2'), [
        {
          'activityIds': [103, 110, 104],
        },
      ]);
    },
  );

  testWidgets(
    'an explo is deleted once confirmed, and the section’s feedback with it, which the question says',
    (tester) async {
      final asked = server(
        more: {
          'DELETE /api/explos/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: chil, location: '/explos');
      await wholePage(tester);
      await press(tester, find.byTooltip('Modifier l’explo').first);
      await press(tester, find.text('Supprimer cette explo'));
      expect(
        find.text(
          'L’explo de Rama Buffle et le retour que la section a écrit seront supprimés.',
        ),
        findsOneWidget,
      );
      await press(tester, find.text('Annuler').last);
      expect(asked.bodiesOf('DELETE /api/explos/1'), isEmpty);
      await press(tester, find.text('Supprimer cette explo'));
      await press(tester, find.text('Supprimer'));
      expect(asked.bodiesOf('DELETE /api/explos/1'), hasLength(1));
      expect(find.text('Modifier l’explo'), findsNothing);
    },
  );

  testWidgets(
    'who only reads plans nothing: no button, no pencil, and the feedback they may not read is only said to be written',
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
      expect(find.text('Planifier une explo'), findsNothing);
      expect(find.byTooltip('Modifier l’explo'), findsNothing);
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
      final hosted = card('Rama Buffle · faite');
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
    await tester.drag(find.byType(ListView), const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(
      find.text('Aucun pionnier dans cette section cette année.'),
      findsOneWidget,
    );
  });
}
