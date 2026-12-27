import 'package:admin_scouts/data/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

const _hall = {
  'id': 1,
  'name': 'Grand local',
  'needsApproval': false,
  'color': 2,
};
const _chalet = {'id': 2, 'name': 'Chalet', 'needsApproval': true, 'color': 11};
const _meute = {
  'id': 7,
  'name': 'Meute Fleur Rouge',
  'branch': 'louveteaux',
  'deskCode': null,
  'deskName': null,
};

Map<String, dynamic> _booking({
  int id = 1,
  int roomId = 1,
  String startsAt = '2099-01-18T14:00',
  String endsAt = '2099-01-18T17:00',
  String status = 'confirmed',
  bool canCancel = true,
  bool? inCalendar,
}) => {
  'id': id,
  'roomId': roomId,
  'section': 'Meute Fleur Rouge',
  'title': 'Réunion',
  'startsAt': startsAt,
  'endsAt': endsAt,
  'status': status,
  'inCalendar': inCalendar,
  'bookedBy': 'Baloo',
  'canCancel': canCancel,
};

Map<String, dynamic> _page(
  List<Map<String, dynamic>> bookings, {
  bool reads = true,
  bool decides = false,
  bool calendarLinked = true,
}) => {
  'reads': reads,
  'decides': decides,
  'linked': true,
  'calendarLinked': calendarLinked,
  'sections': reads ? [_meute] : [],
  'rooms': reads ? [_chalet, _hall] : [],
  'bookings': bookings,
};

final _baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

