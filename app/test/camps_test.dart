import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'support.dart';

final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

const sections = [
  {'id': 1, 'name': 'Meute', 'led': true},
  {'id': 2, 'name': 'Troupe', 'led': false},
  {'id': 3, 'name': 'Staff d’unité', 'led': false},
];

const balooOurs = {'id': 11, 'name': 'Baloo Ours'};
const rakshaLouve = {'id': 12, 'name': 'Raksha Louve'};

List<Map<String, dynamic>> lines(String text) => [
  {'insert': '$text\n'},
];

Map<String, dynamic> camp({
  int id = 1,
  String name = 'Grand camp',
  String? place = 'Chevetogne',
  String fromDay = '2027-07-01',
  String toDay = '2027-07-04',
  List<int> sectionIds = const [1],
}) => {
  'id': id,
  'name': name,
  'place': place,
  'fromDay': fromDay,
  'toDay': toDay,
  'sectionIds': sectionIds,
};

Map<String, dynamic> activity(
  int id,
  String title,
  String startsAt, {
  String? day = '2027-07-01',
  int? dayTypeId,
  String? endsAt,
  String? place,
  List<Map<String, dynamic>>? description,
  String? material,
  List<Map<String, Object>> leaders = const [],
}) => {
  'id': id,
  'day': dayTypeId == null ? day : null,
  'dayTypeId': dayTypeId,
  'title': title,
  'startsAt': startsAt,
  'endsAt': endsAt,
  'place': place,
  'description': description,
  'material': material,
  'leaders': leaders,
};

final lever = activity(1, 'Lever', '07:30');
final grandJeu = activity(
  2,
  'Grand jeu',
  '14:00',
  endsAt: '16:30',
  place: 'Prairie',
  description: lines('Stratego géant'),
  material: 'Foulards',
  leaders: [balooOurs, rakshaLouve],
);
final hike = activity(3, 'Hike', '09:00', day: '2027-07-02', endsAt: '17:00');

/// The big camp of the meute, from Thursday 1 to Sunday 4 July 2027, as its page reads it.
Map<String, dynamic> planning({
  Map<String, dynamic>? of,
  String today = '2026-12-29',
  List<Map<String, dynamic>> dayTypes = const [],
  List<Map<String, dynamic>>? activities,
}) => {
  ...of ?? camp(),
  'decides': false,
  'today': today,
  'sections': sections,
  'leaders': [balooOurs, rakshaLouve],
  'dayTypes': dayTypes,
  'activities': activities ?? [lever, grandJeu, hike],
};

Map<String, dynamic> page({
  bool reads = true,
  bool linked = true,
  List<Map<String, dynamic>>? camps,
}) => {
  'reads': reads,
  'decides': false,
  'linked': linked,
  'today': '2026-12-29',
  'sections': reads ? sections : [],
  'camps': camps ?? [camp()],
};

FakeServer server({
  Map<String, dynamic> Function()? camps,
  Map<String, dynamic> Function()? grandCamp,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': baloo}),
  'GET /api/camps': (_) => (200, (camps ?? page)()),
  'GET /api/camps/1': (_) => (200, (grandCamp ?? planning)()),
  ...more,
});

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pick(WidgetTester tester, String label, String day) async {
  await press(tester, find.text(label));
  await press(
    tester,
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.text(day),
    ),
  );
  await press(tester, find.text('OK'));
}

Finder field(String label) => find.widgetWithText(TextField, label);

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

