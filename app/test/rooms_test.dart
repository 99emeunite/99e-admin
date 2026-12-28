import 'package:admin_scouts/data/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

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
  bool meetings = false,
}) => {
  'reads': reads,
  'decides': decides,
  'linked': true,
  'calendarLinked': calendarLinked,
  'meetingsLinked': meetings,
  'today': '2099-01-06',
  'sections': reads ? [_meute] : [],
  'rooms': reads ? [_chalet, _hall] : [],
  'bookings': bookings,
};

final _baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

/// A server whose bookings of any month are those of the page that are not refused, unless it lists
/// them.
FakeServer _server(Map<String, Route> routes) => FakeServer({
  'GET /api/rooms/bookings': (body) {
    final (status, page) = routes['GET /api/rooms']!(body);
    final bookings = (page as Map<String, dynamic>)['bookings'] as List;
    return (
      status,
      {
        'bookings': [
          for (final b in bookings)
            if ((b as Map)['status'] != 'refused') b,
        ],
      },
    );
  },
  ...routes,
});

/// The page whole, without scrolling.
Future<void> _wholePage(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 1800));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'an animateur books a room for their section; one already held is said by whom and when',
    (tester) async {
      final bookings = <Map<String, dynamic>>[];
      final server = _server({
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
      expect(find.text('Rien de prévu ce mois-ci.'), findsOneWidget);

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
      // The month of the booking is shown, not the one the page was on.
      expect(
        server.requests
            .lastWhere((r) => r.route == 'GET /api/rooms/bookings')
            .query['fromDay'],
        '${(sent['startsAt'] as String).substring(0, 7)}-01',
      );
    },
  );

  testWidgets(
    'the calendar of the rooms shows, month by month, the meetings and the bookings in the colour of their room, those to approve as an outline, one of several days as a band; one room at a time if asked',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        // The page has those to come only, the month those over too.
        'GET /api/rooms': (_) => (200, _page([], meetings: true)),
        'GET /api/rooms/bookings': (_) => (
          200,
          {
            'bookings': [
              _booking(
                startsAt: '2099-01-04T09:30',
                endsAt: '2099-01-04T12:00',
                canCancel: false,
              ),
              _booking(
                id: 2,
                roomId: 2,
                status: 'pending',
                startsAt: '2099-01-14T20:00',
                endsAt: '2099-01-15T00:00',
              ),
              _booking(
                id: 3,
                roomId: 2,
                startsAt: '2099-01-23T18:00',
                endsAt: '2099-01-25T10:00',
              ),
            ],
          },
        ),
        'GET /api/tasks/meetings': (_) => (
          200,
          {
            'meetings': [
              {
                'title': 'Conseil',
                'forLeaders': true,
                'section': null,
                'fromDay': '2099-01-14',
                'toDay': '2099-01-14',
                'startsAt': '20:00',
                'endsAt': '22:00',
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      await _wholePage(tester);
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      expect(find.text('janvier 2099'), findsOneWidget);
      Finder day(String label) => find.bySemanticsLabel(label);
      expect(
        day('Dimanche 04/01/2099 ; Grand local, Meute Fleur Rouge 9h30-12'),
        findsOne,
      );
      expect(
        day(
          'Mercredi 14/01/2099 ; Conseil 20-22, pour les animateurs ; Chalet, Meute Fleur Rouge 20-24, à approuver',
        ),
        findsOne,
      );
      // Until midnight: not on the next day.
      expect(day('Jeudi 15/01/2099'), findsOne);
      for (final weekend in ['Samedi 24/01/2099', 'Dimanche 25/01/2099']) {
        expect(day('$weekend ; Chalet, Meute Fleur Rouge'), findsOne);
      }

      BoxDecoration drawn(String text) =>
          tester
                  .widget<Container>(
                    find
                        .ancestor(
                          of: find.text(text),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      const green = Color(0xff33b679);
      const red = Color(0xffd50000);
      expect(drawn('Meute Fleur Rouge 9h30-12').color, green);
      expect(drawn('Meute Fleur Rouge').color, red);
      final waiting = drawn('Meute Fleur Rouge 20-24');
      expect(waiting.color, isNot(red));
      expect((waiting.border! as Border).top.color, red);

      expect(find.text('Conseil  20-22 · pour les animateurs'), findsOne);
      expect(find.text('→ dim 25'), findsOne);
      await tap(
        find.text('Meute Fleur Rouge  Chalet · Réunion · 20-24 · à approuver'),
      );
      expect(find.text('À approuver par le staff d’unité'), findsOne);
      expect(find.text('Annuler la réservation'), findsOne);

      await tap(find.text('Grand local').first);
      expect(find.textContaining('Chalet ·'), findsNothing);
      expect(day('Samedi 24/01/2099'), findsOne);
      expect(find.text('Conseil 20-22'), findsOne);

      await tap(find.byTooltip('Mois suivant'));
      expect(
        server.requests
            .lastWhere((r) => r.route == 'GET /api/rooms/bookings')
            .query,
        {'fromDay': '2099-02-01', 'toDay': '2099-02-28'},
      );
      expect(day('Lundi 02/02/2099'), findsOne);
      await tap(find.byTooltip('Liste du mois'));
      expect(day('Lundi 02/02/2099'), findsNothing);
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
      final server = _server({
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
      await _wholePage(tester);
      expect(find.text('À approuver'), findsOneWidget);
      // One of another month too.
      expect(
        find.text('Du 01/02/2099 14:00 au 02/02/2099 10:00'),
        findsOneWidget,
      );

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
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (
          200,
          _page([
            if (!cancelled) _booking(),
            _booking(
              id: 2,
              canCancel: false,
              startsAt: '2099-01-18T17:00',
              endsAt: '2099-01-18T20:00',
            ),
            _booking(id: 3, roomId: 2, status: 'refused'),
          ]),
        ),
        'DELETE /api/rooms/bookings/1': (_) {
          cancelled = true;
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      await _wholePage(tester);
      expect(find.text('Refusées par le staff d’unité'), findsOneWidget);
      expect(find.text('Retirer de la liste'), findsOneWidget);
      const others = 'Meute Fleur Rouge  Grand local · Réunion · 17-20';
      await tester.tap(find.text(others));
      await tester.pumpAndSettle();
      expect(find.text('Annuler la réservation'), findsNothing);
      await tester.tap(
        find.text('Meute Fleur Rouge  Grand local · Réunion · 14-17'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Annuler la réservation'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Annuler la réservation'),
      );
      await tester.pumpAndSettle();
      expect(cancelled, isTrue);
      expect(find.text(others), findsOneWidget);
      expect(find.textContaining('· 14-17'), findsOneWidget);
    },
  );

  testWidgets(
    'a booking says whether Google Agenda has it, and the page asks again until it does',
    (tester) async {
      var sent = false;
      final server = _server({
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
      await _wholePage(tester);
      await tester.tap(
        find.text('Meute Fleur Rouge  Grand local · Réunion · 14-17'),
      );
      await tester.pumpAndSettle();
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
    final server = _server({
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
    final server = _server({
      'GET /api/me': (_) => (200, {'user': _baloo}),
      'GET /api/rooms': (_) => (200, _page([], reads: false)),
    });
    await pumpApp(tester, server, user: _baloo, location: '/rooms');
    expect(find.textContaining('se réservent par les animateurs'), findsOne);
    expect(find.text('Réserver un local'), findsNothing);
  });

  testWidgets(
    'the unit staff opens the list of rooms from the planning, adds a room to approve and deletes one',
    (tester) async {
      final hathi = userJson(name: 'Hathi', isAdmin: false, unitStaff: true);
      final rooms = <Map<String, dynamic>>[
        {..._hall, 'id': 9, 'color': 11},
      ];
      final server = _server({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/rooms': (_) =>
            (200, {..._page([], decides: true), 'rooms': rooms}),
        'POST /api/rooms': (body) {
          rooms.add({'id': 1, ...body});
          return (201, rooms.last);
        },
        'DELETE /api/rooms/9': (_) {
          rooms.removeAt(0);
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/rooms');
      // The whole page, without scrolling.
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Liste des locaux'));
      await tester.pumpAndSettle();
      expect(find.text('Réservation confirmée d’office'), findsOneWidget);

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
      expect(server.bodiesOf('POST /api/rooms'), [
        {'name': 'Chalet', 'needsApproval': true, 'color': 2},
      ]);
      expect(find.text('À approuver par le staff d’unité'), findsOneWidget);

      await tester.tap(find.byTooltip('Supprimer Grand local'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Grand local'), findsNothing);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Réserver un local'), findsOneWidget);
    },
  );

  testWidgets(
    'without a room yet, the unit staff is led to add them, and an animateur reads who does',
    (tester) async {
      var decides = true;
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) =>
            (200, {..._page([], decides: decides), 'rooms': []}),
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms');
      await tester.tap(find.text('Ajouter les locaux'));
      await tester.pumpAndSettle();
      expect(find.text('Nouveau local'), findsOneWidget);

      decides = false;
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Aucun local pour l’instant : le staff d’unité les ajoute ici.',
        ),
        findsOneWidget,
      );
      expect(find.text('Ajouter les locaux'), findsNothing);
    },
  );

  testWidgets(
    'an animateur finds no way to the list of rooms, and reads it without changing it at its address',
    (tester) async {
      final server = _server({
        'GET /api/me': (_) => (200, {'user': _baloo}),
        'GET /api/rooms': (_) => (200, _page([])),
      });
      await pumpApp(tester, server, user: _baloo, location: '/rooms/list');
      expect(
        find.text(
          'Le staff d’unité et les administrateurs définissent les locaux.',
        ),
        findsOneWidget,
      );
      expect(find.text('Chalet'), findsOneWidget);
      expect(find.text('Nouveau local'), findsNothing);
      expect(find.byTooltip('Modifier Chalet'), findsNothing);

      await tester.tap(find.byTooltip('Retour'));
      await tester.binding.setSurfaceSize(const Size(400, 2400));
      await tester.pumpAndSettle();
      expect(find.text('Réserver un local'), findsOneWidget);
      expect(find.text('Liste des locaux'), findsNothing);
    },
  );

  testWidgets(
    'an administrator links a Google Agenda, and sends it what it misses',
    (tester) async {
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
        'GET /api/admin/calendar': (_) => (200, {'calendar': calendar}),
        'GET /api/admin/meetings': (_) => (200, {'meetings': null}),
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
        'GET /api/admin/calendar': (_) => (200, {'calendar': null}),
        'GET /api/admin/meetings': (_) => (200, {'meetings': meetings}),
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
