import 'dart:async';

import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/ui/dialogs.dart';
import 'package:admin_scouts/ui/explos/host_pill.dart';
import 'package:admin_scouts/ui/planning/month_grid.dart';
import 'package:admin_scouts/ui/planning/month_list.dart';
import 'package:admin_scouts/ui/schedule/schedule_texts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'camps_test.dart' as camps;
import 'support.dart';

final hathi = userJson(id: 5, name: 'Hathi', isAdmin: false, unitStaff: true);
final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

const sections = [
  {'id': 1, 'name': 'Baladins', 'branch': 'baladins', 'usual': true},
  {'id': 2, 'name': 'Meute', 'branch': 'louveteaux', 'usual': true},
  {'id': 3, 'name': 'Troupe', 'branch': 'eclaireurs', 'usual': true},
  {'id': 4, 'name': 'Staff d’unité', 'branch': 'staff', 'usual': false},
];

const templates = [
  {'id': 1, 'name': 'Grande réunion', 'startsAt': '09:30', 'endsAt': '17:00'},
  {'id': 2, 'name': 'Petite réunion', 'startsAt': '14:00', 'endsAt': '18:00'},
];

Map<String, dynamic> activity(
  int id,
  String fromDay, {
  String kind = 'meeting',
  String? toDay,
  String? startsAt = '14:00',
  String? endsAt = '18:00',
  String title = 'Réunion 14-18',
  bool draft = false,
  List<int> sectionIds = const [1, 2, 3],
  bool explo = false,
  List<Map<String, dynamic>> camps = const [],
}) => {
  'id': id,
  'kind': kind,
  'fromDay': fromDay,
  'toDay': toDay ?? fromDay,
  'startsAt': startsAt,
  'endsAt': endsAt,
  'title': title,
  'draft': draft,
  'sectionIds': sectionIds,
  'explo': explo,
  'camps': camps,
};

/// On 29 December 2026, in the scout year 2026-2027: a meeting and a weekend over, a meeting, a
/// council and a camp to come. [led]: the sections the member is an animateur of.
Map<String, dynamic> page({
  bool writes = false,
  bool reads = false,
  List<int> led = const [],
  int year = 2026,
  bool drafts = false,
  List<Map<String, dynamic>>? activities,
  List<Map<String, dynamic>> beside = const [],
  Map<String, dynamic> agenda = const {
    'linked': true,
    'receives': true,
    'due': 0,
    'failed': false,
  },
}) => {
  'writes': writes,
  'reads': reads,
  'today': '2026-12-29',
  'year': year,
  'drafts': drafts,
  'years': [2026, 2025],
  'sections': [
    for (final s in sections) {...s, 'led': led.contains(s['id'])},
  ],
  'templates': templates,
  'activities':
      activities ??
      [
        activity(1, '2026-10-04'),
        activity(
          2,
          '2026-10-16',
          kind: 'weekend',
          toDay: '2026-10-18',
          startsAt: null,
          endsAt: null,
          title: 'Weekend de Toussaint',
        ),
        activity(
          3,
          '2027-01-10',
          startsAt: '09:30',
          endsAt: '17:00',
          title: 'Réunion 9h30-17',
        ),
        activity(
          4,
          '2027-07-01',
          kind: 'camp',
          toDay: '2027-07-10',
          startsAt: '10:00',
          endsAt: '09:00',
          title: 'Grand camp (Meute)',
          sectionIds: [2],
        ),
      ],
  'councils': year == 2026
      ? [
          {
            'day': '2027-01-20',
            'startsAt': '20:00',
            'endsAt': '22:30',
            'place': 'Local du SU',
          },
        ]
      : [],
  'beside': {'activities': beside, 'councils': const []},
  'agenda': agenda,
};

FakeServer server({
  Map<String, dynamic> Function()? schedule,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/schedule': (_) => (200, (schedule ?? page)()),
  ...more,
});

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String typedTitle(WidgetTester tester) => tester
    .widget<TextField>(
      find.widgetWithText(TextField, 'Texte dans Google Agenda'),
    )
    .controller!
    .text;

