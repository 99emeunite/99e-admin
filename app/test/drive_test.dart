import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  testWidgets(
    'on the web an administrator links the Drive of the Google account picked in Google’s window, then unlinks it',
    (tester) async {
      Map<String, dynamic>? drive;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1', googleCode: true)),
        'GET /api/admin/drive': (_) => (200, {'drive': drive}),
        'POST /api/admin/drive': (body) {
          drive = {
            'email': 'unite@gmail.com',
            'folderId': 'folder-1',
            'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
          };
          return (200, {'drive': drive});
        },
        'DELETE /api/admin/drive': (_) {
          drive = null;
          return (200, {'ok': true});
        },
      });
      final google = FakeGoogleAuth(
        [],
        givesServerCode: true,
        driveCodes: [null, 'code-1'],
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: google,
        location: '/admin/drive',
      );
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);

      // Google's window closed without an account picked: nothing is sent.
      await tester.tap(find.text('Relier un Google Drive'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/drive'), isEmpty);

      await tester.tap(find.text('Relier un Google Drive'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/drive'), [
        {'code': 'code-1'},
      ]);
      expect(find.text('Drive de unite@gmail.com'), findsOneWidget);
      expect(find.text('Relié le 14/12/2026'), findsOneWidget);
      expect(
        find.text('https://drive.google.com/drive/folders/folder-1'),
        findsOneWidget,
      );
      expect(find.text('Relier un autre compte'), findsOneWidget);

      await tester.tap(find.byTooltip('Délier'));
      await tester.pumpAndSettle();
      expect(find.text('Délier le Drive de unite@gmail.com ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Délier'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'on a phone the page shows the Drive linked and sends to the web app to link one',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1', googleCode: true)),
        'GET /api/admin/drive': (_) => (
          200,
          {
            'drive': {
              'email': 'unite@gmail.com',
              'folderId': 'folder-1',
              'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
            },
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth([]),
        location: '/',
      );
      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drive'));
      await tester.pumpAndSettle();
      expect(find.text('Drive de unite@gmail.com'), findsOneWidget);
      expect(
        find.text('Un Google Drive se relie depuis l’application web.'),
        findsOneWidget,
      );
      expect(find.text('Relier un autre compte'), findsNothing);
    },
  );

  testWidgets(
    'a consent without the Drive permission is told to the administrator',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) =>
            (200, status(googleClientId: 'client-1', googleCode: true)),
        'GET /api/admin/drive': (_) => (200, {'drive': null}),
        'POST /api/admin/drive': (_) => (400, {'error': 'drive_not_granted'}),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth(
          [],
          givesServerCode: true,
          driveCodes: ['code-1'],
        ),
        location: '/admin/drive',
      );
      await tester.tap(find.text('Relier un Google Drive'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Google n’a pas donné l’accès à Google Drive : cochez-le dans sa fenêtre.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);
    },
  );
}