void main() {
  testWidgets(
    'an animateur books a room for their section; one already held is said by whom and when',
    (tester) async {
      final bookings = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (200, _page(bookings)),
        'POST /api/rooms/2/bookings': (_) => (
          409,
          {
            'error': 'room_taken',
            'section': 'Troupe',
            'startsAt': '2099-01-18T14:00',
            'endsAt': '2099-01-19T10:00',
          },
        ),
        'POST /api/rooms/1/bookings': (_) {
          bookings.add(_booking());
          return (201, bookings.single);
        },
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      expect(find.text('Aucune réservation à venir.'), findsOneWidget);

      await tester.tap(find.text('Réserver un local'));
      await tester.pumpAndSettle();
      expect(find.textContaining('doit approuver'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Réunion');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ce local est déjà réservé par Troupe, du 18/01/2099 14:00 au 19/01/2099 10:00.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Chalet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grand local').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('doit approuver'), findsNothing);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      final sent = server.bodiesOf('POST /api/rooms/1/bookings').single;
      expect(sent['sectionId'], 7);
      expect(sent['title'], 'Réunion');
      expect(sent['startsAt'], matches(r'^\d{4}-\d{2}-\d{2}T14:00$'));
      expect(sent['endsAt'], matches(r'^\d{4}-\d{2}-\d{2}T17:00$'));
      expect(find.text('Grand local · Réunion'), findsOneWidget);
      expect(find.text('Dimanche 18/01/2099'), findsOneWidget);
      expect(find.text('14:00 – 17:00'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff accepts or refuses the bookings that wait, listed apart',
    (tester) async {
      var bookings = [
        _booking(),
        _booking(id: 2, roomId: 2, status: 'pending'),
        _booking(
          id: 3,
          roomId: 2,
          status: 'pending',
          startsAt: '2099-02-01T14:00',
          endsAt: '2099-02-02T10:00',
        ),
      ];
      void drop(int id) =>
          bookings = bookings.where((b) => b['id'] != id).toList();
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (200, _page(bookings, decides: true)),
        'POST /api/rooms/bookings/2/decision': (_) {
          drop(2);
          return (200, {'ok': true});
        },
        'POST /api/rooms/bookings/3/decision': (_) {
          drop(3);
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      expect(find.text('À approuver'), findsOneWidget);
      expect(find.text('14:00 – 02/02/2099 10:00'), findsOneWidget);

      await tester.tap(find.text('Accepter').first);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/rooms/bookings/2/decision'), [
        {'accept': true},
      ]);

      await tester.tap(find.text('Refuser'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Refuser'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/rooms/bookings/3/decision'), [
        {'accept': false},
      ]);
      expect(find.text('À approuver'), findsNothing);
    },
  );

  testWidgets(
    'a member cancels their section’s booking, not another’s, and reads that one was refused',
    (tester) async {
      var cancelled = false;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (
          200,
          _page([
            if (!cancelled) _booking(),
            _booking(id: 2, canCancel: false, startsAt: '2099-01-18T17:00'),
            _booking(id: 3, roomId: 2, status: 'refused'),
          ]),
        ),
        'DELETE /api/rooms/bookings/1': (_) {
          cancelled = true;
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      expect(find.text('Refusée par le staff d’unité'), findsOneWidget);
      await tester.tap(find.byTooltip('Annuler la réservation'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Annuler la réservation'),
      );
      await tester.pumpAndSettle();
      expect(cancelled, isTrue);
      expect(find.byTooltip('Annuler la réservation'), findsNothing);
    },
  );

  testWidgets(
    'a booking says whether Google Agenda has it, and the page asks again until it does',
    (tester) async {
      var sent = false;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (
          200,
          _page([
            _booking(inCalendar: sent),
            _booking(id: 2, roomId: 2, status: 'pending'),
          ]),
        ),
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      expect(
        find.text('Pas encore synchronisée avec Google Agenda'),
        findsOneWidget,
      );
      sent = true;
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Synchronisée avec Google Agenda'), findsOneWidget);
      expect(find.textContaining('Pas encore synchronisée'), findsNothing);
    },
  );

  testWidgets('without a Google Agenda linked, the unit staff reads it', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': _baloo}),
      'GET /api/rooms': (_) =>
          (200, _page([_booking()], decides: true, calendarLinked: false)),
    });
    await pumpApp(tester, server, user: _baloo, location: '/rooms');
    expect(find.textContaining('Aucun Google Agenda n’est relié'), findsOne);
    expect(find.textContaining('ynchronisée avec'), findsNothing);
  });

  testWidgets('a cub reads who books the rooms, and none of them', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': _baloo}),
      'GET /api/rooms': (_) => (200, _page([], reads: false)),
    });
    await pumpApp(tester, server, user: _baloo, location: '/rooms');
    expect(find.textContaining('se réservent par les animateurs'), findsOne);
    expect(find.text('Réserver un local'), findsNothing);
  });

  testWidgets(
    'an administrator adds a room to approve, links a Google Agenda, and sends it what it misses',
    (tester) async {
      final rooms = <Map<String, dynamic>>[
        {..._hall, 'id': 9, 'color': 11},
      ];
      Map<String, dynamic>? calendar;
      Map<String, dynamic> linked(int due) => {
        'email': 'unite@gmail.com',
        'calendarId': 'calendar-1',
        'calendarName': '99e Admin – Locaux',
        'linkedAt': DateTime(2026, 12, 26).millisecondsSinceEpoch,
        'due': due,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1', googleCode: true)),
        'GET /api/admin/rooms': (_) =>
            (200, {'rooms': rooms, 'fixedTasks': [], 'calendar': calendar}),
        'POST /api/admin/rooms': (body) {
          rooms.add({'id': 1, ...body});
          return (201, rooms.last);
        },
        'POST /api/admin/calendar': (_) =>
            (200, {'calendar': calendar = linked(2)}),
        'POST /api/admin/calendar/send': (_) =>
            (200, {'calendar': calendar = linked(0)}),
        'DELETE /api/admin/calendar': (_) {
          calendar = null;
          return (200, {'ok': true});
        },
      });
      final google = FakeGoogleAuth(
        [],
        givesServerCode: true,
        accessCodes: ['code-1'],
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: google,
        location: '/admin/rooms',
      );
      // The whole page, without scrolling.
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nouveau local'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Chalet');
      // A colour no other room has, until one is chosen.
      expect(find.text('Couleur : Sauge'), findsOneWidget);
      await tester.tap(find.byTooltip('Tomate, déjà celle de Grand local'));
      await tester.pumpAndSettle();
      expect(
        find.text('Couleur : Tomate, déjà celle de Grand local'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Sauge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Réservations à approuver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/rooms'), [
        {'name': 'Chalet', 'needsApproval': true, 'color': 2},
      ]);
      expect(find.text('À approuver par le staff d’unité'), findsOneWidget);

      await tester.tap(find.text('Relier un Google Agenda'));
      await tester.pumpAndSettle();
      expect(google.accessesAsked, [GoogleAccess.calendar]);
      expect(server.bodiesOf('POST /api/admin/calendar'), [
        {'code': 'code-1'},
      ]);
      expect(find.text('99e Admin – Locaux'), findsOneWidget);
      expect(
        find.text('Agenda de unite@gmail.com, relié le 26/12/2026'),
        findsOneWidget,
      );
      expect(
        find.text('2 changements ne sont pas encore dans l’agenda.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Envoyer maintenant'));
      await tester.pumpAndSettle();
      expect(find.textContaining('pas encore dans l’agenda'), findsNothing);

      await tester.tap(find.byTooltip('Délier'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Délier'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun Google Agenda n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'an administrator defines the fixed tasks: a name, a logo and a colour, changes one and deletes one',
    (tester) async {
      final fixedTasks = <Map<String, dynamic>>[
        {'id': 1, 'name': 'Balayer', 'icon': 'broom', 'color': 11},
      ];
      var refused = true;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, {'setupNeeded': false, 'setupCodeRequired': false}),
        'GET /api/admin/rooms': (_) =>
            (200, {'rooms': [], 'fixedTasks': fixedTasks, 'calendar': null}),
        'POST /api/admin/fixed-tasks': (body) {
          if (refused) {
            refused = false;
            return (409, {'error': 'fixed_task_name_taken'});
          }
          fixedTasks.add({'id': 2, ...body});
          return (201, fixedTasks.last);
        },
        'PATCH /api/admin/fixed-tasks/1': (body) =>
            (200, fixedTasks[0] = {'id': 1, ...body}),
        'DELETE /api/admin/fixed-tasks/1': (_) {
          fixedTasks.removeAt(0);
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: userJson(), location: '/admin/rooms');
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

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
      expect(server.bodiesOf('POST /api/admin/fixed-tasks').last, {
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
      expect(server.bodiesOf('PATCH /api/admin/fixed-tasks/1'), [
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
    },
  );

  testWidgets(
    'an administrator links a Google account for the meetings, chooses their calendar, another one, and unlinks it',
    (tester) async {
      Map<String, dynamic>? meetings;
      Map<String, dynamic> linked(String? id, String? name) => {
        'email': 'unite@gmail.com',
        'calendarId': id,
        'calendarName': name,
        'linkedAt': DateTime(2026, 12, 26).millisecondsSinceEpoch,
      };
      final names = {'c1': 'Réunions', 'c2': 'Camps'};
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1', googleCode: true)),
        'GET /api/admin/rooms': (_) => (
          200,
          {
            'rooms': [],
            'fixedTasks': [],
            'calendar': null,
            'meetings': meetings,
          },
        ),
        'POST /api/admin/meetings': (_) =>
            (200, {'meetings': meetings = linked(null, null)}),
        'GET /api/admin/meetings/calendars': (_) => (
          200,
          {
            'calendars': [
              for (final MapEntry(:key, :value) in names.entries)
                {'id': key, 'name': value},
            ],
          },
        ),
        'PATCH /api/admin/meetings': (body) {
          final id = body['calendarId'] as String;
          return (200, {'meetings': meetings = linked(id, names[id])});
        },
        'DELETE /api/admin/meetings': (_) {
          meetings = null;
          return (200, {'ok': true});
        },
      });
      final google = FakeGoogleAuth(
        [],
        givesServerCode: true,
        accessCodes: ['code-1'],
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: google,
        location: '/admin/rooms',
      );
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Relier l’agenda des réunions'));
      expect(google.accessesAsked, [GoogleAccess.meetings]);
      expect(server.bodiesOf('POST /api/admin/meetings'), [
        {'code': 'code-1'},
      ]);
      await tap(find.widgetWithText(SimpleDialogOption, 'Réunions'));
      expect(find.text('Agenda de unite@gmail.com'), findsOneWidget);

      await tap(find.text('Changer de calendrier'));
      await tap(find.text('Camps'));
      expect(find.text('Camps'), findsOneWidget);
      expect(server.bodiesOf('PATCH /api/admin/meetings'), [
        {'calendarId': 'c1'},
        {'calendarId': 'c2'},
      ]);

      await tap(find.byTooltip('Délier les réunions'));
      await tap(find.widgetWithText(FilledButton, 'Délier'));
      expect(
        find.text('Aucun calendrier des réunions n’est relié.'),
        findsOneWidget,
      );
    },
  );
}
