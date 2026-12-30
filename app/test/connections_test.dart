import 'package:admin_scouts/data/google_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'support.dart';

const _accessLost = 'Google refuse l’accès à ce compte : relie-le à nouveau.';

void main() {
  testWidgets(
    'the page says at its top what works, what is not linked and what fails: an account Google refuses, a calendar that waits or is not chosen, a backup that stopped, an e-mail that did not leave',
    (tester) async {
      final linkedAt = DateTime(2026, 12, 26).millisecondsSinceEpoch;
      Map<String, dynamic> calendar({int due = 0, bool accessLost = false}) => {
        'email': 'unite@gmail.com',
        'calendarId': 'calendar-1',
        'calendarName': '99e Admin – Locaux',
        'linkedAt': linkedAt,
        'due': due,
        'accessLost': accessLost,
      };
      Map<String, dynamic> meetings({
        String? calendarId = 'c1',
        bool accessLost = false,
        bool writes = true,
        int due = 0,
      }) => {
        'email': 'reunions@gmail.com',
        'calendarId': calendarId,
        'calendarName': calendarId == null ? null : 'Réunions',
        'linkedAt': linkedAt,
        'accessLost': accessLost,
        'writes': writes,
        'due': due,
      };
      Map<String, dynamic> drive({int? backedUpAt, bool accessLost = false}) =>
          {
            'email': 'drive@gmail.com',
            'folderId': 'folder-1',
            'folderName': '99e Admin',
            'linkedAt': linkedAt,
            'backup': {'at': backedUpAt},
            'accessLost': accessLost,
          };
      Map<String, dynamic> email({String? error}) => {
        'id': 1,
        'kind': 'test',
        'to': ['akela@example.be'],
        'subject': 'E-mail d’essai de 99e Admin',
        'sentBy': 'Akela',
        'sentAt': linkedAt,
        'error': error,
      };
      const smtp = {
        'host': 'smtp.example.be',
        'port': 587,
        'user': null,
        'from': '99e Admin <compta@example.be>',
        'onlyTo': [],
      };
      var answers = <String, dynamic>{
        'calendar': calendar(),
        'meetings': meetings(),
        'drive': drive(backedUpAt: DateTime.now().millisecondsSinceEpoch),
        'mail': smtp,
        'emails': [email()],
      };
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          for (final part in ['calendar', 'meetings', 'drive'])
            'GET /api/admin/$part': (_) => (200, {part: answers[part]}),
          'GET /api/admin/mail': (_) =>
              (200, {'mail': answers['mail'], 'emails': answers['emails']}),
        }),
      );
      Future<void> open() async {
        await tester.pumpWidget(const SizedBox());
        await pumpApp(
          tester,
          server,
          user: userJson(),
          location: '/admin/connections',
        );
        await wholePage(tester);
      }

      final failing = Theme.of;
      Color? colorOf(String text) =>
          tester.widget<Text>(find.text(text)).style?.color;
      Color errorColor(String text) =>
          failing(tester.element(find.text(text))).colorScheme.error;

      await open();
      for (final working in [
        'Agenda des locaux : relié à unite@gmail.com',
        'Agenda des réunions : relié à reunions@gmail.com',
        'Google Drive : relié à drive@gmail.com',
        'E-mails : envoyés par smtp.example.be',
      ]) {
        expect(colorOf(working), isNull, reason: working);
      }
      expect(find.text(_accessLost), findsNothing);

      answers = {
        'calendar': null,
        'meetings': null,
        'drive': null,
        'mail': null,
        'emails': [],
      };
      await open();
      for (final off in [
        'Agenda des locaux : non relié',
        'Agenda des réunions : non relié',
        'Google Drive : non relié',
        'E-mails : aucun serveur d’envoi',
      ]) {
        expect(colorOf(off), isNull, reason: off);
      }

      answers = {
        'calendar': calendar(due: 2),
        'meetings': meetings(calendarId: null),
        'drive': drive(
          backedUpAt: DateTime(2026, 1, 5, 0, 12).millisecondsSinceEpoch,
        ),
        'mail': smtp,
        'emails': [email(error: 'SMTP: « 535 » to AUTH PLAIN'), email()],
      };
      await open();
      for (final failing in [
        'Agenda des locaux : 2 changements en attente',
        'Agenda des réunions : aucun calendrier choisi',
        'Google Drive : la sauvegarde ne se fait plus',
        'E-mails : le dernier n’est pas parti',
      ]) {
        expect(colorOf(failing), errorColor(failing), reason: failing);
      }

      answers = {
        'calendar': calendar(due: 1, accessLost: true),
        'meetings': meetings(accessLost: true),
        'drive': drive(accessLost: true),
        'mail': smtp,
        'emails': [email(), email(error: 'SMTP: « 535 » to AUTH PLAIN')],
      };
      await open();
      for (final refused in [
        'Agenda des locaux : Google refuse l’accès',
        'Agenda des réunions : Google refuse l’accès',
        'Google Drive : Google refuse l’accès',
      ]) {
        expect(colorOf(refused), errorColor(refused), reason: refused);
      }
      expect(find.text(_accessLost), findsNWidgets(3));

      for (final (link, waiting) in [
        (
          meetings(writes: false),
          'Agenda des réunions : à relier à nouveau, pour recevoir le calendrier',
        ),
        (meetings(due: 1), 'Agenda des réunions : 1 changement en attente'),
        (meetings(due: 4), 'Agenda des réunions : 4 changements en attente'),
      ]) {
        answers = {...answers, 'meetings': link};
        await open();
        expect(colorOf(waiting), errorColor(waiting), reason: waiting);
      }
      expect(colorOf('E-mails : envoyés par smtp.example.be'), isNull);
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
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/calendar': (_) => (200, {'calendar': calendar}),
          'POST /api/admin/calendar': (_) =>
              (200, {'calendar': calendar = linked(2)}),
          'POST /api/admin/calendar/send': (_) =>
              (200, {'calendar': calendar = linked(0)}),
          'DELETE /api/admin/calendar': (_) {
            calendar = null;
            return (200, {'ok': true});
          },
        }),
      );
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
        location: '/admin/connections',
      );
      await wholePage(tester);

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

      await tester.tap(find.byTooltip('Délier l’agenda des locaux'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Délier'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun Google Agenda n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'an account that has the calendar already: the administrator is offered it or a new one, and may choose later',
    (tester) async {
      var calendar = <String, dynamic>{
        'email': 'unite@gmail.com',
        'calendarId': null,
        'calendarName': '99e Admin – Locaux',
        'linkedAt': DateTime(2026, 12, 26).millisecondsSinceEpoch,
        'due': 3,
      };
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'POST /api/admin/calendar': (_) => (200, {'calendar': calendar}),
          'GET /api/admin/calendar/calendars': (_) => (
            200,
            {
              'calendars': [
                {'id': 'old', 'firstDay': '2026-09-05'},
                {'id': 'empty', 'firstDay': null},
              ],
            },
          ),
          'PATCH /api/admin/calendar': (body) {
            calendar = {
              ...calendar,
              'calendarId': body['calendarId'] ?? 'new',
              'due': 0,
            };
            return (200, {'calendar': calendar});
          },
        }),
      );
      final google = FakeGoogleAuth(
        [],
        givesServerCode: true,
        accessCodes: ['code-1', 'code-2'],
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: google,
        location: '/admin/connections',
      );
      await wholePage(tester);
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Relier un Google Agenda'));
      expect(
        find.text('2 calendriers « 99e Admin – Locaux » existent déjà'),
        findsOneWidget,
      );
      expect(find.text('Aucun événement'), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      expect(find.text('Aucun calendrier choisi'), findsOneWidget);
      expect(find.textContaining('pas encore dans l’agenda'), findsNothing);
      expect(server.bodiesOf('PATCH /api/admin/calendar'), isEmpty);

      await tap(find.text('Choisir le calendrier'));
      await tap(find.text('Premier événement le 05/09/2026'));
      expect(find.text('99e Admin – Locaux'), findsOneWidget);
      expect(find.text('Choisir le calendrier'), findsNothing);

      calendar = {...calendar, 'calendarId': null};
      await tap(find.text('Relier un autre compte'));
      await tap(find.text('Créer un nouveau calendrier'));
      expect(server.bodiesOf('PATCH /api/admin/calendar'), [
        {'calendarId': 'old'},
        {'calendarId': null},
      ]);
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
        'accessLost': false,
        'writes': true,
        'due': 0,
      };
      final names = {'c1': 'Réunions', 'c2': 'Camps'};
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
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
        }),
      );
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
        location: '/admin/connections',
      );
      await wholePage(tester);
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

  testWidgets(
    'an administrator chooses the calendar of the drafts among the others of the account once the meetings’ is chosen, changes it, and gives it up',
    (tester) async {
      final names = {'c1': 'Réunions', 'c2': 'Camps', 'c3': 'Brouillon'};
      Map<String, dynamic> linked(String? draftId) => {
        'email': 'unite@gmail.com',
        'calendarId': 'c1',
        'calendarName': 'Réunions',
        'draftCalendarId': draftId,
        'draftCalendarName': names[draftId],
        'linkedAt': DateTime(2026, 12, 26).millisecondsSinceEpoch,
        'accessLost': false,
        'writes': true,
        'due': 0,
      };
      var meetings = linked(null);
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/meetings': (_) => (200, {'meetings': meetings}),
          'GET /api/admin/meetings/calendars': (_) => (
            200,
            {
              'calendars': [
                for (final MapEntry(:key, :value) in names.entries)
                  {'id': key, 'name': value},
              ],
            },
          ),
          'PATCH /api/admin/meetings/draft': (body) => (
            200,
            {'meetings': meetings = linked(body['calendarId'] as String?)},
          ),
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/connections',
      );
      await wholePage(tester);
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      final option = find.byType(SimpleDialogOption);
      await tap(find.text('Choisir l’agenda brouillon'));
      expect(
        find.descendant(of: option, matching: find.text('Réunions')),
        findsNothing,
      );
      await tap(find.widgetWithText(SimpleDialogOption, 'Brouillon'));
      expect(
        find.text('Agenda brouillon, pour les années scoutes suivantes'),
        findsOneWidget,
      );

      await tap(find.text('Changer de calendrier'));
      expect(
        find.descendant(of: option, matching: find.text('Brouillon')),
        findsNothing,
      );
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tap(find.text('Changer d’agenda brouillon'));
      await tap(find.widgetWithText(SimpleDialogOption, 'Camps'));
      await tap(find.text('Changer d’agenda brouillon'));
      await tap(find.text('Aucun : ne plus tenir de brouillon'));
      expect(server.bodiesOf('PATCH /api/admin/meetings/draft'), [
        {'calendarId': 'c3'},
        {'calendarId': 'c2'},
        {'calendarId': null},
      ]);
      expect(find.text('Choisir l’agenda brouillon'), findsOneWidget);
      expect(
        find.text('Agenda brouillon, pour les années scoutes suivantes'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'an account linked for the meetings when the app only read them is to be linked again for the schedule; once it is, an administrator sends the changes Google Agenda has yet to receive',
    (tester) async {
      Map<String, dynamic> linked({bool writes = true, int due = 0}) => {
        'email': 'unite@gmail.com',
        'calendarId': 'c1',
        'calendarName': 'Réunions',
        'linkedAt': DateTime(2026, 12, 26).millisecondsSinceEpoch,
        'accessLost': false,
        'writes': writes,
        'due': due,
      };
      var meetings = linked(writes: false, due: 2);
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/meetings': (_) => (200, {'meetings': meetings}),
          'POST /api/admin/meetings': (_) =>
              (200, {'meetings': meetings = linked(due: 2)}),
          'POST /api/admin/meetings/send': (_) =>
              (200, {'meetings': meetings = linked()}),
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth(
          [],
          givesServerCode: true,
          accessCodes: ['code-1'],
        ),
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(
        find.textContaining('relie-le à nouveau pour que le Calendrier'),
        findsOneWidget,
      );
      expect(find.text('Envoyer maintenant'), findsNothing);

      await tester.tap(find.text('Relier un autre compte pour les réunions'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '2 changements du Calendrier ne sont pas encore dans l’agenda.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Envoyer maintenant'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/meetings/send'), hasLength(1));
      expect(find.textContaining('changements du Calendrier'), findsNothing);
      expect(
        find.text('Agenda des réunions : relié à unite@gmail.com'),
        findsOneWidget,
      );
    },
  );
}