void main() {
  testWidgets(
    'a member reads the schedule of the scout year under way: what is to come month by month, a council of the CU « Pour les staffs » among it, then what is over, month by month too, the last first; another year is a chip away, and nothing can be changed',
    (tester) async {
      final fake = server(
        schedule: () {
          final read = page();
          return {
            ...read,
            'activities': [
              ...read['activities'] as List,
              activity(5, '2026-11-08', title: 'Réunion 9-17'),
            ],
          };
        },
      );
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await wholePage(tester);
      expect(find.text('janvier 2027'), findsOneWidget);
      expect(find.text('Réunion 9h30-17'), findsOneWidget);
      expect(find.text('dim. 10/01 · 09:30 – 17:00'), findsOneWidget);
      expect(find.text('Pour les staffs, CU'), findsOneWidget);
      expect(
        find.text('mer. 20/01 · 20:00 – 22:30 · Local du SU'),
        findsOneWidget,
      );
      expect(find.text('juillet 2027'), findsOneWidget);
      expect(
        find.text('du jeu. 01/07 à 10:00 au sam. 10/07 à 09:00 · Meute'),
        findsOneWidget,
      );
      expect(find.text('Déjà passé'), findsOneWidget);
      expect(find.text('du ven. 16/10 au dim. 18/10'), findsOneWidget);
      final over = [
        for (final text in [
          'Déjà passé',
          'novembre 2026',
          'Réunion 9-17',
          'octobre 2026',
          'Weekend de Toussaint',
          'Réunion 14-18',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(over, [...over]..sort());
      expect(find.text('Ajouter une activité'), findsNothing);
      expect(find.byType(PopupMenuButton<Object>), findsNothing);
      expect(
        find.byTooltip('Actions pour Réunion 14-18 du 04/10/2026'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'the scout years take one line of a narrow phone: the arrows turn from one to the next, as fast as they are touched, up to the last on each side, and « Année en cours » comes back',
    (tester) async {
      var read = 2026;
      final fake = server(
        schedule: () => {
          ...page(year: read, activities: []),
          'years': [2027, 2026, 2025, 2024, 2023],
        },
      );
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await tester.binding.setSurfaceSize(const Size(320, 640));
      await tester.pumpAndSettle();
      expect(find.text('2026-2027'), findsOneWidget);
      expect(find.text('Année en cours'), findsNothing);

      final before = find.byTooltip('Année précédente');
      final slow = fake.holding = Completer();
      read = 2025;
      await tester.tap(before);
      await tester.pump();
      expect(find.text('2025-2026'), findsOneWidget);
      fake.holding = null;
      read = 2024;
      await tester.tap(before);
      await tester.pumpAndSettle();
      slow.complete();
      await tester.pumpAndSettle();
      expect(fake.requests.last.query, {'year': '2024'});
      expect(
        find.text('Rien n’est planifié en 2024-2025 pour l’instant.'),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('Année en cours')).dy,
        tester.getCenter(find.text('2024-2025')).dy,
      );

      read = 2023;
      await press(tester, before);
      final asked = fake.requests.length;
      await press(tester, before);
      expect(fake.requests, hasLength(asked));

      read = 2026;
      await press(tester, find.text('Année en cours'));
      expect(fake.requests.last.query, {'year': '2026'});
      expect(find.text('Année en cours'), findsNothing);

      fake.offline = true;
      await press(tester, find.byTooltip('Année suivante'));
      expect(find.text('2027-2028'), findsOneWidget);
      expect(find.textContaining('Rien n’est planifié'), findsNothing);
    },
  );

  testWidgets(
    'an administrator adds a scout year from the schedule, which then turns to it; the unit staff finds no way to the years',
    (tester) async {
      var years = [
        {
          'id': 1,
          'startYear': 2026,
          'current': true,
          'activities': 0,
          'members': 6,
        },
      ];
      var read = 2026;
      Map<String, dynamic> schedule() => {
        ...page(writes: true, year: read, activities: []),
        'years': [for (final y in years) y['startYear']],
      };
      final admin = userJson();
      final fake = server(
        schedule: schedule,
        more: {
          'GET /api/me': (_) => (200, {'user': admin}),
          'GET /api/admin/years': (_) => (200, {'years': years}),
          'POST /api/admin/years': (body) {
            years = [
              {
                'id': 2,
                'startYear': body['startYear'] as int,
                'current': false,
                'activities': 0,
                'members': 0,
              },
              ...years,
            ];
            return (201, years.first);
          },
        },
      );
      await pumpApp(tester, fake, user: admin, location: '/schedule');
      await wholePage(tester);
      expect(find.byTooltip('Année suivante'), findsNothing);
      await press(tester, find.byTooltip('Années scoutes'));
      await press(tester, find.text('Nouvelle année scoute'));
      await press(tester, find.text('Ajouter'));
      expect(find.text('Année scoute 2027-2028'), findsOneWidget);
      await press(tester, find.byTooltip('Retour'));
      expect(find.text('Ajouter une activité'), findsOneWidget);
      read = 2027;
      await press(tester, find.byTooltip('Année suivante'));
      expect(fake.requests.last.query, {'year': '2027'});
      expect(find.text('2027-2028'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        server(schedule: schedule),
        user: hathi,
        location: '/schedule',
      );
      await wholePage(tester);
      expect(find.text('Ajouter une activité'), findsOneWidget);
      expect(find.byTooltip('Années scoutes'), findsNothing);
    },
  );

  /// « Réunion 14-18 | 14:00 – 18:00 » for each bar under the grid.
  List<String> bars(WidgetTester tester) => [
    for (final bar in tester.widgetList<EventBar>(find.byType(EventBar)))
      '${bar.title} | ${bar.detail}',
  ];

  testWidgets(
    'the schedule is also read a month at a time, on a grid then in a list: September is of the scout year that ends and of the one that starts, October opens the next and August the one before, up to the last September, and another year opens on the same month',
    (tester) async {
      var read = page();
      final fake = server(schedule: () => read);
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await wholePage(tester);
      expect(find.byType(MonthGrid), findsNothing);
      await press(tester, find.byTooltip('Grille du mois'));
      expect(find.byType(MonthGrid), findsOneWidget);
      expect(find.text('décembre 2026'), findsOneWidget);
      expect(find.text('Rien de prévu ce mois-ci.'), findsOneWidget);
      expect(find.text('Déjà passé'), findsNothing);

      await press(tester, find.byTooltip('Mois suivant'));
      expect(bars(tester), [
        'Réunion 9h30-17 | 09:30 – 17:00',
        'Pour les staffs, CU | 20:00 – 22:30 · Local du SU',
      ]);
      await press(tester, find.byType(EventBar).first);
      expect(find.text('Modifier'), findsNothing);

      for (var month = 1; month < 5; month++) {
        await press(tester, find.byTooltip('Mois précédent'));
      }
      expect(find.text('septembre 2026'), findsOneWidget);
      final before = page(
        year: 2025,
        activities: [activity(6, '2026-08-02', title: 'Réunion d’été')],
        beside: [activity(7, '2026-09-06', title: 'Journée de passages')],
      );
      read = before;
      await press(tester, find.byTooltip('Mois précédent'));
      expect(fake.requests.last.query, {'year': '2025'});
      expect(find.text('août 2026'), findsOneWidget);
      expect(find.text('2025-2026'), findsOneWidget);
      expect(bars(tester), ['Réunion d’été | 14:00 – 18:00']);

      var asked = fake.requests.length;
      await press(tester, find.byTooltip('Mois suivant'));
      expect(find.text('septembre 2026'), findsOneWidget);
      expect(find.text('2025-2026'), findsOneWidget);
      expect(bars(tester), ['Journée de passages | 14:00 – 18:00']);
      expect(fake.requests, hasLength(asked));
      await press(tester, find.byTooltip('Liste de l’année'));
      expect(find.text('Journée de passages'), findsNothing);
      await press(tester, find.byTooltip('Grille du mois'));

      read = page();
      await press(tester, find.byTooltip('Mois suivant'));
      expect(fake.requests.last.query, {'year': '2026'});
      expect(find.text('octobre 2026'), findsOneWidget);
      expect(find.text('2026-2027'), findsOneWidget);

      read = before;
      await press(tester, find.byTooltip('Année précédente'));
      expect(find.text('octobre 2025'), findsOneWidget);
      read = page();
      await press(tester, find.byTooltip('Année suivante'));
      for (var month = 10; month < 21; month++) {
        await press(tester, find.byTooltip('Mois suivant'));
      }
      expect(find.text('septembre 2027'), findsOneWidget);
      expect(find.text('2026-2027'), findsOneWidget);
      asked = fake.requests.length;
      await press(tester, find.byTooltip('Mois suivant'));
      expect(find.text('septembre 2027'), findsOneWidget);
      expect(fake.requests, hasLength(asked));

      await press(tester, find.byTooltip('Liste de l’année'));
      expect(find.byType(MonthGrid), findsNothing);
      expect(find.text('Déjà passé'), findsOneWidget);
    },
  );

  testWidgets(
    'a month of another scout year that cannot be read says so, not that nothing is planned in it',
    (tester) async {
      final fake = server();
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.byTooltip('Grille du mois'));
      fake.offline = true;
      await press(tester, find.byTooltip('Année précédente'));
      expect(find.text('décembre 2025'), findsOneWidget);
      expect(find.text('Rien de prévu ce mois-ci.'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets(
    'under the grid, a tap on an activity offers the unit staff to change it or to delete it, and a draft is said to be one',
    (tester) async {
      final fake = server(
        schedule: () => page(
          writes: true,
          activities: [
            activity(8, '2026-12-06'),
            activity(9, '2026-12-13', title: 'Réunion à publier', draft: true),
          ],
        ),
        more: {
          'DELETE /api/schedule/activities/8': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.byTooltip('Grille du mois'));
      expect(bars(tester), [
        'Réunion 14-18 | 14:00 – 18:00',
        'Réunion à publier | Brouillon · 14:00 – 18:00',
      ]);
      expect(find.text('Modifier'), findsNothing);
      await press(tester, find.byType(EventBar).first);
      await press(tester, find.text('Modifier'));
      expect(typedTitle(tester), 'Réunion 14-18');
      await press(tester, find.byTooltip('Annuler'));
      await press(tester, find.text('Supprimer'));
      await press(tester, find.widgetWithText(FilledButton, 'Supprimer'));
      expect(
        fake.requests.where(
          (r) => r.route == 'DELETE /api/schedule/activities/8',
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'the unit staff plans a meeting on each of the days it touches, at the hours of a template, for the sections of the animés: the text for Google Agenda follows the hours, and the template is marked while they are its own',
    (tester) async {
      final fake = server(
        schedule: () => page(writes: true),
        more: {
          'POST /api/schedule/activities': (_) => (201, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      expect(find.text('Horaires types'), findsNothing);
      await press(tester, find.text('Ajouter une activité'));
      expect(typedTitle(tester), 'Réunion 9h30-17');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enregistrer'),
            )
            .onPressed,
        isNull,
      );
      List<String> marked() => [
        for (final chip in tester.widgetList<ChoiceChip>(
          find.ancestor(
            of: find.textContaining('réunion · '),
            matching: find.byType(ChoiceChip),
          ),
        ))
          if (chip.selected) (chip.label as Text).data!,
      ];
      expect(marked(), ['Grande réunion · 9h30-17']);
      await press(tester, find.text('Petite réunion · 14-18'));
      expect(typedTitle(tester), 'Réunion 14-18');
      expect(marked(), ['Petite réunion · 14-18']);
      tester
          .widget<HourButton>(find.byType(HourButton).last)
          .onPicked(const TimeOfDay(hour: 17, minute: 0));
      await tester.pumpAndSettle();
      expect(typedTitle(tester), 'Réunion 14-17');
      expect(marked(), isEmpty);
      await press(tester, find.text('Petite réunion · 14-18'));
      await press(tester, find.byTooltip('Mois suivant'));
      expect(find.text('janvier 2027'), findsWidgets);
      await press(tester, find.widgetWithText(TextButton, '17'));
      await press(tester, find.widgetWithText(TextButton, '24'));
      await press(tester, find.widgetWithText(TextButton, '31'));
      await press(tester, find.widgetWithText(FilledButton, '24'));
      expect(find.text('2 réunions : dim. 17/01, dim. 31/01'), findsOneWidget);
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('POST /api/schedule/activities'), [
        {
          'kind': 'meeting',
          'startsAt': '14:00',
          'endsAt': '18:00',
          'title': 'Réunion 14-18',
          'sectionIds': [1, 2, 3],
          'periods': [
            {'fromDay': '2027-01-17', 'toDay': '2027-01-17'},
            {'fromDay': '2027-01-31', 'toDay': '2027-01-31'},
          ],
        },
      ]);
    },
  );

  testWidgets(
    'the days of the meetings are first chosen in the month the schedule shows, in the scout year to come too',
    (tester) async {
      var read = page(writes: true);
      final fake = server(
        schedule: () => {
          ...read,
          'years': [2027, 2026, 2025],
        },
        more: {
          'POST /api/schedule/activities': (_) => (201, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.byTooltip('Grille du mois'));
      read = page(writes: true, year: 2027, activities: []);
      await press(tester, find.byTooltip('Année suivante'));
      await press(tester, find.byTooltip('Mois précédent'));
      expect(find.text('novembre 2027'), findsOneWidget);
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.widgetWithText(TextButton, '14'));
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('POST /api/schedule/activities').single['periods'], [
        {'fromDay': '2027-11-14', 'toDay': '2027-11-14'},
      ]);
    },
  );

  testWidgets(
    'the unit staff adds an activity of whole days for the sections it chooses, under the text proposed for them or its own, which stays as written',
    (tester) async {
      final fake = server(
        schedule: () => page(writes: true),
        more: {
          'POST /api/schedule/activities': (_) => (201, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Weekend'));
      expect(typedTitle(tester), 'Weekend');
      expect(find.text('Dernier jour'), findsOneWidget);
      await press(tester, find.widgetWithText(FilterChip, 'Troupe'));
      expect(typedTitle(tester), 'Weekend (sauf Troupe)');
      await press(tester, find.widgetWithText(FilterChip, 'Staff d’unité'));
      expect(typedTitle(tester), 'Weekend (Baladins, Meute et Staff d’unité)');
      await tester.enterText(
        find.widgetWithText(TextField, 'Texte dans Google Agenda'),
        'Weekend de Pâques',
      );
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithText(FilterChip, 'Troupe'));
      expect(typedTitle(tester), 'Weekend de Pâques');
      expect(
        find.text('Remettre « Weekend (avec Staff d’unité) »'),
        findsOneWidget,
      );
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('POST /api/schedule/activities'), [
        {
          'kind': 'weekend',
          'startsAt': null,
          'endsAt': null,
          'title': 'Weekend de Pâques',
          'sectionIds': [1, 2, 3, 4],
          'periods': [
            {'fromDay': '2026-12-29', 'toDay': '2026-12-29'},
          ],
        },
      ]);
    },
  );

  testWidgets(
    'an activity of another kind has no text until the unit staff names it, and a section at least',
    (tester) async {
      final fake = server(schedule: () => page(writes: true));
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Autre'));
      expect(typedTitle(tester), '');
      bool saves() =>
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Enregistrer'),
              )
              .onPressed !=
          null;
      expect(saves(), isFalse);
      await tester.enterText(
        find.widgetWithText(TextField, 'Texte dans Google Agenda'),
        'Veillée de Noël',
      );
      await tester.pumpAndSettle();
      expect(saves(), isTrue);
      for (final name in ['Baladins', 'Meute', 'Troupe']) {
        await press(tester, find.widgetWithText(FilterChip, name));
      }
      expect(find.text('Choisis au moins une section.'), findsOneWidget);
      expect(saves(), isFalse);
    },
  );

  testWidgets(
    'the unit staff changes an activity, whose own text stays while the one proposed follows its hours, and deletes one',
    (tester) async {
      final fake = server(
        schedule: () => page(writes: true),
        more: {
          'PATCH /api/schedule/activities/3': (_) => (200, {'ok': true}),
          'PATCH /api/schedule/activities/2': (_) => (200, {'ok': true}),
          'DELETE /api/schedule/activities/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(
        tester,
        find.byTooltip('Actions pour Réunion 9h30-17 du 10/01/2027'),
      );
      await press(tester, find.text('Modifier'));
      await press(tester, find.text('Petite réunion · 14-18'));
      expect(typedTitle(tester), 'Réunion 14-18');
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('PATCH /api/schedule/activities/3'), [
        {
          'kind': 'meeting',
          'startsAt': '14:00',
          'endsAt': '18:00',
          'title': 'Réunion 14-18',
          'sectionIds': [1, 2, 3],
          'fromDay': '2027-01-10',
          'toDay': '2027-01-10',
        },
      ]);

      await press(
        tester,
        find.byTooltip('Actions pour Weekend de Toussaint du 16/10/2026'),
      );
      await press(tester, find.text('Modifier'));
      await press(tester, find.widgetWithText(FilterChip, 'Baladins'));
      expect(typedTitle(tester), 'Weekend de Toussaint');
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('PATCH /api/schedule/activities/2').single, {
        'kind': 'weekend',
        'startsAt': null,
        'endsAt': null,
        'title': 'Weekend de Toussaint',
        'sectionIds': [2, 3],
        'fromDay': '2026-10-16',
        'toDay': '2026-10-18',
      });

      await press(
        tester,
        find.byTooltip('Actions pour Réunion 14-18 du 04/10/2026'),
      );
      await press(tester, find.text('Supprimer'));
      expect(
        find.text(
          'dim. 04/10 · 14:00 – 18:00. L’activité quitte le calendrier et Google Agenda.',
        ),
        findsOneWidget,
      );
      await press(tester, find.widgetWithText(FilledButton, 'Supprimer'));
      expect(
        fake.requests.where(
          (r) => r.route == 'DELETE /api/schedule/activities/1',
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'the unit staff keeps the meeting templates: from the form of a meeting, it adds one under a name, offered there at once, and deletes another',
    (tester) async {
      final kept = [...templates];
      final fake = server(
        schedule: () => {...page(writes: true), 'templates': kept},
        more: {
          'POST /api/schedule/templates': (_) {
            kept.add({
              'id': 3,
              'name': 'Réunion du soir',
              'startsAt': '19:00',
              'endsAt': '21:00',
            });
            return (201, {'ok': true});
          },
          'DELETE /api/schedule/templates/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.text('Gérer'));
      expect(find.text('de 09:30 à 17:00'), findsOneWidget);
      await press(tester, find.text('Ajouter un horaire type'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Nom'),
        'Réunion du soir',
      );
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer').last);
      expect(fake.bodiesOf('POST /api/schedule/templates'), [
        {'name': 'Réunion du soir', 'startsAt': '14:00', 'endsAt': '18:00'},
      ]);
      await press(tester, find.byTooltip('Supprimer Grande réunion'));
      expect(
        fake.requests.where(
          (r) => r.route == 'DELETE /api/schedule/templates/1',
        ),
        hasLength(1),
      );
      await press(tester, find.byTooltip('Fermer'));
      await press(tester, find.text('Réunion du soir · 19-21'));
      expect(typedTitle(tester), 'Réunion 19-21');
      await press(tester, find.widgetWithText(ChoiceChip, 'Weekend'));
      expect(find.text('Gérer'), findsNothing);
    },
  );

  testWidgets(
    'the unit staff adds a souper and a « Veillée de Noël », each on one day; the souper goes by the name of its section',
    (tester) async {
      final fake = server(
        schedule: () => page(writes: true),
        more: {
          'POST /api/schedule/activities': (_) => (201, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Souper'));
      expect(typedTitle(tester), 'Souper');
      expect(find.text('Dernier jour'), findsNothing);
      await press(tester, find.widgetWithText(FilterChip, 'Baladins'));
      await press(tester, find.widgetWithText(FilterChip, 'Meute'));
      expect(typedTitle(tester), 'Souper Troupe');
      await press(tester, find.text('Enregistrer'));
      await press(tester, find.text('Ajouter une activité'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Veillée de Noël'));
      expect(typedTitle(tester), 'Veillée de Noël');
      await press(tester, find.text('Enregistrer'));
      expect(
        [
          for (final b in fake.bodiesOf('POST /api/schedule/activities'))
            [b['kind'], b['title'], b['sectionIds'], b['startsAt']],
        ],
        [
          [
            'souper',
            'Souper Troupe',
            [3],
            null,
          ],
          [
            'christmas',
            'Veillée de Noël',
            [1, 2, 3],
            null,
          ],
        ],
      );
    },
  );

  testWidgets(
    'a souper Google Agenda ends past midnight keeps its last day, and one until midnight its hour, when the unit staff changes them',
    (tester) async {
      final fake = server(
        schedule: () => page(
          writes: true,
          activities: [
            activity(
              1,
              '2027-02-20',
              kind: 'souper',
              toDay: '2027-02-21',
              startsAt: '18:30',
              endsAt: '00:30',
              title: 'Souper Meute',
              sectionIds: [2],
            ),
            activity(
              2,
              '2027-03-13',
              kind: 'souper',
              startsAt: '18:30',
              endsAt: '00:00',
              title: 'Souper Troupe',
              sectionIds: [3],
            ),
          ],
        ),
        more: {
          for (final id in [1, 2])
            'PATCH /api/schedule/activities/$id': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      for (final (id, tooltip, toDay, endsAt) in [
        (1, 'Actions pour Souper Meute du 20/02/2027', '2027-02-21', '00:30'),
        (2, 'Actions pour Souper Troupe du 13/03/2027', '2027-03-13', '00:00'),
      ]) {
        await press(tester, find.byTooltip(tooltip));
        await press(tester, find.text('Modifier'));
        await press(tester, find.text('Enregistrer'));
        final sent = fake.bodiesOf('PATCH /api/schedule/activities/$id').single;
        expect([sent['toDay'], sent['endsAt']], [toDay, endsAt]);
      }
    },
  );

  testWidgets(
    'the unit staff reads why Google Agenda is not the same as the schedule: no calendar linked, one linked to be read only, changes it has yet to receive, or Google not answering',
    (tester) async {
      var agenda = {
        'linked': false,
        'receives': false,
        'due': 3,
        'failed': false,
      };
      final fake = server(schedule: () => page(writes: true, agenda: agenda));
      Future<void> open() async {
        await tester.pumpWidget(const SizedBox());
        await pumpApp(tester, fake, user: hathi, location: '/schedule');
        await wholePage(tester);
      }

      await open();
      expect(
        find.textContaining('synchronisé avec aucun Google Agenda'),
        findsOneWidget,
      );
      agenda = {'linked': true, 'receives': false, 'due': 3, 'failed': false};
      await open();
      expect(
        find.textContaining('relié pour être lu seulement'),
        findsOneWidget,
      );
      agenda = {'linked': true, 'receives': true, 'due': 3, 'failed': false};
      await open();
      expect(
        find.text('3 changements ne sont pas encore dans Google Agenda.'),
        findsOneWidget,
      );
      agenda = {'linked': true, 'receives': true, 'due': 0, 'failed': false};
      await open();
      expect(find.textContaining('Google Agenda'), findsNothing);
      agenda = {'linked': true, 'receives': true, 'due': 0, 'failed': true};
      await open();
      expect(
        find.textContaining('Google Agenda n’a pas pu être lu'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the unit staff reads that the scout year to come is a draft, each of its activities marked « Brouillon », and publishes it: the activities are then as the others, and nothing tells of a draft any more',
    (tester) async {
      var published = false;
      final fake = server(
        schedule: () => page(
          writes: true,
          year: 2027,
          drafts: !published,
          activities: [
            activity(5, '2027-10-03', draft: !published),
            activity(6, '2027-10-10', draft: !published),
          ],
        ),
        more: {
          'POST /api/schedule/published': (_) {
            published = true;
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      expect(find.textContaining('2027-2028 est en brouillon'), findsOneWidget);
      expect(
        find.text('Brouillon · dim. 03/10 · 14:00 – 18:00'),
        findsOneWidget,
      );
      await press(tester, find.text('Publier 2027-2028'));
      expect(
        find.text(
          'Les 2 activités en brouillon deviennent visibles par tous les membres et passent dans l’agenda des réunions. Ce que tu planifies ensuite pour 2027-2028 est publié directement.',
        ),
        findsOneWidget,
      );
      await press(tester, find.widgetWithText(FilledButton, 'Publier'));
      expect(fake.bodiesOf('POST /api/schedule/published'), [
        {'year': 2027},
      ]);
      expect(find.text('dim. 03/10 · 14:00 – 18:00'), findsOneWidget);
      expect(find.textContaining('rouillon'), findsNothing);
      expect(find.text('Publier 2027-2028'), findsNothing);
    },
  );

  testWidgets(
    'a draft left in a year that is not one, an event added by hand to the calendar of the drafts, is told to the unit staff, who publishes it',
    (tester) async {
      final fake = server(
        schedule: () => page(
          writes: true,
          activities: [
            activity(1, '2027-01-10'),
            activity(2, '2027-01-17', draft: true),
          ],
        ),
        more: {
          'POST /api/schedule/published': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      expect(
        find.text(
          '1 activité est en brouillon : seuls le staff d’unité et les administrateurs la voient, jusqu’à ce qu’elle soit publiée.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Brouillon · '), findsOneWidget);
      await press(tester, find.text('Publier le brouillon'));
      expect(
        find.text(
          'L’activité en brouillon devient visible par tous les membres et passe dans l’agenda des réunions.',
        ),
        findsOneWidget,
      );
      await press(tester, find.widgetWithText(FilledButton, 'Publier'));
      expect(fake.bodiesOf('POST /api/schedule/published'), [
        {'year': 2026},
      ]);
    },
  );

  final january = activity(
    3,
    '2027-01-10',
    startsAt: '09:30',
    endsAt: '17:00',
    title: 'Réunion 9h30-17',
    explo: true,
  );
  final toussaint = activity(
    2,
    '2026-10-16',
    kind: 'weekend',
    toDay: '2026-10-18',
    startsAt: null,
    endsAt: null,
    title: 'Weekend de Toussaint',
  );

  /// What the meute, the section 2, has of an activity of the schedule, as its animateurs read it.
  Map<String, dynamic> campOfMeute({
    int id = 7,
    String name = 'Réunion 9h30-17',
    String fromDay = '2027-01-10',
    String? toDay,
    int scheduleActivityId = 3,
    List<Map<String, dynamic>> activities = const [],
    List<Map<String, dynamic>> inCharge = const [],
  }) => {
    ...camps.planning(
      of: camps.camp(
        id: id,
        name: name,
        place: null,
        fromDay: fromDay,
        toDay: toDay ?? fromDay,
        sectionIds: [2],
        scheduleActivityId: scheduleActivityId,
      ),
      activities: activities,
      inCharge: inCharge,
    ),
    'sections': [
      for (final s in sections)
        {
          'id': s['id'],
          'name': s['name'],
          'branch': s['branch'],
          'led': s['id'] == 2,
        },
    ],
  };

  testWidgets(
    'an activity pionniers explore a section at says « Explo », in the year and in the month; a meeting opens on its page: the pionniers who come, those of the member’s section first, then for that section the animateurs in charge and its activities, planned as in a camp',
    (tester) async {
      Map<String, dynamic>? made;
      final fake = server(
        schedule: () => page(
          reads: true,
          led: [2],
          activities: [january, activity(8, '2027-01-17')],
        ),
        more: {
          'GET /api/schedule/activities/3': (_) => (
            200,
            {
              'today': '2026-12-29',
              'activity': january,
              'sections': [
                for (final s in sections.take(3)) {...s, 'led': s['id'] == 2},
              ],
              'explorers': [
                {'sectionId': 1, 'name': 'Ikki Porc-épic', 'totem': null},
                {
                  'sectionId': 2,
                  'name': 'Rama Buffle',
                  'totem': 'Bison placide',
                },
              ],
              'plans': [
                {
                  'sectionId': 2,
                  'leaders': [camps.balooOurs, camps.rakshaLouve],
                  'camp': made,
                },
              ],
            },
          ),
          'POST /api/schedule/activities/3/camps': (_) {
            made ??= campOfMeute();
            return (200, {'id': 7});
          },
          'POST /api/camps/7/activities': (body) {
            made = campOfMeute(
              activities: [
                camps.activity(
                  1,
                  body['title'] as String,
                  body['startsAt'] as String,
                  day: body['day'] as String,
                  endsAt: body['endsAt'] as String?,
                ),
              ],
            );
            return (201, {'id': 1});
          },
          'PATCH /api/camps/7/leaders': (_) {
            made = {
              ...made!,
              'inCharge': [camps.rakshaLouve],
            };
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await wholePage(tester);
      expect(find.byType(ExploPill), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Réunion 9h30-17'),
          matching: find.text('Explo'),
        ),
        findsOneWidget,
      );

      await press(tester, find.byTooltip('Grille du mois'));
      await press(tester, find.byTooltip('Mois suivant'));
      expect(
        [
          for (final bar in tester.widgetList<EventBar>(find.byType(EventBar)))
            (bar.title, bar.trailing is ExploPill),
        ],
        [
          ('Réunion 9h30-17', true),
          ('Réunion 14-18', false),
          ('Pour les staffs, CU', false),
        ],
      );
      await press(tester, find.byType(EventBar).first);

      expect(find.text('dim. 10/01 · 09:30 – 17:00'), findsOneWidget);
      expect(find.text('Pour Baladins, Meute et Troupe'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Explos'), lessThan(top('Rama Buffle · Bison placide')));
      expect(
        top('Rama Buffle · Bison placide'),
        lessThan(top('Ikki Porc-épic')),
      );
      expect(top('Ikki Porc-épic'), lessThan(top('Animateurs en charge')));
      expect(find.text('Pas encore choisis'), findsOneWidget);
      expect(find.text('Rien n’est encore prévu.'), findsOneWidget);
      expect(find.byType(ChoiceChip), findsNothing);

      await press(tester, find.text('Ajouter une activité'));
      expect(fake.bodiesOf('POST /api/schedule/activities/3/camps'), [
        {'sectionId': 2},
      ]);
      expect(find.text('Jour'), findsNothing);
      await tester.enterText(camps.field('Activité'), 'Grand jeu');
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithText(FilterChip, 'Fraternité'));
      await press(tester, find.text('Enregistrer'));
      final [planned] = fake.bodiesOf('POST /api/camps/7/activities');
      expect(
        [planned['day'], planned['title'], planned['values']],
        [
          '2027-01-10',
          'Grand jeu',
          ['fraternity'],
        ],
      );
      expect(find.text('Rien n’est encore prévu.'), findsNothing);
      await press(tester, find.text('Grand jeu'));
      expect(find.textContaining('les participants'), findsNothing);
      await press(tester, find.byTooltip('Fermer'));

      await press(
        tester,
        find.byTooltip('Choisir les animateurs en charge : Meute'),
      );
      await press(tester, find.widgetWithText(FilterChip, 'Raksha Louve'));
      await press(tester, find.text('Enregistrer'));
      expect(fake.bodiesOf('PATCH /api/camps/7/leaders'), [
        {
          'leaderIds': [12],
        },
      ]);
      expect(
        fake.bodiesOf('POST /api/schedule/activities/3/camps'),
        hasLength(1),
      );
      expect(find.text('Raksha Louve'), findsOneWidget);
    },
  );

  testWidgets(
    'who plans for several sections of a meeting reads what one of them plans at a time, their own first, and chooses another among the sections',
    (tester) async {
      final fake = server(
        more: {
          'GET /api/schedule/activities/3': (_) => (
            200,
            {
              'today': '2026-12-29',
              'activity': january,
              'sections': [
                for (final s in sections.take(3)) {...s, 'led': s['id'] == 2},
              ],
              'explorers': const <Object>[],
              'plans': [
                for (final id in [1, 2, 3])
                  {
                    'sectionId': id,
                    'leaders': [camps.balooOurs],
                    'camp': id == 3
                        ? campOfMeute(
                            activities: [
                              camps.activity(
                                1,
                                'Grand jeu',
                                '14:00',
                                day: '2027-01-10',
                              ),
                            ],
                          )
                        : null,
                  },
              ],
            },
          ),
        },
      );
      await pumpApp(
        tester,
        fake,
        user: hathi,
        location: '/schedule/activities/3',
      );
      await wholePage(tester);
      List<(String, bool)> chips() => [
        for (final chip in tester.widgetList<ChoiceChip>(
          find.byType(ChoiceChip),
        ))
          ((chip.label as Text).data!, chip.selected),
      ];
      expect(chips(), [
        ('Meute', true),
        ('Baladins', false),
        ('Troupe', false),
      ]);
      expect(find.text('Animateurs en charge'), findsOneWidget);
      expect(
        find.byTooltip('Choisir les animateurs en charge : Meute'),
        findsOneWidget,
      );
      expect(find.text('Rien n’est encore prévu.'), findsOneWidget);

      await press(tester, find.widgetWithText(ChoiceChip, 'Troupe'));
      expect(chips(), [
        ('Meute', false),
        ('Baladins', false),
        ('Troupe', true),
      ]);
      expect(
        find.byTooltip('Choisir les animateurs en charge : Troupe'),
        findsOneWidget,
      );
      expect(find.text('Grand jeu'), findsOneWidget);
      expect(find.text('Rien n’est encore prévu.'), findsNothing);
    },
  );

  testWidgets(
    'a weekend opens on the camp of the member’s section, in the Camps, made on the way when the section has none',
    (tester) async {
      final fake = server(
        schedule: () => page(reads: true, led: [2], activities: [toussaint]),
        more: {
          'POST /api/schedule/activities/2/camps': (_) => (200, {'id': 7}),
          'GET /api/camps/7': (_) => (
            200,
            campOfMeute(
              name: 'Weekend de Toussaint',
              fromDay: '2026-10-16',
              toDay: '2026-10-18',
              scheduleActivityId: 2,
            ),
          ),
        },
      );
      await pumpApp(tester, fake, user: baloo, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Weekend de Toussaint'));
      expect(fake.bodiesOf('POST /api/schedule/activities/2/camps'), [
        {'sectionId': 2},
      ]);
      expect(find.text('Organisé par Meute'), findsOneWidget);
    },
  );

  for (final (who, reads, answers) in [
    ('an animateur', true, [false, true]),
    ('a cub', false, [false, false]),
  ]) {
    testWidgets(
      'the weekend of other sections does not answer the tap of $who, who has no camp to open there${reads ? '' : ', nor a meeting, whose page is not theirs to read'}',
      (tester) async {
        final fake = server(
          schedule: () => page(
            reads: reads,
            led: [if (reads) 2],
            activities: [
              {
                ...toussaint,
                'sectionIds': [3],
              },
              {...january, 'explo': reads},
            ],
          ),
        );
        await pumpApp(tester, fake, user: baloo, location: '/schedule');
        await wholePage(tester);
        expect([
          for (final title in ['Weekend de Toussaint', 'Réunion 9h30-17'])
            tester
                    .widget<ListTile>(find.widgetWithText(ListTile, title))
                    .onTap !=
                null,
        ], answers);
        expect(find.byType(ExploPill), reads ? findsOneWidget : findsNothing);
      },
    );
  }

  testWidgets(
    'the unit staff is asked which section’s camp to open, those that have one and those it is yet to prepare for; in the month, « Ouvrir » is among what its tap offers to do with the activity',
    (tester) async {
      final fake = server(
        schedule: () => page(
          writes: true,
          reads: true,
          activities: [
            {
              ...toussaint,
              'camps': [
                {
                  'id': 7,
                  'sectionIds': [2],
                },
              ],
            },
          ],
        ),
        more: {
          'POST /api/schedule/activities/2/camps': (_) => (200, {'id': 9}),
          for (final id in [7, 9])
            'GET /api/camps/$id': (_) => (
              200,
              campOfMeute(
                id: id,
                name: 'Weekend de Toussaint',
                fromDay: '2026-10-16',
                toDay: '2026-10-18',
                scheduleActivityId: 2,
              ),
            ),
        },
      );
      await pumpApp(tester, fake, user: hathi, location: '/schedule');
      await wholePage(tester);
      await press(tester, find.text('Weekend de Toussaint'));
      expect(find.text('Quelle section ?'), findsOneWidget);
      expect(
        [
          for (final tile in tester.widgetList<ListTile>(
            find.descendant(
              of: find.byType(SimpleDialog),
              matching: find.byType(ListTile),
            ),
          ))
            ((tile.title! as Text).data, tile.subtitle != null),
        ],
        [('Meute', false), ('Baladins', true), ('Troupe', true)],
      );
      await press(tester, find.widgetWithText(ListTile, 'Troupe'));
      expect(fake.bodiesOf('POST /api/schedule/activities/2/camps'), [
        {'sectionId': 3},
      ]);
      expect(fake.requests.last.route, 'GET /api/camps/9');

      await press(tester, find.byType(BackButton));
      await press(tester, find.byTooltip('Grille du mois'));
      await press(tester, find.byTooltip('Mois précédent'));
      await press(tester, find.byTooltip('Mois précédent'));
      await press(tester, find.byType(EventBar));
      expect(find.text('Modifier'), findsOneWidget);
      await press(tester, find.text('Ouvrir'));
      await press(tester, find.widgetWithText(ListTile, 'Meute'));
      expect(fake.requests.last.route, 'GET /api/camps/7');
      expect(
        fake.bodiesOf('POST /api/schedule/activities/2/camps'),
        hasLength(1),
      );
    },
  );

  test(
    'the text proposed for an activity names its sections when they are not all those of the animés: those left out when they are few, those added, or those it is for',
    () {
      final all = [
        for (final s in [
          ...sections,
          {'id': 5, 'name': 'Poste', 'branch': 'pionniers', 'usual': true},
        ])
          (
            id: s['id']! as int,
            name: s['name']! as String,
            branch: Branch.values.byName(s['branch']! as String),
            usual: s['usual']! as bool,
            led: false,
          ),
      ];
      String? title(
        ActivityKind kind,
        Set<int> ids, [
        String? from,
        String? to,
      ]) => activityTitle(
        kind,
        startsAt: from,
        endsAt: to,
        sections: all,
        sectionIds: ids,
      );
      expect(title(ActivityKind.meeting, {1, 2, 3, 5}), 'Réunion');
      expect(
        title(ActivityKind.meeting, {1, 2, 3, 5}, '09:30', '17:00'),
        'Réunion 9h30-17',
      );
      expect(
        title(ActivityKind.meeting, {1, 2, 5}, '14:00', '18:00'),
        'Réunion 14-18 (sauf Troupe)',
      );
      expect(title(ActivityKind.camp, {3, 5}), 'Grand camp (Troupe et Poste)');
      expect(title(ActivityKind.camp, {5}), 'Grand camp (Poste)');
      expect(
        title(ActivityKind.weekend, {1, 2, 3, 4, 5}),
        'Weekend (avec Staff d’unité)',
      );
      expect(title(ActivityKind.weekend, {4}), 'Weekend (Staff d’unité)');
      expect(title(ActivityKind.souper, {1, 2, 3, 5}), 'Souper');
      expect(title(ActivityKind.souper, {2, 3}), 'Souper Meute et Troupe');
      expect(
        title(ActivityKind.christmas, {1, 2, 3, 5}, '17:00', '22:00'),
        'Veillée de Noël',
      );
      expect(title(ActivityKind.other, {1, 2, 3, 5}), isNull);
    },
  );
}
