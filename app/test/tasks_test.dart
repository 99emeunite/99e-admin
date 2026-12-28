import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/planning/month_grid.dart';
import 'package:admin_scouts/ui/tasks/task_dialog.dart';
import 'package:admin_scouts/ui/tasks/turn_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;
import 'package:qr_flutter/qr_flutter.dart';

import 'support.dart';

Map<String, dynamic> _section(int id, String name, String branch) => {
  'id': id,
  'name': name,
  'branch': branch,
  'deskCode': null,
  'deskName': null,
};
final _meute = _section(7, 'Meute Fleur Rouge', 'louveteaux');
final _troupe = _section(8, 'Troupe', 'eclaireurs');
final _staff = _section(9, 'Staff d’unité', 'staff');

const _broom = {'id': 3, 'name': 'Balayer', 'icon': 'broom', 'color': 5};
const _trash = {'id': 4, 'name': 'Poubelles', 'icon': 'trash', 'color': 2};

const _bins = {
  'id': 1,
  'name': 'Sortie des poubelles',
  'fixed': null,
  'weekday': 1,
  'skippedDays': [],
  'startsAt': null,
  'endsAt': null,
};
const _cleaning = {
  'id': 2,
  'name': 'Nettoyage des communs',
  'fixed': null,
  'weekday': null,
  'skippedDays': ['2099-01-05'],
  'startsAt': '18:00',
  'endsAt': '20:00',
};

/// A Monday of the meute's, unless told otherwise.
Map<String, dynamic> _turn({
  int id = 1,
  int taskId = 1,
  bool troupe = false,
  String fromDay = '2099-01-05',
  String? toDay,
  String? doneOn,
  bool canDo = true,
  bool canOffer = true,
  String? offer,
  bool? inCalendar,
}) => {
  'id': id,
  'taskId': taskId,
  'sectionId': troupe ? 8 : 7,
  'section': troupe ? 'Troupe' : 'Meute Fleur Rouge',
  'branch': troupe ? 'eclaireurs' : 'louveteaux',
  'fromDay': fromDay,
  'toDay': toDay ?? fromDay,
  'weekday': (taskId == 2 ? _cleaning : _bins)['weekday'],
  'skippedDays': (taskId == 2 ? _cleaning : _bins)['skippedDays'],
  'doneOn': doneOn,
  'doneBy': doneOn == null ? null : 'Baloo',
  'inCalendar': inCalendar,
  'canDo': canDo,
  'canOffer': canOffer,
  'offer': offer,
};

/// As Baloo of the meute reads it on Tuesday 06/01/2099, or, with [plans], as the unit staff does.
Map<String, dynamic> _page(
  List<Map<String, dynamic>> turns, {
  bool plans = false,
  bool reads = true,
  bool meetings = false,
  List<Map<String, dynamic>> fixedTasks = const [],
  List<Map<String, dynamic>> tasks = const [_cleaning, _bins],
}) => {
  'reads': reads,
  'plans': plans,
  'linked': true,
  'calendarLinked': true,
  'meetingsLinked': meetings,
  'today': '2099-01-06',
  'sections': reads ? [plans ? _staff : _meute] : [],
  'everySection': plans ? [_meute, _troupe, _staff] : [],
  'invitable': reads ? [_meute, _troupe, _staff] : [],
  'fixedTasks': fixedTasks,
  // As the server does, only those of the turns.
  'tasks': [
    for (final task in tasks)
      if (turns.any((t) => t['taskId'] == task['id'])) task,
  ],
  'turns': turns,
};

Map<String, dynamic> _meeting(
  String? title,
  String fromDay, {
  String? toDay,
  String? from,
  String? to,
  bool forLeaders = false,
  Map<String, dynamic>? souperOf,
}) => {
  'title': title,
  'forLeaders': forLeaders,
  'section': souperOf == null
      ? null
      : {'name': souperOf['name'], 'branch': souperOf['branch']},
  'fromDay': fromDay,
  'toDay': toDay ?? fromDay,
  'startsAt': from,
  'endsAt': to,
};

final _baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

/// A server whose turns of any month are those of the page of the tasks, unless it lists them.
FakeServer _server(Map<String, Route> routes) => FakeServer({
  'GET /api/tasks/turns': (body) {
    final (status, page) = routes['GET /api/tasks']!(body);
    final {'tasks': tasks, 'turns': turns} = page as Map<String, dynamic>;
    return (status, {'tasks': tasks, 'turns': turns});
  },
  ...routes,
});

/// A bar of the month's list, by what it reads: a turn's section, then its task.
Finder _bar(String text) => find.text(text);

/// In the planning of a task, not on the page under it.
Finder _planning(Finder finder) =>
    find.descendant(of: find.byType(TaskDialog), matching: finder);