void main() {
  testWidgets(
    'the camps to come are listed by date, with their days, their place and their sections, then those over',
    (tester) async {
      await pumpApp(
        tester,
        server(
          camps: () => page(
            camps: [
              camp(
                id: 3,
                name: 'Camp de Toussaint',
                place: null,
                fromDay: '2026-10-31',
                toDay: '2026-11-02',
              ),
              camp(
                id: 2,
                name: 'Camp d’unité',
                place: null,
                fromDay: '2027-04-03',
                toDay: '2027-04-03',
                sectionIds: [1, 2],
              ),
              camp(),
            ],
          ),
        ),
        user: baloo,
        location: '/camps',
      );
      expect(
        find.text('Du 01/07/2027 au 04/07/2027 · Chevetogne'),
        findsOneWidget,
      );
      expect(find.text('Le 03/04/2027'), findsOneWidget);
      expect(find.text('Meute, Troupe'), findsOneWidget);
      expect(find.text('Du 31/10/2026 au 02/11/2026'), findsOneWidget);
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Camp d’unité'), lessThan(top('Grand camp')));
      expect(top('Grand camp'), lessThan(top('Camps passés')));
      expect(top('Camps passés'), lessThan(top('Camp de Toussaint')));
    },
  );

  for (final (linked, why) in [
    (true, 'ouverts aux animateurs de leurs sections'),
    (false, 'relié à aucun membre'),
  ]) {
    testWidgets(
      'whoever leads no section reads why the page is closed to them${linked ? '' : ', or that their account is linked to no member'}',
      (tester) async {
        await pumpApp(
          tester,
          server(
            camps: () => page(reads: false, linked: linked, camps: []),
          ),
          user: baloo,
          location: '/camps',
        );
        expect(find.textContaining(why), findsOneWidget);
        expect(find.text('Nouveau camp'), findsNothing);
      },
    );
  }

  testWidgets(
    'an animateur makes a camp of their section, from a first day the last one follows, and lands on its planning; without one of their own sections it is not saved',
    (tester) async {
      final asked = server(
        more: {
          'POST /api/camps': (_) => (201, {'id': 7}),
          'GET /api/camps/7': (_) => (
            200,
            planning(
              of: camp(
                id: 7,
                name: 'Camp de Noël',
                place: null,
                fromDay: '2026-12-30',
                toDay: '2026-12-31',
              ),
              activities: [],
            ),
          ),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps');
      await press(tester, find.text('Nouveau camp'));
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await tester.enterText(field('Nom'), 'Camp de Noël');
      await tester.pumpAndSettle();
      expect(enabled(tester, 'Enregistrer'), isTrue);

      await press(tester, find.widgetWithText(FilterChip, 'Meute'));
      await press(tester, find.widgetWithText(FilterChip, 'Troupe'));
      expect(
        find.textContaining('Choisis au moins une de tes sections'),
        findsOneWidget,
      );
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.widgetWithText(FilterChip, 'Troupe'));
      await press(tester, find.widgetWithText(FilterChip, 'Meute'));

      await pick(tester, 'Premier jour', '30');
      expect(find.text('Mercredi 30/12/2026'), findsNWidgets(2));
      await pick(tester, 'Dernier jour', '31');
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/camps'), [
        {
          'name': 'Camp de Noël',
          'place': '',
          'fromDay': '2026-12-30',
          'toDay': '2026-12-31',
          'sectionIds': [1],
        },
      ]);
      expect(find.text('Camp de Noël'), findsOneWidget);
      expect(find.text('Du 30/12/2026 au 31/12/2026'), findsOneWidget);
      expect(find.text('Rien n’est encore prévu ce jour-là.'), findsOneWidget);
    },
  );

  testWidgets(
    'a camp to come opens on its first day, with what is planned there by hour; another day shows its own, and an activity opens on all it holds',
    (tester) async {
      await pumpApp(tester, server(), user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('Grand camp'), findsOneWidget);
      expect(
        find.text('Du 01/07/2027 au 04/07/2027 · Chevetogne'),
        findsOneWidget,
      );
      expect(find.text('Jeudi 01/07/2027'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Lever')).dy,
        lessThan(tester.getTopLeft(find.text('Grand jeu')).dy),
      );
      expect(find.text('16:30'), findsOneWidget);
      expect(find.text('Prairie · Baloo Ours · Raksha Louve'), findsOneWidget);
      expect(find.text('Hike'), findsNothing);

      await press(tester, find.text('ven. 02/07'));
      expect(find.text('Vendredi 02/07/2027'), findsOneWidget);
      expect(find.text('Hike'), findsOneWidget);
      expect(find.text('Lever'), findsNothing);
      await press(tester, find.text('sam. 03/07'));
      expect(find.text('Rien n’est encore prévu ce jour-là.'), findsOneWidget);

      await press(tester, find.text('jeu. 01/07'));
      await press(tester, find.text('Grand jeu'));
      expect(find.text('Jeudi 01/07/2027 · 14:00 – 16:30'), findsOneWidget);
      expect(
        find.text('Responsables : Baloo Ours, Raksha Louve'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Stratego géant', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Foulards'), findsOneWidget);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('a camp under way opens on today’s activities', (tester) async {
    await pumpApp(
      tester,
      server(grandCamp: () => planning(today: '2027-07-02')),
      user: baloo,
      location: '/camps/1',
    );
    expect(find.text('Vendredi 02/07/2027'), findsOneWidget);
    expect(find.text('Hike'), findsOneWidget);
  });

  testWidgets(
    'an activity is added to the day shown, from the hour the last one is at, with its place, its description, its material and the animateurs in charge',
    (tester) async {
      final asked = server(
        grandCamp: () => planning(activities: [lever]),
        more: {
          'POST /api/camps/1/activities': (_) => (201, {'id': 9}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      await press(tester, find.text('Ajouter une activité'));
      expect(find.text('De 07:30'), findsOneWidget);
      expect(find.text('À 08:30'), findsOneWidget);
      expect(enabled(tester, 'Enregistrer'), isFalse);

      await tester.enterText(field('Activité'), 'Déjeuner');
      await tester.enterText(field('Lieu (facultatif)'), 'Réfectoire');
      await tester.enterText(field('Matériel (facultatif)'), 'Bols');
      await tester.pumpAndSettle();
      await press(tester, find.widgetWithText(FilterChip, 'Raksha Louve'));
      await typeRichText(tester, 'Tartines');
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/camps/1/activities'), [
        {
          'day': '2027-07-01',
          'dayTypeId': null,
          'title': 'Déjeuner',
          'startsAt': '07:30',
          'endsAt': '08:30',
          'place': 'Réfectoire',
          'description': lines('Tartines'),
          'material': 'Bols',
          'leaderIds': [12],
        },
      ]);
      expect(find.text('Ajouter une activité'), findsOneWidget);
    },
  );

  testWidgets(
    'an activity opened is changed, to another day or without an end, or deleted once confirmed',
    (tester) async {
      final asked = server(
        more: {
          'PATCH /api/camps/1/activities/2': (_) => (200, {'ok': true}),
          'DELETE /api/camps/1/activities/2': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      await press(tester, find.text('Grand jeu'));
      await press(tester, find.byTooltip('Modifier l’activité'));
      expect(find.text('Modifier l’activité'), findsOneWidget);
      expect(find.text('De 14:00'), findsOneWidget);
      expect(find.text('À 16:30'), findsOneWidget);

      await tester.enterText(field('Activité'), 'Grand jeu des totems');
      await press(tester, find.text('Jeudi 01/07/2027').last);
      await press(tester, find.text('Vendredi 02/07/2027').last);
      await press(tester, find.text('Avec une heure de fin'));
      expect(find.text('À 16:30'), findsNothing);
      await press(tester, find.widgetWithText(FilterChip, 'Baloo Ours'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1/activities/2'), [
        {
          'day': '2027-07-02',
          'dayTypeId': null,
          'title': 'Grand jeu des totems',
          'startsAt': '14:00',
          'endsAt': null,
          'place': 'Prairie',
          'description': lines('Stratego géant'),
          'material': 'Foulards',
          'leaderIds': [12],
        },
      ]);

      await press(tester, find.text('Grand jeu'));
      await press(tester, find.byTooltip('Supprimer l’activité'));
      expect(find.text('Supprimer « Grand jeu » ?'), findsOneWidget);
      expect(
        asked.requests.where((r) => r.route.startsWith('DELETE')),
        isEmpty,
      );
      await press(tester, find.text('Supprimer'));
      expect(
        asked.requests.last.route,
        'GET /api/camps/1',
        reason: 'the planning is read again',
      );
      expect(
        asked.requests.where(
          (r) => r.route == 'DELETE /api/camps/1/activities/2',
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'a day type is made under a name and opens on its timetable; once it has activities, it is applied to the days chosen, in place of what they have when asked',
    (tester) async {
      final dayTypes = <Map<String, dynamic>>[];
      final planned = [lever];
      final asked = server(
        grandCamp: () => planning(dayTypes: dayTypes, activities: planned),
        more: {
          'POST /api/camps/1/day-types': (body) {
            dayTypes.add({'id': 4, 'name': body['name']});
            return (201, {'id': 4});
          },
          'POST /api/camps/1/activities': (body) {
            planned.add(activity(9, 'Veillée', '20:30', dayTypeId: 4));
            return (201, {'id': 9});
          },
          'POST /api/camps/1/day-types/4/apply': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('Appliquer une journée type'), findsNothing);
      await press(tester, find.text('Nouvelle journée type'));
      await tester.enterText(field('Nom'), 'Journée normale');
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/camps/1/day-types'), [
        {'name': 'Journée normale'},
      ]);

      expect(find.text('Journée normale'), findsOneWidget);
      expect(find.text('Aucune activité pour l’instant.'), findsOneWidget);
      expect(enabled(tester, 'Appliquer à des jours'), isFalse);
      await press(tester, find.text('Ajouter une activité'));
      expect(find.text('Jour'), findsNothing);
      await tester.enterText(field('Activité'), 'Veillée');
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer'));
      final sent = asked.bodiesOf('POST /api/camps/1/activities').single;
      expect([sent['day'], sent['dayTypeId']], [null, 4]);
      expect(find.text('Veillée'), findsOneWidget);

      await press(tester, find.text('Appliquer à des jours'));
      expect(find.text('« Journée normale »'), findsOneWidget);
      expect(enabled(tester, 'Appliquer'), isFalse);
      await press(tester, find.text('jeu. 01/07'));
      await press(tester, find.text('sam. 03/07'));
      await press(tester, find.text('Remplacer'));
      expect(
        find.text(
          'Un des jours choisis a déjà des activités : elles seront supprimées.',
        ),
        findsOneWidget,
      );
      await press(tester, find.text('Appliquer'));
      expect(asked.bodiesOf('POST /api/camps/1/day-types/4/apply'), [
        {
          'days': ['2027-07-01', '2027-07-03'],
          'replace': true,
        },
      ]);
      expect(find.text('Jours du camp'), findsNothing);
    },
  );

  testWidgets(
    'from a day of the camp, a day type is added to that day’s activities; a day type is renamed, or deleted once confirmed',
    (tester) async {
      final asked = server(
        grandCamp: () => planning(
          dayTypes: [
            {'id': 4, 'name': 'Journée normale'},
            {'id': 5, 'name': 'Vide'},
          ],
          activities: [lever, activity(9, 'Veillée', '20:30', dayTypeId: 4)],
        ),
        more: {
          'POST /api/camps/1/day-types/4/apply': (_) => (200, {'ok': true}),
          'PATCH /api/camps/1/day-types/4': (_) => (200, {'ok': true}),
          'DELETE /api/camps/1/day-types/4': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('1 activité'), findsOneWidget);
      expect(find.text('Aucune activité'), findsOneWidget);
      await press(tester, find.text('Appliquer une journée type'));
      expect(find.text('Jours du camp'), findsOneWidget);
      await press(tester, find.text('Appliquer'));
      expect(asked.bodiesOf('POST /api/camps/1/day-types/4/apply'), [
        {
          'days': ['2027-07-01'],
          'replace': false,
        },
      ]);

      await press(tester, find.text('Journée normale'));
      await press(tester, find.byTooltip('Actions pour la journée type'));
      await press(tester, find.text('Renommer'));
      await tester.enterText(field('Nom'), 'Journée au camp');
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1/day-types/4'), [
        {'name': 'Journée au camp'},
      ]);

      await press(tester, find.byTooltip('Actions pour la journée type'));
      await press(tester, find.text('Supprimer'));
      expect(find.text('Supprimer « Journée normale » ?'), findsOneWidget);
      await press(tester, find.text('Supprimer'));
      expect(
        asked.requests.map((r) => r.route),
        contains('DELETE /api/camps/1/day-types/4'),
      );
      expect(find.text('Planning'), findsOneWidget);
    },
  );

  testWidgets(
    'a camp put off keeps its length, and takes its activities along unless told otherwise; the server’s refusal stays in the form; deleted once confirmed, it leaves the list',
    (tester) async {
      var refused = true;
      final asked = server(
        more: {
          'PATCH /api/camps/1': (_) => refused
              ? (409, {'error': 'camp_days_planned'})
              : (200, {'ok': true}),
          'DELETE /api/camps/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      await press(tester, find.byTooltip('Actions pour le camp'));
      await press(tester, find.text('Modifier le camp'));
      expect(find.text('Déplacer aussi les activités'), findsNothing);
      await pick(tester, 'Premier jour', '3');
      expect(find.text('Samedi 03/07/2027'), findsOneWidget);
      expect(find.text('Mardi 06/07/2027'), findsOneWidget);
      await press(tester, find.text('Déplacer aussi les activités'));
      await press(tester, find.text('Enregistrer'));
      expect(
        find.textContaining('Des activités sont prévues un jour que le camp'),
        findsOneWidget,
      );

      refused = false;
      await press(tester, find.text('Déplacer aussi les activités'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1'), [
        {
          'name': 'Grand camp',
          'place': 'Chevetogne',
          'fromDay': '2027-07-03',
          'toDay': '2027-07-06',
          'sectionIds': [1],
          'moveActivities': false,
        },
        {
          'name': 'Grand camp',
          'place': 'Chevetogne',
          'fromDay': '2027-07-03',
          'toDay': '2027-07-06',
          'sectionIds': [1],
          'moveActivities': true,
        },
      ]);

      await press(tester, find.byTooltip('Actions pour le camp'));
      await press(tester, find.text('Supprimer le camp'));
      expect(find.text('Supprimer « Grand camp » ?'), findsOneWidget);
      await press(tester, find.text('Supprimer'));
      expect(
        asked.requests.map((r) => r.route),
        contains('DELETE /api/camps/1'),
      );
      expect(find.text('Nouveau camp'), findsOneWidget);
    },
  );
}
