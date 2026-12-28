import 'package:admin_scouts/ui/icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  final sentAt = DateTime(2026, 12, 15, 9, 5).millisecondsSinceEpoch;
  Map<String, dynamic> email({String? error}) => {
    'id': 1,
    'kind': 'test',
    'to': ['akela@example.be'],
    'subject': 'E-mail d’essai de 99e Admin',
    'sentBy': 'Akela',
    'sentAt': sentAt,
    'error': error,
  };
  Map<String, dynamic> setup({String? user, List<String> onlyTo = const []}) =>
      {
        'host': 'mailpit',
        'port': 1025,
        'user': user,
        'from': '99e Admin <compta@example.be>',
        'onlyTo': onlyTo,
      };

  testWidgets(
    'an administrator reads where the e-mails go, sends themself a test e-mail and finds it in the list',
    (tester) async {
      var emails = <Map<String, dynamic>>[];
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/mail': (_) =>
              (200, {'mail': setup(), 'emails': emails}),
          'POST /api/admin/mail/test': (_) {
            emails = [email()];
            return (201, emails.single);
          },
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(find.text('Envoi par mailpit:1025'), findsOneWidget);
      expect(find.text('Sans identifiant'), findsOneWidget);
      expect(
        find.text('Au nom de 99e Admin <compta@example.be>'),
        findsOneWidget,
      );
      expect(find.textContaining('Seules ces adresses'), findsNothing);
      expect(
        find.text('Il part à ton adresse, akela@example.be.'),
        findsOneWidget,
      );
      expect(find.text('Aucun e-mail pour l’instant.'), findsOneWidget);

      await tester.tap(find.text('Envoyer un e-mail d’essai'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/mail/test'), [
        <String, dynamic>{},
      ]);
      expect(
        find.text('E-mail d’essai envoyé à akela@example.be.'),
        findsOneWidget,
      );
      expect(find.text('E-mail d’essai de 99e Admin'), findsOneWidget);
      expect(
        find.text(
          '15/12/2026 09:05 · à akela@example.be · par Akela',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Aucun e-mail pour l’instant.'), findsNothing);
    },
  );

  testWidgets(
    'a server that sends no e-mail says so, and offers no test e-mail',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/mail': (_) => (200, {'mail': null, 'emails': []}),
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(
        find.text(
          'Ce serveur n’envoie aucun e-mail : sa configuration ne lui donne pas de serveur d’envoi.',
        ),
        findsOneWidget,
      );
      expect(find.text('Envoyer un e-mail d’essai'), findsNothing);
    },
  );

  testWidgets(
    'a test server names its test addresses, and an e-mail that did not leave is listed with the SMTP server’s answer',
    (tester) async {
      var emails = <Map<String, dynamic>>[];
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/mail': (_) => (
            200,
            {
              'mail': setup(
                user: 'scouts',
                onlyTo: ['akela@example.be', '@tests.example'],
              ),
              'emails': emails,
            },
          ),
          'POST /api/admin/mail/test': (_) {
            emails = [
              email(error: 'SMTP: « 535 Authentication failed » to AUTH PLAIN'),
            ];
            return (503, {'error': 'mail_unavailable'});
          },
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(find.text('Sous l’identifiant scouts'), findsOneWidget);
      expect(
        find.text(
          'Seules ces adresses reçoivent des e-mails : akela@example.be, @tests.example.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Envoyer un e-mail d’essai'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'L’e-mail n’est pas parti : le serveur d’envoi l’a refusé ou ne répond pas.',
        ),
        findsOneWidget,
      );
      final listed = find.text(
        '15/12/2026 09:05 · à akela@example.be · par Akela\nNon parti : SMTP: « 535 Authentication failed » to AUTH PLAIN',
        findRichText: true,
      );
      await tester.scrollUntilVisible(listed, 200);
      expect(listed, findsOneWidget);
    },
  );

  testWidgets(
    'of the latest e-mails ten are listed, those that did not leave first; « Afficher plus » lists the others',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/mail': (_) => (
            200,
            {
              'mail': setup(),
              'emails': [
                for (var n = 12; n >= 1; n--)
                  {
                    ...email(error: n == 2 ? 'SMTP: « 550 » to RCPT TO' : null),
                    'id': n,
                    'subject': 'E-mail $n',
                  },
              ],
            },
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
      List<String> listed() => [
        for (final tile in tester.widgetList<ListTile>(
          find.ancestor(
            of: findIcon(AppIcons.envelopeSimple),
            matching: find.byType(ListTile),
          ),
        ))
          (tile.title! as Text).data!,
      ];
      expect(listed(), ['E-mail 2', for (var n = 12; n >= 4; n--) 'E-mail $n']);

      await tester.tap(find.text('Afficher plus'));
      await tester.pumpAndSettle();
      expect(listed(), [
        'E-mail 2',
        for (var n = 12; n >= 1; n--)
          if (n != 2) 'E-mail $n',
      ]);
      expect(find.text('Afficher plus'), findsNothing);
    },
  );

  testWidgets(
    'a server for tests refuses an e-mail to another address, and the page says whose',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/admin/mail': (_) => (
            200,
            {
              'mail': setup(onlyTo: ['@tests.example']),
              'emails': [],
            },
          ),
          'POST /api/admin/mail/test': (_) => (
            409,
            {
              'error': 'mail_tests_only',
              'emails': ['akela@example.be'],
            },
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
      await tester.tap(find.text('Envoyer un e-mail d’essai'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ce serveur n’écrit qu’à ses adresses de test : akela@example.be n’en est pas.',
        ),
        findsOneWidget,
      );
    },
  );
}