void main() {
  testWidgets(
    'an animateur opens the Tâches from the home page, and reads the month’s turns of their section, the one late first, then every section’s; a turn opens on its days and its buttons',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            _turn(id: 3, fromDay: '2098-12-29'),
            _turn(),
            _turn(
              id: 2,
              troupe: true,
              fromDay: '2099-01-12',
              canDo: false,
              canOffer: false,
            ),
            _turn(id: 4, taskId: 2, fromDay: '2099-01-05', toDay: '2099-02-01'),
            _turn(
              id: 5,
              fromDay: '2099-01-05',
              toDay: '2099-01-26',
              inCalendar: false,
            ),
          ]),
        ),
      });
      await pumpApp(tester, server, user: _baloo);
      await tester.tap(find.text('Tâches'));
      await tester.pumpAndSettle();
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      const bins = 'Meute Fleur Rouge  Sortie des poubelles';
      const cleaning = 'Meute Fleur Rouge  Nettoyage des communs';
      expect(find.text('janvier 2099'), findsOneWidget);
      // The turn late, of another month, then each on its first day of this one.
      expect(find.text('En retard'), findsOneWidget);
      expect(find.text('déc.'), findsOneWidget);
      expect(_bar(bins), findsNWidgets(3));
      expect(_bar(cleaning), findsOneWidget);
      expect(find.text('→ lun 26'), findsOneWidget);
      expect(find.text('→ 1 févr.'), findsOneWidget);
      expect(_bar('Troupe  Sortie des poubelles'), findsNothing);
      expect(find.text('Troupe'), findsNothing);
      expect(find.text('Planifier une tâche'), findsNothing);
      expect(find.text('Fait'), findsNothing);

      await tap(_bar(bins).first);
      expect(find.text('Lundi 29/12/2098'), findsOneWidget);
      expect(find.text('Fait'), findsOneWidget);
      expect(find.text('Échanger'), findsOneWidget);
      expect(find.byTooltip('Changer ce tour'), findsNothing);
      await tap(_bar(bins).last);
      expect(
        find.text('Un lundi, du 05/01/2099 au 26/01/2099'),
        findsOneWidget,
      );
      expect(
        find.text('Pas encore synchronisée avec Google Agenda'),
        findsOneWidget,
      );
      await tap(_bar(cleaning));
      expect(
        find.text('Une fois, du 05/01/2099 au 01/02/2099, de 18:00 à 20:00'),
        findsOneWidget,
      );

      await tap(find.text('Ma section'));
      // On its day of the grid, by its section's name, and in the list.
      expect(find.text('Troupe'), findsOneWidget);
      await tap(_bar('Troupe  Sortie des poubelles'));
      expect(find.text('Lundi 12/01/2099'), findsOneWidget);
      expect(find.text('Fait'), findsNothing);
      expect(find.text('Échanger'), findsNothing);
      // The page asks again until the calendar has the turn.
      await tester.pump(const Duration(seconds: 5));
    },
  );

  testWidgets(
    'a turn of a fixed task has its colour and its icon, on the grid, in the list and by the link of its offer',
    (tester) async {
      final fixed = {..._bins, 'name': 'Poubelles', 'fixed': _trash};
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([_turn()], tasks: [fixed])),
        'GET /api/tasks/offers/tok': (_) => (
          200,
          {
            'turn': _turn(),
            'own': true,
            'sections': [],
            'turns': [],
            'tasks': [fixed],
          },
        ),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.pumpAndSettle();
      const green = Color(0xff33b679);
      final bar = _bar('Meute Fleur Rouge  Poubelles');
      expect(bar, findsOneWidget);
      expect(
        tester
            .widget<Material>(
              find.ancestor(of: bar, matching: find.byType(Material)).first,
            )
            .color,
        green,
      );
      // On its day of the grid and in the list.
      expect(findIcon(AppIcons.trash), findsNWidgets(2));
      final chip = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('Meute Fleur Rouge'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect((chip.decoration! as BoxDecoration).color, green);

      // Another app: the same one would stay on its page.
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        server,
        user: _baloo,
        location: '/tasks/offers/tok',
      );
      await tester.pumpAndSettle();
      expect(find.text('Poubelles'), findsOneWidget);
      final grounds = tester.widgetList<Container>(
        find.ancestor(
          of: findIcon(AppIcons.trash),
          matching: find.byType(Container),
        ),
      );
      expect(
        [
          for (final ground in grounds.take(2))
            (ground.decoration! as BoxDecoration).color,
        ],
        [Colors.white, green],
      );
    },
  );

  group('the calendar of the planning', () {
    final fixed = {..._bins, 'name': 'Poubelles', 'fixed': _trash};

    testWidgets(
      'the unit staff reads, month by month, the meetings and the turns in the colour of their task, on a grid and in a list under it',
      (tester) async {
        var down = false;
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (
            200,
            _page([_turn()], plans: true, meetings: true, tasks: [fixed]),
          ),
          'GET /api/tasks/turns': (_) => (
            200,
            {
              'tasks': [fixed, _cleaning],
              'turns': [
                // To do on either Monday; done on the second of its days.
                _turn(fromDay: '2099-01-05', toDay: '2099-01-12'),
                _turn(
                  id: 2,
                  troupe: true,
                  fromDay: '2099-01-19',
                  toDay: '2099-01-26',
                  doneOn: '2099-01-26',
                ),
                _turn(id: 3, taskId: 2, fromDay: '2099-01-12'),
              ],
            },
          ),
          'GET /api/tasks/meetings': (_) => down
              ? (503, {'error': 'calendar_unavailable'})
              : (
                  200,
                  {
                    'meetings': [
                      _meeting(
                        'Conseil',
                        '2099-01-12',
                        from: '20:00',
                        to: '22:00',
                      ),
                    ],
                  },
                ),
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        await tester.binding.setSurfaceSize(const Size(400, 1800));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        expect(find.text('janvier 2099'), findsOneWidget);
        expect(
          server.requests
              .where((r) => r.route == 'GET /api/tasks/turns')
              .single
              .query,
          {'fromDay': '2099-01-01', 'toDay': '2099-01-31'},
        );
        Finder day(String label) =>
            find.bySemanticsLabel(RegExp('^${RegExp.escape(label)}'));
        expect(
          day('Lundi 05/01/2099 ; Poubelles, Meute Fleur Rouge'),
          findsOne,
        );
        expect(
          day(
            'Lundi 12/01/2099 ; Conseil 20-22 ; Poubelles, Meute Fleur Rouge ; Nettoyage des communs, Meute Fleur Rouge',
          ),
          findsOne,
        );
        expect(day('Lundi 26/01/2099 ; Poubelles, Troupe, faite'), findsOne);
        expect(day('Lundi 19/01/2099'), findsOne);
        final chip = tester.widget<Container>(
          find
              .ancestor(
                of: find.text('Meute Fleur Rouge').first,
                matching: find.byType(Container),
              )
              .first,
        );
        expect(
          (chip.decoration! as BoxDecoration).color,
          const Color(0xff33b679),
        );
        expect(find.text('Conseil 20-22'), findsOneWidget);

        // Under the grid, the month: the turn late, then each day's meetings and turns.
        expect(find.text('En retard'), findsOneWidget);
        expect(find.text('janv.'), findsNothing);
        expect(_bar('Conseil  20-22'), findsOneWidget);
        expect(
          _bar('Meute Fleur Rouge  Nettoyage des communs'),
          findsOneWidget,
        );
        expect(_bar('Troupe  Poubelles · faite'), findsOneWidget);
        // A day of the grid brings its own into view.
        await tap(find.text('26').first);

        down = true;
        await tap(find.byTooltip('Mois suivant'));
        expect(find.text('février 2099'), findsOneWidget);
        expect(
          server.requests
              .lastWhere((r) => r.route == 'GET /api/tasks/turns')
              .query,
          {'fromDay': '2099-02-01', 'toDay': '2099-02-28'},
        );
        expect(
          find.textContaining('Les réunions ne s’affichent pas.'),
          findsOneWidget,
        );
        // The turn late stays, under its month.
        expect(find.text('janv.'), findsOneWidget);
        expect(find.text('Conseil 20-22'), findsNothing);

        // Back to the month of today, which has no such button.
        await tap(find.byTooltip('Mois suivant'));
        await tap(find.byTooltip('Aujourd’hui'));
        expect(find.text('janvier 2099'), findsOneWidget);
        expect(find.byTooltip('Aujourd’hui'), findsNothing);
      },
    );

    testWidgets(
      'a meeting reads by its hours, short, the animateurs’ own in another colour, a souper with its section’s logo and name, and one of several days as a band over them',
      (tester) async {
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (200, _page([], meetings: true)),
          'GET /api/tasks/meetings': (_) => (
            200,
            {
              'meetings': [
                _meeting(
                  'CU',
                  '2099-01-11',
                  from: '11:00',
                  to: '13:00',
                  forLeaders: true,
                ),
                _meeting(
                  'Réunion 14-18',
                  '2099-01-11',
                  from: '14:00',
                  to: '18:00',
                ),
                _meeting('Souper meute', '2099-01-17', souperOf: _meute),
                _meeting(
                  'Réunion 9h30-',
                  '2099-01-18',
                  from: '09:30',
                  to: '17:00',
                ),
                _meeting('20-22', '2099-01-18', from: '20:00', to: '00:00'),
                _meeting(
                  'Week-end de neige',
                  '2099-01-23',
                  toDay: '2099-01-26',
                ),
              ],
            },
          ),
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        await tester.binding.setSurfaceSize(const Size(400, 1800));
        await tester.pumpAndSettle();
        Color? ground(String text) =>
            (tester
                        .widget<Container>(
                          find
                              .ancestor(
                                of: find.text(text).first,
                                matching: find.byType(Container),
                              )
                              .first,
                        )
                        .decoration!
                    as BoxDecoration)
                .color;

        // On the grid.
        expect(ground('Réunion 14-18'), const Color(0xFF011831));
        expect(ground('CU 11-13'), const Color(0xFFCFE0FA));
        expect(find.text('Réunion 9h30-17'), findsOneWidget);
        expect(find.text('Réunion 20-24'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Dimanche 11/01/2099 ; CU 11-13, pour les animateurs ; Réunion 14-18',
          ),
          findsOneWidget,
        );
        // From Friday to Sunday, then on the Monday of the next week.
        expect(find.text('WE de neige'), findsNWidgets(2));
        expect(
          find.bySemanticsLabel('Samedi 24/01/2099 ; WE de neige'),
          findsOneWidget,
        );
        // On its day of the grid and in the list.
        expect(find.text('Souper Meute Fleur Rouge'), findsNWidgets(2));
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is Image &&
                (w.image as AssetImage).assetName ==
                    'assets/logos/louveteaux.png',
          ),
          findsNWidgets(2),
        );

        // In the list.
        expect(_bar('CU  11-13 · pour les animateurs'), findsOneWidget);
        expect(_bar('Réunion  14-18'), findsOneWidget);
        expect(
          _bar('WE de neige  du 23/01/2099 au 26/01/2099'),
          findsOneWidget,
        );
        expect(find.text('→ lun 26'), findsOneWidget);

        await tester.tap(find.byTooltip('Liste du mois'));
        await tester.pumpAndSettle();
        expect(find.text('CU 11-13'), findsNothing);
        expect(_bar('CU  11-13 · pour les animateurs'), findsOneWidget);
        await tester.tap(find.byTooltip('Grille du mois'));
        await tester.pumpAndSettle();
        expect(find.text('CU 11-13'), findsOneWidget);
      },
    );

    testWidgets(
      'an animateur reads their section’s turns there, then every section’s, with the unit’s meetings, and ticks a turn done from the list',
      (tester) async {
        String? doneOn;
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (
            200,
            _page([_turn(doneOn: doneOn)], meetings: true, tasks: [fixed]),
          ),
          'GET /api/tasks/turns': (_) => (
            200,
            {
              'tasks': [fixed],
              'turns': [
                _turn(doneOn: doneOn),
                _turn(id: 2, troupe: true, fromDay: '2099-01-12'),
              ],
            },
          ),
          'GET /api/tasks/meetings': (_) => (
            200,
            {
              'meetings': [_meeting('Réunion', '2099-01-05')],
            },
          ),
          'POST /api/tasks/turns/1/done': (body) {
            doneOn = body['doneOn'] as String?;
            return (200, {'ok': true});
          },
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        await tester.binding.setSurfaceSize(const Size(400, 1800));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        final troupe = find.bySemanticsLabel(
          'Lundi 12/01/2099 ; Poubelles, Troupe',
        );
        expect(troupe, findsNothing);
        await tap(find.text('Ma section'));
        expect(troupe, findsOneWidget);
        // On its day of the grid, and in the list.
        expect(find.text('Réunion'), findsNWidgets(2));

        await tap(_bar('Meute Fleur Rouge  Poubelles'));
        await tap(find.text('Fait'));
        expect(doneOn, '2099-01-05');
        expect(_bar('Meute Fleur Rouge  Poubelles · faite'), findsOneWidget);
        expect(find.text('Faite le 05/01/2099 par Baloo'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'a turn is ticked done on its day, or on the one picked among its days so far, and unticked',
    (tester) async {
      final done = <int, String>{};
      Map<String, dynamic> tick(int id, Map<String, dynamic> body) {
        final day = body['doneOn'] as String?;
        day == null ? done.remove(id) : done[id] = day;
        return {'ok': true};
      }

      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            _turn(doneOn: done[1]),
            _turn(
              id: 4,
              taskId: 2,
              fromDay: '2099-01-04',
              toDay: '2099-01-10',
              doneOn: done[4],
            ),
            _turn(id: 6, fromDay: '2099-01-12'),
          ]),
        ),
        'POST /api/tasks/turns/1/done': (body) => (200, tick(1, body)),
        'POST /api/tasks/turns/4/done': (body) => (200, tick(4, body)),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1200));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      const bins = 'Meute Fleur Rouge  Sortie des poubelles';
      // Not the Monday to come.
      await tap(_bar(bins).last);
      expect(find.text('Lundi 12/01/2099'), findsOneWidget);
      expect(find.text('Fait'), findsNothing);

      await tap(_bar(bins).first);
      await tap(find.text('Fait'));
      expect(server.bodiesOf('POST /api/tasks/turns/1/done'), [
        {'doneOn': '2099-01-05'},
      ]);
      expect(find.text('Faite le 05/01/2099 par Baloo'), findsOneWidget);

      await tap(_bar('Meute Fleur Rouge  Nettoyage des communs'));
      await tap(find.text('Fait'));
      expect(find.text('Faite quel jour ?'), findsOneWidget);
      expect(find.text('Mardi 06/01/2099'), findsOneWidget);
      expect(find.text('Mercredi 07/01/2099'), findsNothing);
      // Taken off when the task was planned.
      expect(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Lundi 05/01/2099'),
        ),
        findsNothing,
      );
      await tap(find.text('Dimanche 04/01/2099'));
      expect(server.bodiesOf('POST /api/tasks/turns/4/done'), [
        {'doneOn': '2099-01-04'},
      ]);
      expect(find.text('Faite le 04/01/2099 par Baloo'), findsOneWidget);
      expect(find.text('Fait'), findsNothing);

      await tester.tap(find.text('Décocher').first);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/tasks/turns/4/done').last, {
        'doneOn': null,
      });
      expect(find.text('Fait'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff plans a task: its day, its hours, its period, how long a turn lasts and the sections in the order they take them',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 6}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      expect(find.textContaining('Aucune tâche planifiée'), findsOneWidget);

      await tester.tap(find.text('Planifier une tâche'));
      await tester.pumpAndSettle();
      expect(find.text('06/01/2099'), findsOneWidget);
      expect(find.text('30/03/2099'), findsOneWidget);
      expect(find.textContaining('Chaque lundi, une section'), findsOneWidget);
      expect(find.textContaining('une demi-heure après'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Sortie des poubelles');
      await tester.tap(find.text('À une heure précise'));
      await tester.pumpAndSettle();
      expect(find.text('18:00'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);
      await tester.ensureVisible(find.text('1 semaine'));
      await tester.tap(find.text('1 semaine'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 semaines').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('pendant son tour, un lundi'), findsOneWidget);
      await tester.ensureVisible(find.text('Troupe'));
      await tester.tap(find.text('Troupe'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Meute Fleur Rouge'));
      await tester.tap(find.text('Meute Fleur Rouge'));
      await tester.pumpAndSettle();
      expect(find.text('1. Troupe'), findsOneWidget);
      expect(find.text('2. Meute Fleur Rouge'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(server.bodiesOf('POST /api/tasks'), [
        {
          'name': 'Sortie des poubelles',
          'description': null,
          'fixedTaskId': null,
          'weekday': 1,
          'startsAt': '18:00',
          'endsAt': '20:00',
          'fromDay': '2099-01-06',
          'toDay': '2099-03-30',
          'skippedDays': [],
          'turnWeeks': 2,
          'turnStarts': null,
          'sectionIds': [8, 7],
        },
      ]);
      expect(find.text('Enregistrer'), findsNothing);
    },
  );

  testWidgets(
    'the unit staff picks a task among the fixed ones, or « Autre » to name one; a task planned before under a name becomes a fixed one',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page(
            [_turn(canOffer: false)],
            plans: true,
            fixedTasks: [_broom, _trash],
            tasks: [_bins],
          ),
        ),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 12}),
        'PATCH /api/tasks/1': (_) => (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      FilledButton save() =>
          tester.widget(find.widgetWithText(FilledButton, 'Enregistrer'));
      final sections = find.descendant(
        of: find.byType(FilterChip),
        matching: find.text('Meute Fleur Rouge'),
      );

      await tap(find.text('Planifier une tâche'));
      await tap(sections);
      expect(find.byType(TextField), findsNothing);
      expect(save().onPressed, isNull);
      await tap(find.text('Tâche'));
      await tap(find.text('Poubelles').last);
      expect(find.byType(TextField), findsNothing);
      await tap(find.text('Enregistrer'));
      final picked = server.bodiesOf('POST /api/tasks').single;
      expect([picked['name'], picked['fixedTaskId']], [null, 4]);

      await tap(find.text('Planifier une tâche'));
      await tap(sections);
      await tap(find.text('Tâche'));
      await tap(find.text('Autre').last);
      expect(save().onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'Tonte');
      await tester.pumpAndSettle();
      await tap(find.text('Enregistrer'));
      final named = server.bodiesOf('POST /api/tasks').last;
      expect([named['name'], named['fixedTaskId']], ['Tonte', null]);

      await tap(find.byTooltip('Modifier la tâche'));
      expect(
        find.widgetWithText(TextField, 'Sortie des poubelles'),
        findsOneWidget,
      );
      await tap(find.text('Autre'));
      await tap(find.text('Poubelles').last);
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/tasks/1'), [
        {
          'name': null,
          'description': null,
          'fixedTaskId': 4,
          'startsAt': null,
          'endsAt': null,
        },
      ]);
    },
  );

  group('the description of a task', () {
    // « Le tri » as a title, then a list whose « bac bleu » is in bold.
    const description = [
      {'insert': 'Le tri'},
      {
        'insert': '\n',
        'attributes': {'heading': 2},
      },
      {'insert': 'Le '},
      {
        'insert': 'bac bleu',
        'attributes': {'b': true},
      },
      {
        'insert': '\n',
        'attributes': {'block': 'ul'},
      },
    ];
    Finder read(String text) => find.textContaining(text, findRichText: true);

    testWidgets(
      'whoever plans a task writes it with a title, a list and bold; a blank one is none',
      (tester) async {
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (
            200,
            _page(
              [_turn(canOffer: false)],
              plans: true,
              tasks: [
                {..._bins, 'description': description},
              ],
            ),
          ),
          'POST /api/tasks': (_) => (201, {'id': 2, 'turns': 12}),
          'PATCH /api/tasks/1': (_) => (200, {'ok': true}),
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        await tester.binding.setSurfaceSize(const Size(400, 1800));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tap(find.text('Planifier une tâche'));
        await tester.enterText(find.byType(TextField), 'Poubelles');
        await tap(
          find.descendant(
            of: find.byType(FilterChip),
            matching: find.text('Troupe'),
          ),
        );
        await tap(find.byTooltip('Titre'));
        await typeRichText(tester, 'Le tri');
        await typeRichText(tester, '\n');
        await tap(find.byTooltip('Liste à puces'));
        await typeRichText(tester, 'Le ');
        await tap(find.byTooltip('Gras'));
        await typeRichText(tester, 'bac bleu');
        await tap(find.text('Enregistrer'));
        expect(
          server.bodiesOf('POST /api/tasks').single['description'],
          description,
        );

        await tap(find.byTooltip('Modifier la tâche'));
        expect(read('bac bleu'), findsOneWidget);
        await eraseRichText(tester);
        await tap(find.text('Enregistrer'));
        expect(server.bodiesOf('PATCH /api/tasks/1').single, {
          'name': 'Sortie des poubelles',
          'description': null,
          'fixedTaskId': null,
          'startsAt': null,
          'endsAt': null,
        });
      },
    );

    testWidgets(
      'whoever picks a fixed task reads its description, and does not send it',
      (tester) async {
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (
            200,
            _page(
              [],
              plans: true,
              fixedTasks: [
                _broom,
                {..._trash, 'description': description},
              ],
            ),
          ),
          'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 12}),
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        await tester.binding.setSurfaceSize(const Size(400, 1600));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.ensureVisible(finder);
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }

        await tap(find.text('Planifier une tâche'));
        await tap(find.text('Tâche'));
        await tap(find.text('Balayer').last);
        expect(find.text('Description'), findsNothing);
        await tap(find.text('Balayer'));
        await tap(find.text('Poubelles').last);
        expect(read('bac bleu'), findsOneWidget);
        expect(find.byTooltip('Gras'), findsNothing);
        await tap(find.text('Troupe'));
        await tap(find.text('Enregistrer'));
        final sent = server.bodiesOf('POST /api/tasks').single;
        expect([sent['fixedTaskId'], sent['description']], [4, null]);
      },
    );

    testWidgets(
      'an animateur opens it from a turn, and from the link of an offer; a task without one has nothing to open',
      (tester) async {
        final tasks = [
          _cleaning,
          {..._bins, 'description': description},
        ];
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (
            200,
            _page([
              _turn(),
              _turn(id: 4, taskId: 2, toDay: '2099-02-01'),
            ], tasks: tasks),
          ),
          'GET /api/tasks/offers/tok': (_) => (
            200,
            {
              'turn': _turn(troupe: true),
              'own': false,
              'sections': [_meute],
              'turns': [],
              'tasks': tasks,
            },
          ),
        });
        await pumpApp(tester, server, user: _baloo, location: '/tasks');
        expect(read('bac bleu'), findsNothing);
        await tester.tap(_bar('Meute Fleur Rouge  Nettoyage des communs'));
        await tester.pumpAndSettle();
        expect(find.text('Description'), findsNothing);
        await tester.tap(_bar('Meute Fleur Rouge  Sortie des poubelles'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Description'));
        await tester.pumpAndSettle();
        expect(read('Le tri'), findsOneWidget);
        expect(read('bac bleu'), findsOneWidget);
        await tester.tap(find.byTooltip('Fermer'));
        await tester.pumpAndSettle();
        expect(read('bac bleu'), findsNothing);

        // Another app: the same one would stay on its page.
        await tester.pumpWidget(const SizedBox());
        await pumpApp(
          tester,
          server,
          user: _baloo,
          location: '/tasks/offers/tok',
        );
        await tester.tap(find.text('Description'));
        await tester.pumpAndSettle();
        expect(read('bac bleu'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'the unit staff takes days off the calendar of a task month by month, and puts one back',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 10}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Planifier une tâche'));
      await tester.enterText(find.byType(TextField), 'Sortie des poubelles');
      await tap(find.text('Meute Fleur Rouge'));
      expect(_planning(find.text('janvier 2099')), findsOneWidget);
      expect(find.textContaining('12 jours. Touche'), findsOneWidget);

      await tap(_planning(find.text('12')));
      await tap(_planning(find.text('19')));
      // A Tuesday.
      await tap(_planning(find.text('13')));
      expect(find.textContaining('10 jours, 2 retirés.'), findsOneWidget);
      await tap(_planning(find.text('19')));
      await tap(_planning(find.byTooltip('Mois précédent')));
      expect(_planning(find.text('janvier 2099')), findsOneWidget);
      await tap(_planning(find.byTooltip('Mois suivant')));
      expect(_planning(find.text('février 2099')), findsOneWidget);
      await tap(_planning(find.text('9')));
      expect(find.textContaining('10 jours, 2 retirés.'), findsOneWidget);
      await tap(find.text('Enregistrer'));

      expect(server.bodiesOf('POST /api/tasks').single['skippedDays'], [
        '2099-01-12',
        '2099-02-09',
      ]);
    },
  );

  testWidgets(
    'a thumb that slides across the Tâches turns the month, and across the days of a task being planned too, within its period',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> slide(Finder finder, double by) async {
        await tester.fling(finder, Offset(by, 0), 900);
        await tester.pumpAndSettle();
      }

      await slide(find.byType(MonthGrid), -150);
      expect(find.text('février 2099'), findsOne);
      await slide(find.byType(MonthGrid), 150);
      expect(find.text('janvier 2099'), findsOne);

      await tester.tap(find.text('Planifier une tâche'));
      await tester.pumpAndSettle();
      final grid = _planning(find.byType(MonthGrid));
      await tester.ensureVisible(grid);
      await slide(grid, 150);
      expect(_planning(find.text('janvier 2099')), findsOne);
      await slide(grid, -150);
      expect(_planning(find.text('février 2099')), findsOne);
      expect(find.text('janvier 2099'), findsOne);
      for (var i = 0; i < 6; i++) {
        await slide(grid, -150);
      }
      expect(
        tester
            .widget<IconButton>(
              _planning(find.widgetWithIcon(IconButton, LineIcons.caretRight)),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets(
    'a task to do once between two meetings: the unit staff chooses the days of the meetings on the calendar, where the unit’s calendar only hints at them, and takes days off the task as before',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true, meetings: true)),
        'GET /api/tasks/meetings': (_) => (
          200,
          {
            'meetings': [
              _meeting('Réunion', '2099-01-11'),
              _meeting('Conseil', '2099-01-17'),
            ],
          },
        ),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 4}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Planifier une tâche'));
      await tester.enterText(find.byType(TextField), 'Sortie des poubelles');
      expect(find.text('Réunions'), findsNothing);
      await tap(find.text('Troupe'));
      await tap(find.text('Meute Fleur Rouge'));

      await tap(find.text('1 semaine'));
      await tap(find.text('D’une réunion à la suivante').last);
      expect(
        find.textContaining('Choisis les jours de réunion'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Aucune réunion choisie. Touche les jours où l’unité se réunit : un tour finit à chacun.',
        ),
        findsOneWidget,
      );
      FilledButton save() =>
          tester.widget(find.widgetWithText(FilledButton, 'Enregistrer'));
      expect(save().onPressed, isNull);

      // Sunday the 11th, which the calendar has, a Saturday it has not, and a Monday, taken back.
      await tap(_planning(find.text('11')));
      await tap(_planning(find.text('24')));
      await tap(_planning(find.text('19')));
      expect(find.textContaining('3 réunions choisies.'), findsOneWidget);
      await tap(_planning(find.text('19')));
      expect(find.textContaining('2 réunions choisies.'), findsOneWidget);
      expect(
        find.textContaining(
          'une seule fois avant la réunion suivante, un lundi',
        ),
        findsOneWidget,
      );

      await tap(find.text('Jours de la tâche'));
      expect(find.textContaining('12 jours. Touche'), findsOneWidget);
      await tap(_planning(find.text('26')));
      // A Sunday: no day of the task's.
      await tap(_planning(find.text('18')));
      expect(find.textContaining('11 jours, 1 retiré.'), findsOneWidget);

      await tap(find.text('Réunions'));
      await tap(_planning(find.byTooltip('Mois suivant')));
      await tap(_planning(find.text('8')));
      await tap(find.text('Enregistrer'));

      final sent = server.bodiesOf('POST /api/tasks').single;
      expect(sent['turnWeeks'], isNull);
      expect(sent['turnStarts'], ['2099-01-11', '2099-01-24', '2099-02-08']);
      expect(sent['skippedDays'], ['2099-01-26']);
      expect(sent['sectionIds'], [8, 7]);
    },
  );

  testWidgets(
    'the days of the meetings are chosen without a calendar of the unit’s meetings too, and are not sent with turns of another length',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 2}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Planifier une tâche'));
      await tester.enterText(find.byType(TextField), 'Sortie des poubelles');
      await tap(find.text('Troupe'));
      await tap(find.text('1 semaine'));
      await tap(find.text('D’une réunion à la suivante').last);
      expect(find.textContaining('un tour finit à chacun.'), findsOneWidget);
      await tap(_planning(find.text('11')));
      expect(find.textContaining('1 réunion choisie.'), findsOneWidget);

      await tap(find.text('D’une réunion à la suivante'));
      await tap(find.text('2 semaines').last);
      expect(find.text('Réunions'), findsNothing);
      await tap(find.text('Enregistrer'));
      final sent = server.bodiesOf('POST /api/tasks').single;
      expect([sent['turnWeeks'], sent['turnStarts']], [2, null]);
    },
  );

  testWidgets(
    'whoever plans a task sees, on the calendar of its days, the unit’s meetings and the turns already planned',
    (tester) async {
      var down = false;
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page(
            [_turn(troupe: true, fromDay: '2099-01-12', canOffer: false)],
            plans: true,
            meetings: true,
          ),
        ),
        'GET /api/tasks/meetings': (_) => down
            ? (503, {'error': 'calendar_unavailable'})
            : (
                200,
                {
                  'meetings': [
                    _meeting(
                      'Réunion',
                      '2099-01-11',
                      from: '14:00',
                      to: '17:00',
                    ),
                    _meeting(null, '2099-01-11'),
                    _meeting('Hike', '2099-01-31', toDay: '2099-02-01'),
                  ],
                },
              ),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Planifier une tâche'));
      await tester.pumpAndSettle();
      expect(_planning(find.text('Réunion 14-17')), findsOneWidget);
      expect(_planning(find.text('Réunion sans titre')), findsOneWidget);
      expect(
        _planning(
          find.bySemanticsLabel(
            'Dimanche 11/01/2099 ; Réunion 14-17 ; Réunion sans titre',
          ),
        ),
        findsOneWidget,
      );
      // On the last day of the month, then on the first of the next.
      expect(_planning(find.text('Hike')), findsOneWidget);
      expect(
        _planning(
          find.bySemanticsLabel(
            'Lundi 12/01/2099 ; Sortie des poubelles, Troupe',
          ),
        ),
        findsOneWidget,
      );
      // What the colours stand for.
      expect(_planning(find.text('Réunion, activité')), findsOneWidget);
      expect(_planning(find.text('Sortie des poubelles')), findsOneWidget);

      await tester.ensureVisible(_planning(find.byTooltip('Mois suivant')));
      await tester.tap(_planning(find.byTooltip('Mois suivant')));
      await tester.pumpAndSettle();
      expect(_planning(find.text('Hike')), findsOneWidget);
      expect(_planning(find.text('Réunion 14-17')), findsNothing);

      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();
      down = true;
      await tester.tap(find.text('Planifier une tâche'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Les réunions ne s’affichent pas. Google Agenda ne répond pas : réessaie plus tard.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('12 jours. Touche'), findsOneWidget);
    },
  );

  testWidgets(
    'a day taken off is not sent once the task is of another weekday',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
        'POST /api/tasks': (_) => (201, {'id': 1, 'turns': 12}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Planifier une tâche'));
      await tester.enterText(find.byType(TextField), 'Sortie des poubelles');
      await tap(find.text('Meute Fleur Rouge'));
      await tap(_planning(find.text('12')));
      await tap(find.text('Le lundi'));
      await tap(find.text('Le dimanche').last);
      expect(find.textContaining('12 jours. Touche'), findsOneWidget);
      await tap(find.text('Enregistrer'));

      final sent = server.bodiesOf('POST /api/tasks').single;
      expect([sent['weekday'], sent['skippedDays']], [7, isEmpty]);
    },
  );

  testWidgets(
    'the unit staff gives a task to do once to several sections: on one day, or on one of a period; one without a day left is said so',
    (tester) async {
      var refused = false;
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([], plans: true)),
        'POST /api/tasks': (_) => refused
            ? (400, {'error': 'task_without_day'})
            : (201, {'id': 1, 'turns': 2}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> pick(Finder date, String day) async {
        await tap(date);
        await tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text(day),
          ),
        );
        await tap(find.text('OK'));
      }

      await tap(find.text('Planifier une tâche'));
      await tap(find.text('Ponctuelle'));
      await tester.enterText(find.byType(TextField), 'Grand nettoyage');
      // Today, until another day is chosen, which its end follows.
      expect(find.text('06/01/2099'), findsNWidgets(2));
      expect(find.text('Le lundi'), findsNothing);
      expect(find.text('1 semaine'), findsNothing);
      await pick(find.text('06/01/2099').first, '10');
      expect(find.text('10/01/2099'), findsNWidgets(2));
      await tap(find.text('Troupe'));
      await tap(find.text('Meute Fleur Rouge'));
      expect(find.text('Troupe'), findsOneWidget);
      expect(
        find.textContaining(
          'Chaque section choisie fait la tâche une seule fois, le 10/01/2099',
        ),
        findsOneWidget,
      );
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('POST /api/tasks').single, {
        'name': 'Grand nettoyage',
        'description': null,
        'fixedTaskId': null,
        'weekday': 6,
        'startsAt': null,
        'endsAt': null,
        'fromDay': '2099-01-10',
        'toDay': '2099-01-10',
        'skippedDays': [],
        'turnWeeks': null,
        'turnStarts': null,
        'sectionIds': [8, 7],
      });

      refused = true;
      await tap(find.text('Planifier une tâche'));
      await tap(find.text('Ponctuelle'));
      await tester.enterText(find.byType(TextField), 'Tonte');
      await pick(find.text('06/01/2099').last, '20');
      expect(find.text('N’importe quel jour'), findsOneWidget);
      expect(find.textContaining('un jour de la période'), findsOneWidget);
      await tap(find.text('Troupe'));
      await tap(find.text('Enregistrer'));
      final sent = server.bodiesOf('POST /api/tasks').last;
      expect(
        [sent['weekday'], sent['fromDay'], sent['toDay'], sent['turnWeeks']],
        [null, '2099-01-06', '2099-01-20', null],
      );
      expect(
        find.text(
          'Cette période ne compte aucun jour où faire la tâche : change-la, ou le jour de la semaine, ou remets un jour retiré.',
        ),
        findsOneWidget,
      );

      // Back to one in turn, as it starts.
      await tap(find.text('À tour de rôle'));
      expect(find.text('Le lundi'), findsOneWidget);
      expect(find.text('30/03/2099'), findsOneWidget);
      expect(find.text('1. Troupe'), findsOneWidget);
    },
  );

  testWidgets(
    'the tasks planned read their days: the date of one to do once, the weekday of one in turn',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            _turn(),
            _turn(id: 2, troupe: true, fromDay: '2099-01-12'),
            _turn(id: 3, taskId: 2, fromDay: '2099-01-10'),
            _turn(id: 4, taskId: 2, troupe: true, fromDay: '2099-01-10'),
          ], plans: true),
        ),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      expect(find.text('Le lundi'), findsOneWidget);
      expect(find.text('Samedi 10/01/2099, de 18:00 à 20:00'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff gives a turn to another section, removes a turn, renames a task and removes it',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            _turn(canOffer: false),
            _turn(id: 4, taskId: 2, canOffer: false),
          ], plans: true),
        ),
        'PATCH /api/tasks/turns/1': (_) => (200, {'ok': true}),
        'DELETE /api/tasks/turns/1': (_) => (200, {'ok': true}),
        'PATCH /api/tasks/2': (_) => (200, {'ok': true}),
        'DELETE /api/tasks/1': (_) => (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      await tester.tap(_bar('Meute Fleur Rouge  Sortie des poubelles'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Changer ce tour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Donner à une autre section'));
      await tester.pumpAndSettle();
      // Not to the section whose turn it is.
      expect(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Meute Fleur Rouge'),
        ),
        findsNothing,
      );
      await tester.ensureVisible(find.text('Troupe'));
      await tester.tap(find.text('Troupe'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/tasks/turns/1'), [
        {'sectionId': 8},
      ]);

      await tester.tap(find.byTooltip('Changer ce tour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retirer ce tour'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Sortie des poubelles, Lundi 05/01/2099, pour Meute Fleur Rouge : personne n’aura plus à le faire.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Retirer le tour'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('DELETE /api/tasks/turns/1').length, 1);

      await tester.tap(find.byTooltip('Modifier la tâche').first);
      await tester.pumpAndSettle();
      expect(find.text('Modifier la tâche'), findsOneWidget);
      expect(find.text('Sections, à tour de rôle'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Grand nettoyage');
      await tester.tap(find.text('À une heure précise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/tasks/2'), [
        {
          'name': 'Grand nettoyage',
          'description': null,
          'fixedTaskId': null,
          'startsAt': null,
          'endsAt': null,
        },
      ]);

      await tester.tap(find.byTooltip('Retirer la tâche').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Retirer la tâche'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('DELETE /api/tasks/1').length, 1);
    },
  );

  testWidgets(
    'the unit staff changes the days of a turn from its menu: to another day, whatever its weekday, or to a period on the weekday it chooses, without the days it takes off; a turn done offers no such change',
    (tester) async {
      var refused = true;
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            _turn(id: 3, fromDay: '2098-11-03', toDay: '2098-11-24'),
            _turn(canOffer: false),
            _turn(id: 2, troupe: true, doneOn: '2099-01-05'),
          ], plans: true),
        ),
        'POST /api/tasks/turns/1/days': (_) => (200, {'ok': true}),
        'POST /api/tasks/turns/3/days': (_) =>
            refused ? (409, {'error': 'turn_done'}) : (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 1600));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder inDialog(Finder finder) =>
          find.descendant(of: find.byType(TurnDaysDialog), matching: finder);
      Future<void> pick(String from, String day) async {
        await tap(inDialog(find.widgetWithText(OutlinedButton, from)).first);
        await tap(
          find.descendant(
            of: find.byType(DatePickerDialog),
            matching: find.text(day),
          ),
        );
        await tap(find.text('OK'));
      }

      const bins = 'Meute Fleur Rouge  Sortie des poubelles';
      await tap(_bar('Troupe  Sortie des poubelles · faite'));
      await tap(find.byTooltip('Changer ce tour'));
      expect(find.text('Donner à une autre section'), findsOneWidget);
      expect(find.text('Changer les dates'), findsNothing);
      await tap(find.text('Modifier la tâche'));
      expect(
        find.textContaining('valent pour tous les tours de la tâche'),
        findsOneWidget,
      );
      await tap(find.byTooltip('Annuler'));

      // A Monday put off to the Tuesday of the week after.
      await tap(_bar(bins).last);
      await tap(find.byTooltip('Changer ce tour'));
      await tap(find.text('Changer les dates'));
      expect(inDialog(find.text('Jour')), findsNothing);
      await pick('05/01/2099', '13');
      expect(inDialog(find.text('13/01/2099')), findsNWidgets(2));
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('POST /api/tasks/turns/1/days'), [
        {
          'weekday': 2,
          'fromDay': '2099-01-13',
          'toDay': '2099-01-13',
          'skippedDays': [],
        },
      ]);

      // One late since long ago, given until the end of January, on Thursdays.
      await tap(_bar(bins).first);
      await tap(find.byTooltip('Changer ce tour'));
      await tap(find.text('Changer les dates'));
      await tap(inDialog(find.text('24/11/2098')));
      await tap(find.byIcon(Icons.edit_outlined));
      await tester.enterText(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.byType(TextField),
        ),
        '31/01/2099',
      );
      await tap(find.text('OK'));
      await tap(inDialog(find.text('Le lundi')));
      await tap(find.text('Le jeudi').last);
      await tap(inDialog(find.byTooltip('Mois suivant')));
      await tap(inDialog(find.byTooltip('Mois suivant')));
      await tap(inDialog(find.text('15')));
      await tap(find.text('Enregistrer'));
      expect(find.textContaining('vient d’être coché'), findsOneWidget);
      refused = false;
      await tap(find.text('Enregistrer'));
      expect(find.byType(TurnDaysDialog), findsNothing);
      expect(server.bodiesOf('POST /api/tasks/turns/3/days').last, {
        'weekday': 4,
        'fromDay': '2098-11-03',
        'toDay': '2099-01-31',
        'skippedDays': ['2099-01-15'],
      });
    },
  );

  testWidgets(
    'a section proposes a turn to the other sections it picks, told once each',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([_turn()])),
        'POST /api/tasks/turns/1/offer': (_) => (200, {'offer': 'tok'}),
        'POST /api/tasks/turns/1/invite': (_) => (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.tap(_bar('Meute Fleur Rouge  Sortie des poubelles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Échanger'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilterChip, 'Meute Fleur Rouge'),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(FilterChip, 'Troupe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Envoyer la proposition'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/tasks/turns/1/invite'), [
        {
          'sectionIds': [_troupe['id']],
        },
      ]);
      final told = tester.widget<FilterChip>(
        find.widgetWithText(FilterChip, 'Troupe · prévenue'),
      );
      expect(told.onSelected, isNull);
      await tester.tap(find.text('Envoyer la proposition'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/tasks/turns/1/invite'), hasLength(1));
    },
  );

  testWidgets(
    'a section proposes a turn by a QR code and a link, which close once another section has taken the turn over',
    (tester) async {
      String? offer;
      var taken = false;
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (
          200,
          _page([
            taken
                ? _turn(troupe: true, canDo: false, canOffer: false)
                : _turn(offer: offer),
          ]),
        ),
        'POST /api/tasks/turns/1/offer': (_) => (200, {'offer': offer = 'tok'}),
        'DELETE /api/tasks/turns/1/offer': (_) {
          offer = null;
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await tester.tap(_bar('Meute Fleur Rouge  Sortie des poubelles'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Échanger'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      expect(find.text('http://server.test/tasks/offers/tok'), findsOneWidget);
      await tester.ensureVisible(find.text('Retirer la proposition'));
      await tester.tap(find.text('Retirer la proposition'));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Proposée à une autre section'), findsNothing);

      await tester.tap(find.text('Échanger'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Fermer : la proposition reste ouverte'));
      await tester.pumpAndSettle();
      expect(find.text('Proposée à une autre section'), findsOneWidget);

      await tester.tap(find.text('Revoir le QR code'));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      taken = true;
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Troupe a repris ce tour.'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff opens the fixed tasks from the planning and defines them: a name, a logo and a colour, changes one and deletes one',
    (tester) async {
      final hathi = userJson(name: 'Hathi', isAdmin: false, unitStaff: true);
      final fixedTasks = <Map<String, dynamic>>[
        {'id': 1, 'name': 'Balayer', 'icon': 'broom', 'color': 11},
      ];
      var refused = true;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/tasks': (_) =>
            (200, _page([], plans: true, fixedTasks: fixedTasks)),
        'POST /api/fixed-tasks': (body) {
          if (refused) {
            refused = false;
            return (409, {'error': 'fixed_task_name_taken'});
          }
          fixedTasks.add({'id': 2, ...body});
          return (201, fixedTasks.last);
        },
        'PATCH /api/fixed-tasks/1': (body) =>
            (200, fixedTasks[0] = {'id': 1, ...body}),
        'DELETE /api/fixed-tasks/1': (_) {
          fixedTasks.removeAt(0);
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/tasks');
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Tâches fixes'));
      expect(find.text('Balayer'), findsOneWidget);
      await tap(find.text('Nouvelle tâche fixe'));
      expect(find.text('Couleur : Sauge'), findsOneWidget);
      expect(find.byTooltip('Tomate, déjà celle de Balayer'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Poubelles');
      await tap(find.byTooltip('Banane'));
      await tap(find.byTooltip('Poubelle'));
      await typeRichText(tester, 'Le bac bleu');
      expect(find.text('Logo : Poubelle'), findsOneWidget);
      await tap(find.text('Enregistrer'));
      expect(find.text('Une tâche fixe porte déjà ce nom.'), findsOneWidget);
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('POST /api/fixed-tasks').last, {
        'name': 'Poubelles',
        'icon': 'trash',
        'color': 5,
        'description': [
          {'insert': 'Le bac bleu\n'},
        ],
      });
      expect(find.text('Poubelles'), findsOneWidget);

      await tap(find.byTooltip('Modifier Balayer'));
      expect(find.text('Logo : Balai'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Balayer la cour');
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/fixed-tasks/1'), [
        {
          'name': 'Balayer la cour',
          'icon': 'broom',
          'color': 11,
          'description': null,
        },
      ]);

      await tap(find.byTooltip('Supprimer Balayer la cour'));
      await tap(find.widgetWithText(FilledButton, 'Supprimer'));
      expect(find.text('Balayer la cour'), findsNothing);
      expect(find.text('Poubelles'), findsOneWidget);

      await tap(find.byTooltip('Retour'));
      expect(find.text('Planifier une tâche'), findsOneWidget);
    },
  );

  testWidgets(
    'an animateur finds no way to the fixed tasks, and reads whose they are at their address',
    (tester) async {
      final baloo = userJson(name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/tasks': (_) => (200, _page([_turn()])),
      });
      await pumpApp(tester, server, user: baloo, location: '/tasks/fixed');
      expect(
        find.textContaining('Le staff d’unité et les administrateurs'),
        findsOneWidget,
      );
      expect(find.text('Nouvelle tâche fixe'), findsNothing);

      await tester.tap(find.byTooltip('Retour'));
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      expect(find.text('Ma section'), findsOneWidget);
      expect(find.text('Tâches fixes'), findsNothing);
    },
  );

  group('the link of an offer', () {
    final kaa = userJson(id: 3, name: 'Kaa', isAdmin: false);
    Map<String, dynamic> offered({
      bool own = false,
      List<Map<String, dynamic>>? sections,
    }) => {
      'turn': _turn(canDo: false, canOffer: false),
      'own': own,
      'sections': sections ?? [_troupe],
      'turns': own
          ? []
          : [
              _turn(id: 2, troupe: true, fromDay: '2099-01-12'),
              _turn(id: 8, taskId: 2, troupe: true, fromDay: '2099-01-17'),
            ],
      'tasks': [_cleaning, _bins],
    };

    testWidgets(
      'an animateur of another section takes the turn over, or gives one of their section’s in return',
      (tester) async {
        final server = _server({
          'GET /api/me': (_) => (200, {'user': kaa}),
          'GET /api/tasks': (_) => (200, _page([])),
          'GET /api/tasks/offers/tok': (_) => (200, offered()),
          'POST /api/tasks/offers/tok': (_) => (200, {'ok': true}),
        });
        await pumpApp(tester, server, user: kaa, location: '/tasks/offers/tok');
        expect(find.text('Meute Fleur Rouge propose ce tour :'), findsOne);
        expect(find.text('Lundi 05/01/2099'), findsOneWidget);
        expect(find.text('Troupe le reprend.'), findsOneWidget);
        expect(find.text('Reprendre ce tour'), findsOneWidget);
        expect(find.text('Donner : Nettoyage des communs'), findsOneWidget);
        expect(
          find.text('Samedi 17/01/2099, de 18:00 à 20:00'),
          findsOneWidget,
        );

        await tester.tap(find.text('Donner : Sortie des poubelles'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Échanger les deux tours'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/tasks/offers/tok'), [
          {'sectionId': 8, 'turnId': 2},
        ]);
        expect(find.text('Les deux tours sont échangés.'), findsOneWidget);
        expect(find.text('Tâches'), findsOneWidget);
      },
    );

    testWidgets('taking the turn over without giving one sends no turn', (
      tester,
    ) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': kaa}),
        'GET /api/tasks': (_) => (200, _page([])),
        'GET /api/tasks/offers/tok': (_) => (200, offered()),
        'POST /api/tasks/offers/tok': (_) => (200, {'ok': true}),
      });
      await pumpApp(tester, server, user: kaa, location: '/tasks/offers/tok');
      await tester.tap(find.text('Reprendre ce tour'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/tasks/offers/tok'), [
        {'sectionId': 8, 'turnId': null},
      ]);
      expect(
        find.text('Ce tour est maintenant celui de ta section.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'an animateur of the same section, or of none, reads who may take it; a link that is over says so',
      (tester) async {
        var answer = (200, offered(own: true, sections: []));
        final server = _server({
          'GET /api/me': (_) => (200, {'user': _baloo}),
          'GET /api/tasks': (_) => (200, _page([])),
          'GET /api/tasks/offers/tok': (_) => answer,
        });
        Future<void> open() async {
          await pumpApp(
            tester,
            server,
            user: _baloo,
            location: '/tasks/offers/tok',
          );
        }

        await open();
        expect(find.textContaining('un tour de ta section'), findsOne);
        expect(find.text('Reprendre ce tour'), findsNothing);

        answer = (200, offered(sections: []));
        await tester.pumpWidget(const SizedBox());
        await open();
        expect(find.textContaining('Seul un animateur d’une autre'), findsOne);

        answer = (404, {'error': 'offer_gone'});
        await tester.pumpWidget(const SizedBox());
        await open();
        expect(
          find.textContaining('Cette proposition n’est plus valable'),
          findsOne,
        );
      },
    );
  });

  testWidgets(
    'on a wide screen, the wheel scrolls the tasks wherever the mouse is, at the sides of the page too',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/tasks': (_) => (200, _page([_turn()])),
      });
      await pumpApp(tester, server, user: _baloo, location: '/tasks');
      await expectWheelScrollsAnywhere(tester, find.text('janvier 2099'));
    },
  );

  testWidgets('a cub reads whose the tasks are, and none of them', (
    tester,
  ) async {
    final server = _server({
      'GET /api/me': (_) => (200, {'user': _baloo}),
      'GET /api/tasks': (_) => (200, _page([], reads: false)),
    });
    await pumpApp(tester, server, user: _baloo, location: '/tasks');
    expect(find.textContaining('sont celles des sections'), findsOneWidget);
    expect(find.text('Toutes les sections'), findsNothing);
  });
}
