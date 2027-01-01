import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support.dart';

final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

const sections = [
  {'id': 1, 'name': 'Meute', 'branch': 'louveteaux', 'led': true},
  {'id': 2, 'name': 'Troupe', 'branch': 'eclaireurs', 'led': false},
  {'id': 3, 'name': 'Staff d’unité', 'branch': 'staff', 'led': false},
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
  String? address,
  String fromDay = '2027-07-01',
  String toDay = '2027-07-04',
  List<int> sectionIds = const [1],
  int? scheduleActivityId,
  bool organizes = true,
}) => {
  'id': id,
  'name': name,
  'place': place,
  'address': address,
  'fromDay': fromDay,
  'toDay': toDay,
  'sectionIds': sectionIds,
  'scheduleActivityId': scheduleActivityId,
  'organizes': organizes,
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
  String? method,
  String? ambition,
  List<String> values = const [],
  List<Map<String, Object>> leaders = const [],
  bool published = false,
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
  'method': method,
  'ambition': ambition,
  'values': values,
  'leaders': leaders,
  'published': published,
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

Map<String, dynamic> member(
  int id,
  String name,
  String sectionName, {
  bool leader = false,
  String? patrol,
}) => {
  'id': id,
  'name': name,
  'sectionName': sectionName,
  'leader': leader,
  'patrol': patrol,
};

final unit = [
  member(10, 'Mowgli Jungle', 'Meute'),
  member(11, 'Baloo Ours', 'Meute', leader: true),
  member(12, 'Raksha Louve', 'Meute', leader: true),
  member(13, 'Ikki Porc-épic', 'Troupe'),
  member(14, 'Kaa Python', 'Troupe', leader: true),
  member(15, 'Hathi Éléphant', 'Staff d’unité', leader: true),
];

/// The big camp of the meute, from Thursday 1 to Sunday 4 July 2027, as its page reads it.
Map<String, dynamic> planning({
  Map<String, dynamic>? of,
  String today = '2026-12-29',
  List<Map<String, dynamic>> dayTypes = const [],
  List<Map<String, dynamic>>? activities,
  List<Map<String, dynamic>> participants = const [],
  List<Map<String, dynamic>> journeys = const [],
  List<Map<String, dynamic>>? intentions,
  List<Map<String, dynamic>> inCharge = const [],
  List<Map<String, dynamic>> explorers = const [],
}) => {
  ...of ?? camp(),
  'intentions': intentions,
  'decides': false,
  'today': today,
  'sections': sections,
  'leaders': [balooOurs, rakshaLouve],
  'inCharge': inCharge,
  'explorers': explorers,
  'participants': participants,
  'journeys': journeys,
  'dayTypes': dayTypes,
  'activities': activities ?? [lever, grandJeu, hike],
};

Map<String, dynamic> page({
  bool reads = true,
  bool linked = true,
  bool decides = false,
  int year = 2026,
  List<int> years = const [2026],
  List<Map<String, dynamic>>? camps,
  List<Map<String, dynamic>> planned = const [],
}) => {
  'reads': reads,
  'decides': decides,
  'linked': linked,
  'today': '2026-12-29',
  'year': year,
  'years': years,
  'sections': sections,
  'camps': camps ?? [camp()],
  'planned': planned,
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

  testWidgets(
    'the camps are read a scout year at a time, the one under way first: the arrows turn to the years beside it, each with its camps to come and over, and « Année en cours » comes back; a year without a camp says so, and one that cannot be read says that instead',
    (tester) async {
      var read = 2026;
      final fake = server(
        camps: () => page(
          year: read,
          years: [2027, 2026, 2025, 2024],
          camps: switch (read) {
            2026 => [camp()],
            2025 => [
              camp(
                id: 2,
                name: 'Camp de Pâques',
                fromDay: '2026-04-04',
                toDay: '2026-04-06',
              ),
            ],
            _ => [],
          },
        ),
      );
      await pumpApp(tester, fake, user: baloo, location: '/camps');
      expect(fake.requests.last.query, isEmpty);
      expect(find.text('2026-2027'), findsOneWidget);
      expect(find.text('Année en cours'), findsNothing);
      expect(find.text('Grand camp'), findsOneWidget);
      expect(find.text('Camps passés'), findsNothing);

      read = 2025;
      await press(tester, find.byTooltip('Année précédente'));
      expect(fake.requests.last.query, {'year': '2025'});
      expect(find.text('2025-2026'), findsOneWidget);
      expect(find.text('Grand camp'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Camps passés')).dy,
        lessThan(tester.getTopLeft(find.text('Camp de Pâques')).dy),
      );

      read = 2026;
      await press(tester, find.text('Année en cours'));
      expect(fake.requests.last.query, {'year': '2026'});
      expect(find.text('Grand camp'), findsOneWidget);

      read = 2027;
      final next = find.byTooltip('Année suivante');
      await press(tester, next);
      expect(
        find.text('Aucun camp pour tes sections en 2027-2028 pour l’instant.'),
        findsOneWidget,
      );
      expect(find.text('Nouveau camp'), findsOneWidget);
      final asked = fake.requests.length;
      await press(tester, next);
      expect(fake.requests, hasLength(asked));

      fake.offline = true;
      await press(tester, find.text('Année en cours'));
      expect(find.text('Grand camp'), findsOneWidget);
      await press(tester, find.byTooltip('Année précédente'));
      await press(tester, find.byTooltip('Année précédente'));
      expect(find.text('2024-2025'), findsOneWidget);
      expect(
        find.textContaining('pas encore été ouverte sur cet appareil'),
        findsOneWidget,
      );
      expect(find.textContaining('Aucun camp'), findsNothing);
      expect(find.text('Camp de Pâques'), findsNothing);
    },
  );

  testWidgets(
    'with camps in the scout year under way only, nothing names the year',
    (tester) async {
      await pumpApp(tester, server(), user: baloo, location: '/camps');
      expect(find.text('Grand camp'), findsOneWidget);
      expect(find.text('2026-2027'), findsNothing);
      expect(find.byTooltip('Année précédente'), findsNothing);
    },
  );

  testWidgets(
    'a participant who leads nothing, with no camp in the scout year under way, reads so and turns to the year of the camp they take part in',
    (tester) async {
      var read = 2026;
      await pumpApp(
        tester,
        server(
          camps: () => page(
            reads: false,
            year: read,
            years: [2027, 2026],
            camps: [
              if (read == 2027)
                camp(
                  organizes: false,
                  fromDay: '2027-10-30',
                  toDay: '2027-11-01',
                ),
            ],
          ),
        ),
        user: baloo,
        location: '/camps',
      );
      expect(
        find.text('Tu ne participes à aucun camp en 2026-2027 pour l’instant.'),
        findsOneWidget,
      );
      expect(find.textContaining('s’afficheront ici'), findsNothing);
      read = 2027;
      await press(tester, find.byTooltip('Année suivante'));
      expect(find.text('Tu participes'), findsOneWidget);
      expect(find.text('Nouveau camp'), findsNothing);
    },
  );

  for (final (linked, why) in [
    (true, 'Les camps auxquels tu participes s’afficheront ici'),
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
      await tester.enterText(
        field('Adresse complète (facultatif)'),
        'Rue des Pirauds 1, 5590 Chevetogne',
      );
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
          'address': 'Rue des Pirauds 1, 5590 Chevetogne',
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
          'method': null,
          'ambition': null,
          'values': <String>[],
          'leaderIds': [12],
        },
      ]);
      expect(find.text('Ajouter une activité'), findsOneWidget);
    },
  );

  testWidgets(
    'a meal is added to the day shown or to a day type in a tap on its name, at its usual hours, with its menu if wanted, and is then an activity like the others',
    (tester) async {
      final planned = [activity(8, 'Dîner', '12:30', dayTypeId: 4)];
      final asked = server(
        grandCamp: () => planning(
          dayTypes: [
            {'id': 4, 'name': 'Journée normale'},
          ],
          activities: planned,
        ),
        more: {
          'POST /api/camps/1/activities': (body) {
            planned.add({...activity(9 + planned.length, '', ''), ...body});
            return (201, {'id': 9});
          },
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      await press(tester, find.text('Ajouter un repas'));
      expect(find.text('Jeudi 01/07/2027'), findsWidgets);
      expect(enabled(tester, 'Enregistrer'), isFalse);
      await press(tester, find.widgetWithText(ChoiceChip, 'Goûter'));
      expect(find.text('De 16:00'), findsOneWidget);
      await press(tester, find.widgetWithText(ChoiceChip, 'Souper'));
      expect(find.text('De 18:30'), findsOneWidget);
      expect(find.text('À 19:30'), findsOneWidget);
      await typeRichText(tester, 'Spaghetti');
      await press(tester, find.text('Enregistrer'));
      final souper = {
        'day': '2027-07-01',
        'dayTypeId': null,
        'title': 'Souper',
        'startsAt': '18:30',
        'endsAt': '19:30',
        'place': '',
        'description': lines('Spaghetti'),
        'material': '',
        'method': null,
        'ambition': null,
        'values': <String>[],
        'leaderIds': <int>[],
      };
      expect(asked.bodiesOf('POST /api/camps/1/activities'), [souper]);

      await press(tester, find.text('Souper'));
      expect(
        find.textContaining('Spaghetti', findRichText: true),
        findsOneWidget,
      );
      expect(find.byTooltip('Modifier l’activité'), findsOneWidget);
      await press(tester, find.byTooltip('Fermer'));

      await press(tester, find.text('Journée normale'));
      await press(tester, find.text('Ajouter un repas'));
      await press(tester, find.widgetWithText(ChoiceChip, 'Petit déjeuner'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('POST /api/camps/1/activities').last, {
        ...souper,
        'day': null,
        'dayTypeId': 4,
        'title': 'Petit déjeuner',
        'startsAt': '08:00',
        'endsAt': '09:00',
        'description': null,
      });
      expect(find.text('Petit déjeuner'), findsOneWidget);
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
          'method': null,
          'ambition': null,
          'values': <String>[],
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
    'an activity is tied to an element of the scout method, an aim of the educational ambition, each or none, and as many scout values as wanted, in the words of the PASS; its line and its page then say them',
    (tester) async {
      final planned = [lever, grandJeu];
      final asked = server(
        grandCamp: () => planning(activities: planned),
        more: {
          'PATCH /api/camps/1/activities/2': (body) {
            planned[1] = {...grandJeu, ...body};
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      await press(tester, find.text('Grand jeu'));
      expect(find.textContaining('Méthode scoute :'), findsNothing);
      await press(tester, find.byTooltip('Modifier l’activité'));
      expect(find.text('Nous voulons une personne…'), findsOneWidget);
      for (final (name, word) in [
        ('Méthode scoute', 'La nature'),
        ('Ambition éducative', 'Autonome et libre'),
      ]) {
        await press(
          tester,
          find.descendant(
            of: find.ancestor(
              of: find.text(name),
              matching: find.bySubtype<FormField<Object?>>(),
            ),
            matching: find.text('Aucune'),
          ),
        );
        await press(tester, find.text(word).last);
      }
      await press(tester, find.text('Autonome et libre'));
      await press(tester, find.text('Aucune').last);
      for (final value in [
        'Respect de la nature',
        'Persévérance',
        'Partage',
        'Curiosité',
      ]) {
        await press(tester, find.widgetWithText(FilterChip, value));
      }
      await press(tester, find.widgetWithText(FilterChip, 'Partage'));
      await press(tester, find.text('Enregistrer'));
      final sent = asked.bodiesOf('PATCH /api/camps/1/activities/2').single;
      expect(
        [sent['method'], sent['ambition'], sent['values']],
        [
          'nature',
          null,
          ['curiosity', 'perseverance', 'respect_for_nature'],
        ],
      );

      expect(
        find.text(
          'La nature · Curiosité · Persévérance · Respect de la nature',
        ),
        findsOneWidget,
      );
      await press(tester, find.text('Grand jeu'));
      expect(find.text('Méthode scoute : La nature'), findsOneWidget);
      expect(
        find.text(
          'Valeurs scoutes : Curiosité, Persévérance, Respect de la nature',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Ambition éducative :'), findsNothing);
    },
  );

  testWidgets(
    'the PASS of a camp says how much of the scout method, of the educational ambition and of the scout values the activities of its days put to work, and what is still missing; nothing of it until an activity is tied',
    (tester) async {
      var activities = [lever, grandJeu, hike];
      await pumpApp(
        tester,
        server(grandCamp: () => planning(activities: activities)),
        user: baloo,
        location: '/camps',
      );
      await wholePage(tester);
      await press(tester, find.text('Grand camp'));
      expect(
        find.textContaining('Aucune activité du planning n’est encore reliée'),
        findsOneWidget,
      );
      expect(find.textContaining('sur 8'), findsNothing);

      activities = [
        lever,
        {
          ...grandJeu,
          'method': 'nature',
          'values': ['perseverance', 'respect_for_nature'],
        },
        {
          ...hike,
          'method': 'nature',
          'ambition': 'autonomous',
          'values': ['respect_for_nature'],
        },
        activity(
          9,
          'Conseil',
          '17:00',
          dayTypeId: 4,
          method: 'small_group',
          ambition: 'inner',
          values: ['optimism'],
        ),
      ];
      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Grand camp'));
      expect(find.text('Méthode scoute · 1 sur 8'), findsOneWidget);
      expect(find.text('La nature (2)'), findsOneWidget);
      expect(
        find.text(
          'Pas encore dans le programme : La relation éducative, L’action, Le petit groupe, La découverte, L’adhésion aux valeurs, La symbolique, L’engagement dans la communauté.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ambition éducative · 1 sur 7'), findsOneWidget);
      expect(find.text('Autonome et libre (1)'), findsOneWidget);
      expect(find.text('Valeurs scoutes · 2 sur 18'), findsOneWidget);
      expect(
        find.text('Persévérance (1) · Respect de la nature (2)'),
        findsOneWidget,
      );
      expect(find.textContaining('Optimisme ('), findsNothing);
    },
  );

  testWidgets(
    'the organizers write what they intend for their scouts by the end of the camp, and read it on the camp’s page',
    (tester) async {
      List<Map<String, dynamic>>? intentions;
      final asked = server(
        grandCamp: () => planning(intentions: intentions),
        more: {
          'PATCH /api/camps/1/intentions': (body) {
            intentions = (body['intentions'] as List).cast();
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('Pas encore définies.'), findsOneWidget);
      await press(tester, find.byTooltip('Modifier les intentions'));
      await typeRichText(tester, 'Que chacun trouve sa place');
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1/intentions'), [
        {'intentions': lines('Que chacun trouve sa place')},
      ]);
      expect(find.text('Pas encore définies.'), findsNothing);
      expect(
        find.text(
          'Pour aider nos scouts à grandir, d’ici la fin du camp, nous souhaitons :',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Que chacun trouve sa place', findRichText: true),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the pages of Les Scouts about the PASS and about their pedagogy open from the camp’s page and from the form of an activity, which stays as it was filled in',
    (tester) async {
      final launcher = fakeUrlLauncher();
      await pumpApp(tester, server(), user: baloo, location: '/camps/1');
      await wholePage(tester);
      const opened = [
        (
          'https://www.lesscouts.be/fr/site-equipes-d-unite/etre-garant-du-scoutisme/pass',
          PreferredLaunchMode.externalApplication,
        ),
        (
          'https://www.lesscouts.be/fr/le-scoutisme/la-federation-les-scouts/notre-pedagogie',
          PreferredLaunchMode.externalApplication,
        ),
      ];
      await press(tester, find.text('Le PASS sur lesscouts.be'));
      await press(tester, find.text('La pédagogie sur lesscouts.be'));
      expect(launcher.opened, opened);

      await press(tester, find.text('Ajouter une activité'));
      await tester.enterText(field('Activité'), 'Veillée');
      await press(tester, find.text('Le PASS sur lesscouts.be').last);
      await press(tester, find.text('La pédagogie sur lesscouts.be').last);
      expect(launcher.opened, [...opened, ...opened]);
      expect(find.widgetWithText(TextField, 'Veillée'), findsOneWidget);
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
    'a weekend or a camp of the schedule the member’s section has yet to prepare is among the camps to come, by date; a tap makes its camp and opens it, once the unit staff has said for which section',
    (tester) async {
      Map<String, dynamic> weekend(List<int> sectionIds) => {
        'activityId': 4,
        'title': 'Weekend',
        'fromDay': '2027-03-05',
        'toDay': '2027-03-07',
        'sectionIds': sectionIds,
      };
      var planned = weekend([1]);
      final asked = server(
        camps: () => page(planned: [planned]),
        more: {
          'POST /api/schedule/activities/4/camps': (_) => (200, {'id': 7}),
          'GET /api/camps/7': (_) => (
            200,
            planning(
              of: camp(
                id: 7,
                name: 'Weekend',
                place: null,
                fromDay: '2027-03-05',
                toDay: '2027-03-07',
                scheduleActivityId: 4,
              ),
              activities: [],
            ),
          ),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps');
      expect(find.text('Du 05/03/2027 au 07/03/2027'), findsOneWidget);
      expect(
        find.text('Dans le Calendrier, pas encore préparé'),
        findsOneWidget,
      );
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Weekend'), lessThan(top('Grand camp')));

      await press(tester, find.text('Weekend'));
      expect(asked.bodiesOf('POST /api/schedule/activities/4/camps'), [
        {'sectionId': 1},
      ]);
      expect(find.text('Organisé par Meute'), findsOneWidget);

      planned = weekend([1, 2]);
      await press(tester, find.byType(BackButton));
      await press(tester, find.text('Weekend'));
      expect(find.text('Quelle section ?'), findsOneWidget);
      expect(find.text('Pas encore préparé'), findsNWidgets(2));
      await press(tester, find.widgetWithText(ListTile, 'Troupe'));
      expect(asked.bodiesOf('POST /api/schedule/activities/4/camps').last, {
        'sectionId': 2,
      });
      expect(find.text('Organisé par Meute'), findsOneWidget);
    },
  );

  testWidgets(
    'the camp of a weekend of the schedule names the pionniers who explore its section there, and keeps the days of the schedule: its form tells whose they are, offers none to change, and saves the rest',
    (tester) async {
      final asked = server(
        grandCamp: () => planning(
          of: camp(scheduleActivityId: 4),
          explorers: [
            {'sectionId': 1, 'name': 'Rama Buffle', 'totem': 'Bison placide'},
            {'sectionId': 1, 'name': 'Ikki Porc-épic', 'totem': null},
          ],
        ),
        more: {
          'PATCH /api/camps/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(
        find.text('En explo : Rama Buffle, Ikki Porc-épic'),
        findsOneWidget,
      );
      await press(tester, find.byTooltip('Actions pour le camp'));
      await press(tester, find.text('Modifier le camp'));
      expect(
        find.text(
          'Du 01/07/2027 au 04/07/2027 : les dates sont celles du Calendrier, où le staff d’unité les change.',
        ),
        findsOneWidget,
      );
      expect(find.text('Premier jour'), findsNothing);
      expect(find.text('Dernier jour'), findsNothing);
      await tester.enterText(field('Nom'), 'Weekend de meute');
      await tester.pumpAndSettle();
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1'), [
        {
          'name': 'Weekend de meute',
          'place': 'Chevetogne',
          'address': '',
          'fromDay': '2027-07-01',
          'toDay': '2027-07-04',
          'sectionIds': [1],
          'moveActivities': false,
        },
      ]);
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
          'address': '',
          'fromDay': '2027-07-03',
          'toDay': '2027-07-06',
          'sectionIds': [1],
          'moveActivities': false,
        },
        {
          'name': 'Grand camp',
          'place': 'Chevetogne',
          'address': '',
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

  testWidgets(
    'the participants are chosen among the whole unit, from the section that organizes: one by one, or a section at once; the camp then tells how many they are and who',
    (tester) async {
      var participants = <Map<String, dynamic>>[];
      final asked = server(
        grandCamp: () => planning(participants: participants),
        more: {
          'GET /api/camps/1/members': (_) => (200, {'members': unit}),
          'PATCH /api/camps/1/participants': (body) {
            final ids = body['personIds'] as List;
            participants = [
              for (final m in unit)
                if (ids.contains(m['id'])) m,
            ];
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('Personne n’est encore choisi.'), findsOneWidget);
      await press(tester, find.text('Choisir les participants'));
      expect(find.text('Aucun participant'), findsOneWidget);
      expect(find.text('Kaa Python'), findsNothing);
      await press(tester, find.widgetWithText(CheckboxListTile, 'Meute'));
      await press(tester, find.widgetWithText(FilterChip, 'Raksha Louve'));

      await press(tester, find.text('Meute').first);
      await press(tester, find.text('Troupe').last);
      await press(tester, find.widgetWithText(FilterChip, 'Kaa Python'));
      expect(
        find.text('3 participants, dont 2 hors du filtre'),
        findsOneWidget,
      );
      await press(tester, find.text('Enregistrer'));
      expect(
        (asked.bodiesOf('PATCH /api/camps/1/participants').single['personIds']
                as List)
            .toSet(),
        {10, 11, 14},
      );

      expect(find.text('3 participants'), findsOneWidget);
      expect(find.text('1 animé · 2 animateurs'), findsOneWidget);
      await press(tester, find.text('3 participants'));
      expect(find.text('Mowgli Jungle, Baloo Ours'), findsOneWidget);
      expect(find.text('Kaa Python'), findsOneWidget);
    },
  );

  testWidgets(
    'for a camp of the unit staff, the choice starts from the animateurs of every section',
    (tester) async {
      await pumpApp(
        tester,
        server(
          grandCamp: () => planning(of: camp(sectionIds: [3])),
          more: {
            'GET /api/camps/1/members': (_) => (200, {'members': unit}),
          },
        ),
        user: baloo,
        location: '/camps/1',
      );
      await wholePage(tester);
      await press(tester, find.text('Choisir les participants'));
      expect(find.text('Toutes les sections'), findsOneWidget);
      for (final name in ['Baloo Ours', 'Kaa Python', 'Hathi Éléphant']) {
        expect(find.widgetWithText(FilterChip, name), findsOneWidget);
      }
      expect(find.text('Mowgli Jungle'), findsNothing);
      await press(tester, find.widgetWithText(ChoiceChip, 'Tous'));
      expect(find.text('Mowgli Jungle'), findsOneWidget);
    },
  );

  testWidgets(
    'the organizers publish an activity by its eye, a day at once, or everything once confirmed, and withdraw them the same way',
    (tester) async {
      final published = {2};
      final asked = server(
        grandCamp: () => planning(
          dayTypes: [
            {'id': 4, 'name': 'Journée normale'},
          ],
          activities: [
            for (final a in [
              lever,
              grandJeu,
              hike,
              activity(9, 'Veillée', '20:30', dayTypeId: 4),
            ])
              {...a, 'published': published.contains(a['id'])},
          ],
        ),
        more: {
          'PATCH /api/camps/1/published': (body) {
            final ids = (body['activityIds'] as List).cast<int>();
            body['published'] == true
                ? published.addAll(ids)
                : published.removeAll(ids);
            return (200, {'ok': true});
          },
        },
      );
      List<Object> sent() => [
        for (final b in asked.bodiesOf('PATCH /api/camps/1/published'))
          [b['activityIds'], b['published']],
      ];
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.textContaining('1 sur 3 publiée.'), findsOneWidget);
      await press(tester, find.byTooltip('Ne plus publier : Grand jeu'));
      expect(find.textContaining('0 sur 3 publiée.'), findsOneWidget);
      expect(find.text('Tout retirer'), findsNothing);
      await press(tester, find.byTooltip('Publier : Lever'));
      await press(tester, find.text('Publier la journée'));
      expect(find.textContaining('2 sur 3 publiées.'), findsOneWidget);
      await press(tester, find.text('Retirer la journée'));
      expect(sent(), [
        [
          [2],
          false,
        ],
        [
          [1],
          true,
        ],
        [
          [2],
          true,
        ],
        [
          [1, 2],
          false,
        ],
      ]);

      await press(tester, find.text('Tout publier'));
      expect(find.text('Publier tout le programme ?'), findsOneWidget);
      expect(sent(), hasLength(4));
      await press(tester, find.widgetWithText(FilledButton, 'Tout publier'));
      expect(sent().last, [
        [1, 2, 3],
        true,
      ]);
      expect(find.text('Tout publier'), findsNothing);
      expect(find.text('Tout retirer'), findsOneWidget);

      await press(tester, find.text('Grand jeu'));
      expect(find.textContaining('Publiée : les participants'), findsOneWidget);
    },
  );

  testWidgets(
    'a participant who leads nothing finds the camp, without making any, and reads only what is published, which does not open',
    (tester) async {
      var activities = <Map<String, dynamic>>[];
      final asked = server(
        camps: () => page(
          reads: false,
          camps: [
            camp(organizes: false, sectionIds: [3]),
          ],
        ),
        grandCamp: () => {
          ...planning(
            of: camp(organizes: false, sectionIds: [3]),
            activities: activities,
          ),
          'leaders': [],
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps');
      expect(find.text('Nouveau camp'), findsNothing);
      expect(find.text('Tu participes'), findsOneWidget);
      await press(tester, find.text('Grand camp'));
      expect(find.text('Organisé par Staff d’unité'), findsOneWidget);
      expect(
        find.text('Les organisateurs n’ont encore rien publié.'),
        findsOneWidget,
      );
      for (final only in [
        'PASS',
        'Participants',
        'Ajouter une activité',
        'Journées types',
      ]) {
        expect(find.text(only), findsNothing);
      }
      expect(find.byTooltip('Actions pour le camp'), findsNothing);

      activities = [
        activity(2, 'Grand jeu', '14:00', endsAt: '16:30', published: true),
      ];
      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Grand camp'));
      expect(find.text('14:00'), findsOneWidget);
      await press(tester, find.text('Grand jeu'));
      expect(find.byTooltip('Fermer'), findsNothing);
      expect(find.byTooltip('Ne plus publier : Grand jeu'), findsNothing);
      await press(tester, find.text('ven. 02/07'));
      expect(find.text('Rien n’est publié pour ce jour-là.'), findsOneWidget);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'a participant reads the camp’s address and how one gets there and back, and opens the address and the meeting place in Google Maps on ${platform.name}',
      (tester) async {
        final launcher = fakeUrlLauncher();
        await pumpApp(
          tester,
          server(
            grandCamp: () => planning(
              of: camp(
                organizes: false,
                address: 'Rue des Pirauds 1, 5590 Chevetogne',
              ),
              activities: [],
              journeys: [
                {
                  'way': 'outward',
                  'mode': 'train',
                  'meetingPlace': 'Gare de Bruxelles-Central',
                  'meetsAt': '08:45',
                  'note': 'Prévoir un pique-nique',
                },
                {
                  'way': 'homeward',
                  'mode': 'parents',
                  'meetingPlace': null,
                  'meetsAt': '14:00',
                  'note': null,
                },
              ],
            ),
          ),
          user: baloo,
          location: '/camps/1',
        );
        await wholePage(tester);
        final ys = [
          for (final line in [
            'Rue des Pirauds 1, 5590 Chevetogne',
            'Départ · Jeudi 01/07/2027',
            'En train',
            'Rendez-vous à 08:45',
            'Rendez-vous : Gare de Bruxelles-Central',
            'Prévoir un pique-nique',
            'Retour · Dimanche 04/07/2027',
            'Les parents viennent rechercher sur place',
            'Rendez-vous à 14:00',
          ])
            tester.getTopLeft(find.text(line)).dy,
        ];
        expect(ys, orderedEquals([...ys]..sort()));
        expect(find.byTooltip('Modifier le départ'), findsNothing);

        await press(tester, find.byTooltip('Ouvrir dans Google Maps').first);
        await press(tester, find.byTooltip('Ouvrir dans Google Maps').last);
        expect(launcher.opened, [
          (
            'https://www.google.com/maps/search/?api=1&query=Rue+des+Pirauds+1%2C+5590+Chevetogne',
            PreferredLaunchMode.externalApplication,
          ),
          (
            'https://www.google.com/maps/search/?api=1&query=Gare+de+Bruxelles-Central',
            PreferredLaunchMode.externalApplication,
          ),
        ]);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'an organizer settles the departure and the return, and changes them; a participant finds nothing of a journey not settled',
    (tester) async {
      var organizes = true;
      var journeys = <Map<String, dynamic>>[];
      final asked = server(
        grandCamp: () => planning(
          of: camp(organizes: organizes),
          activities: [],
          journeys: journeys,
        ),
        more: {
          'PATCH /api/camps/1/journeys/outward': (body) {
            journeys = [
              {'way': 'outward', ...body},
            ];
            return (200, {'ok': true});
          },
          'PATCH /api/camps/1/journeys/homeward': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/camps/1');
      await wholePage(tester);
      expect(find.text('Pas encore défini.'), findsNWidgets(2));

      await press(tester, find.byTooltip('Modifier le départ'));
      await press(tester, find.text('En train'));
      await tester.enterText(
        field('Lieu du rendez-vous (facultatif)'),
        'Gare du Midi',
      );
      await press(tester, find.text('Avec une heure de rendez-vous'));
      expect(find.text('À 09:00'), findsOneWidget);
      await tester.enterText(field('Précisions (facultatif)'), 'Quai 4');
      await press(tester, find.text('Enregistrer'));
      expect(find.text('Rendez-vous à 09:00'), findsOneWidget);
      expect(find.text('Pas encore défini.'), findsOneWidget);

      await press(tester, find.byTooltip('Modifier le départ'));
      await press(tester, find.text('En train').last);
      await press(tester, find.text('Avec une heure de rendez-vous'));
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1/journeys/outward'), [
        {
          'mode': 'train',
          'meetingPlace': 'Gare du Midi',
          'meetsAt': '09:00',
          'note': 'Quai 4',
        },
        {
          'mode': null,
          'meetingPlace': 'Gare du Midi',
          'meetsAt': null,
          'note': 'Quai 4',
        },
      ]);

      await press(tester, find.byTooltip('Modifier le retour'));
      await press(
        tester,
        find.text('Les parents viennent rechercher sur place'),
      );
      await press(tester, find.text('Enregistrer'));
      expect(asked.bodiesOf('PATCH /api/camps/1/journeys/homeward'), [
        {'mode': 'parents', 'meetingPlace': '', 'meetsAt': null, 'note': ''},
      ]);

      organizes = false;
      journeys = [];
      await press(tester, find.byTooltip('Retour'));
      await press(tester, find.text('Grand camp'));
      expect(find.text('Organisé par Meute'), findsOneWidget);
      expect(find.text('Départ et retour'), findsNothing);
    },
  );

  testWidgets('a whole patrouille takes part at once', (tester) async {
    final asked = server(
      grandCamp: () => planning(of: camp(sectionIds: [2])),
      more: {
        'GET /api/camps/1/members': (_) => (
          200,
          {
            'members': [
              member(20, 'Ikki Porc-épic', 'Troupe', patrol: 'Castors'),
              member(21, 'Rama Buffle', 'Troupe', patrol: 'Aigles'),
              member(22, 'Rikki Mangouste', 'Troupe', patrol: 'Castors'),
              member(23, 'Kaa Python', 'Troupe', leader: true),
            ],
          },
        ),
        'PATCH /api/camps/1/participants': (_) => (200, {'ok': true}),
      },
    );
    await pumpApp(tester, asked, user: baloo, location: '/camps/1');
    await wholePage(tester);
    await press(tester, find.text('Choisir les participants'));
    final ys = [
      for (final g in ['Aigles', 'Castors', 'Autres'])
        tester.getTopLeft(find.widgetWithText(CheckboxListTile, g)).dy,
    ];
    expect(ys, orderedEquals([...ys]..sort()));
    await press(tester, find.widgetWithText(CheckboxListTile, 'Castors'));
    expect(find.text('2 participants'), findsOneWidget);
    await press(tester, find.text('Enregistrer'));
    expect(asked.bodiesOf('PATCH /api/camps/1/participants'), [
      {
        'personIds': [20, 22],
      },
    ]);
  });
}
