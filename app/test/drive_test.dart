import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets(
    'on the web an administrator links the Drive of the Google account picked in Google’s window, then unlinks it',
    (tester) async {
      Map<String, dynamic>? drive;
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (200, {'drive': drive}),
          'POST /api/admin/drive': (body) {
            drive = {
              'email': 'unite@gmail.com',
              'folderId': 'folder-1',
              'folderName': '99e Admin',
              'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
            };
            return (200, {'drive': drive});
          },
          'DELETE /api/admin/drive': (_) {
            drive = null;
            return (200, {'ok': true});
          },
        }),
      );
      final google = FakeGoogleAuth(
        [],
        givesServerCode: true,
        accessCodes: [null, 'code-1'],
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: google,
        location: '/admin/connections',
      );
      await wholePage(tester);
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

      await tester.tap(find.byTooltip('Délier le Drive'));
      await tester.pumpAndSettle();
      expect(find.text('Délier le Drive de unite@gmail.com ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Délier'));
      await tester.pumpAndSettle();
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'on the web an administrator chooses the Drive folder in Google’s picker, with the linked account’s access',
    (tester) async {
      var drive = <String, dynamic>{
        'email': 'unite@gmail.com',
        'folderId': 'folder-1',
        'folderName': '99e Admin',
        'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
      };
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) => (
            200,
            status(
              googleClientId: '558783836960-abc.apps.googleusercontent.com',
              googleCode: true,
              googleApiKey: 'browser-key',
            ),
          ),
          'GET /api/admin/drive': (_) => (200, {'drive': drive}),
          'PATCH /api/admin/drive': (body) {
            if (body['folderId'] == 'elsewhere') {
              return (400, {'error': 'drive_folder_unreachable'});
            }
            drive = {...drive, 'folderId': 'scouts', 'folderName': 'Scouts'};
            return (200, {'drive': drive});
          },
        }),
      );
      final picked = <String?>[null, 'elsewhere', 'scouts'];
      final opened = <Map<String, String>>[];
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth(
          [],
          givesServerCode: true,
          driveAccessTokens: [null, 'access-1', 'access-1', 'access-1'],
        ),
        pickDriveFolder:
            ({required accessToken, required apiKey, required appId}) async {
              opened.add({
                'accessToken': accessToken,
                'apiKey': apiKey,
                'appId': appId,
              });
              return picked.removeAt(0);
            },
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(find.text('Dossier « 99e Admin »'), findsOneWidget);

      // Google's window closed before the access, then before a folder is picked: nothing is sent.
      await tester.tap(find.text('Choisir le dossier'));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      await tester.tap(find.text('Choisir le dossier'));
      await tester.pumpAndSettle();
      expect(opened, [
        {
          'accessToken': 'access-1',
          'apiKey': 'browser-key',
          'appId': '558783836960',
        },
      ]);
      expect(server.bodiesOf('PATCH /api/admin/drive'), isEmpty);

      await tester.tap(find.text('Choisir le dossier'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ce dossier n’est pas accessible : choisis-le avec le compte Google du Drive relié.',
        ),
        findsOneWidget,
      );
      expect(find.text('Dossier « 99e Admin »'), findsOneWidget);
      // The message covers the button until it goes.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Choisir le dossier'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/drive').last, {
        'folderId': 'scouts',
      });
      expect(find.text('Dossier « Scouts »'), findsOneWidget);
      expect(
        find.text('https://drive.google.com/drive/folders/scouts'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'without the server’s browser key the folder stays the app’s own',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (
            200,
            {
              'drive': {
                'email': 'unite@gmail.com',
                'folderId': 'folder-1',
                'folderName': '99e Admin',
                'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
              },
            },
          ),
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth([], givesServerCode: true),
        pickDriveFolder:
            ({required accessToken, required apiKey, required appId}) async =>
                fail('no picker without a key'),
        location: '/admin/connections',
      );
      await wholePage(tester);
      expect(find.text('Dossier « 99e Admin »'), findsOneWidget);
      expect(find.text('Choisir le dossier'), findsNothing);
    },
  );

  testWidgets(
    'on a phone the page shows the Drive linked and sends to the web app to link one',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (
            200,
            {
              'drive': {
                'email': 'unite@gmail.com',
                'folderId': 'folder-1',
                'folderName': '99e Admin',
                'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
              },
            },
          ),
        }),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        google: FakeGoogleAuth([]),
        location: '/',
      );
      await tester.tap(find.byTooltip('Passer en mode admin'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Connexions'));
      await wholePage(tester);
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
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (200, {'drive': null}),
          'POST /api/admin/drive': (_) => (400, {'error': 'drive_not_granted'}),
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
      await tester.tap(find.text('Relier un Google Drive'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Google n’a pas donné l’accès à Google Drive : coche-le dans sa fenêtre.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'a Drive API the server’s Google Cloud project has not enabled is told to the administrator, with where to enable it',
    (tester) async {
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (200, {'drive': null}),
          'POST /api/admin/drive': (_) =>
              (503, {'error': 'drive_api_disabled'}),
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
      await tester.tap(find.text('Relier un Google Drive'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'L’API Google Drive n’est pas activée dans le projet Google Cloud de ce serveur : active-la (API et services › Bibliothèque › Google Drive API), puis réessaie.',
        ),
        findsOneWidget,
      );
      expect(find.text('Aucun Google Drive n’est relié.'), findsOneWidget);
    },
  );

  testWidgets(
    'the page tells when the database was last copied to the Drive, and in red once copies are missed',
    (tester) async {
      Map<String, dynamic>? backup;
      final server = FakeServer(
        connectionRoutes({
          'GET /api/me': (_) => (200, {'user': userJson()}),
          'GET /api/auth/status': (_) =>
              (200, status(googleClientId: 'client-1', googleCode: true)),
          'GET /api/admin/drive': (_) => (
            200,
            {
              'drive': {
                'email': 'unite@gmail.com',
                'folderId': 'folder-1',
                'folderName': '99e Admin',
                'linkedAt': DateTime(2026, 12, 14).millisecondsSinceEpoch,
                'backup': backup,
              },
            },
          ),
        }),
      );
      Future<void> open() async {
        await tester.pumpWidget(const SizedBox());
        await pumpApp(
          tester,
          server,
          user: userJson(),
          google: FakeGoogleAuth([], givesServerCode: true),
          location: '/admin/connections',
        );
        await wholePage(tester);
      }

      await open();
      expect(find.textContaining('sauvegard'), findsNothing);

      backup = {'at': null};
      await open();
      expect(
        find.text(
          'La base de données n’est pas encore sauvegardée dans ce Drive.',
        ),
        findsOneWidget,
      );

      backup = {'at': DateTime.now().millisecondsSinceEpoch};
      await open();
      expect(
        find.textContaining('Dernière sauvegarde de la base de données : '),
        findsOneWidget,
      );

      backup = {'at': DateTime(2026, 1, 5, 0, 12).millisecondsSinceEpoch};
      await open();
      final late = find.text(
        'La base de données n’est plus sauvegardée depuis le 05/01/2026 à 00:12 : relie à nouveau ce compte Google.',
      );
      expect(
        tester.widget<Text>(late).style!.color,
        Theme.of(tester.element(late)).colorScheme.error,
      );
    },
  );
}
