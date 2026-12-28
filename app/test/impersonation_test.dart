import 'package:admin_scouts/data/device_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  final akela = userJson();
  final baloo = userJson(
    id: 2,
    name: 'Baloo',
    email: 'baloo@example.be',
    isAdmin: false,
  );
  final accounts = {
    'users': [accountJson(akela), accountJson(baloo)],
  };
  const banner = 'Compte de Baloo · Revenir à mon compte';

  testWidgets(
    'from a user’s page, an administrator opens their account: the app is the member’s, under a line that brings the administrator back to that page',
    (tester) async {
      var me = akela;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': me}),
        'GET /api/admin/users': (_) => (200, accounts),
        'POST /api/admin/users/2/impersonate': (_) {
          me = baloo;
          return (201, {'token': 'baloo-token', 'user': baloo});
        },
        'POST /api/auth/logout': (_) {
          me = akela;
          return (200, {'ok': true});
        },
      });
      final store = MemoryStore();
      await pumpApp(
        tester,
        server,
        user: akela,
        store: store,
        location: '/admin/users/2',
      );
      await tester.tap(find.text('Se connecter à sa place'));
      await tester.pumpAndSettle();
      expect(find.text('Ouvrir le compte de Baloo ?'), findsOneWidget);
      await tester.tap(find.text('Ouvrir son compte'));
      await tester.pumpAndSettle();

      expect(find.text('Bonjour Baloo'), findsOneWidget);
      expect(find.text(banner), findsOneWidget);
      expect(find.byTooltip('Passer en mode admin'), findsNothing);
      expect(await store.keys(), isEmpty);

      await tester.tap(find.text(banner));
      await tester.pumpAndSettle();
      expect(find.text(banner), findsNothing);
      expect(find.widgetWithText(AppBar, 'Baloo'), findsOneWidget);
      expect(find.text('Se connecter à sa place'), findsOneWidget);
      final logout = server.requests.singleWhere(
        (r) => r.route == 'POST /api/auth/logout',
      );
      expect(logout.token, 'baloo-token');
      expect(server.requests.last.token, 'session-token');
    },
  );

  testWidgets('an administrator does not open their own account', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': akela}),
      'GET /api/admin/users': (_) => (200, accounts),
    });
    await pumpApp(tester, server, user: akela, location: '/admin/users/1');
    expect(find.text('Relier à un membre'), findsOneWidget);
    expect(find.text('Se connecter à sa place'), findsNothing);
  });

  testWidgets(
    'opened again on a member’s account, the app still says so; « Mon compte » offers neither password nor Google, only the way back',
    (tester) async {
      var me = baloo;
      final push = FakePushDevice(subscribed: 'https://push.test/akela');
      addTearDown(push.close);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': me}),
        'GET /api/auth/status': (_) => (200, status()),
        'GET /api/admin/users': (_) => (200, accounts),
        'POST /api/auth/logout': (_) {
          me = akela;
          return (200, {'ok': true});
        },
      });
      await pumpApp(
        tester,
        server,
        user: baloo,
        openedBy: akela,
        push: push,
        location: '/account',
      );
      expect(find.text(banner), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Google'), findsNothing);
      expect(find.text('Se déconnecter'), findsNothing);

      await tester.tap(find.text('Revenir à mon compte'));
      await tester.pumpAndSettle();
      expect(find.text(banner), findsNothing);
      expect(find.widgetWithText(AppBar, 'Baloo'), findsOneWidget);
      // The device stays the administrator's to be notified on.
      expect(push.subscribed, 'https://push.test/akela');
      expect(
        server.requests
            .where((r) => r.route.contains('/api/push'))
            .map((r) => r.token),
        everyElement('own-token'),
      );
    },
  );

  testWidgets(
    'once the member’s account is closed to the administrator, a day later, the app opens on their own',
    (tester) async {
      var closed = false;
      final server = FakeServer({
        'GET /api/me': (_) {
          if (closed) return (200, {'user': akela});
          closed = true;
          return (401, {'error': 'unauthenticated'});
        },
      });
      await pumpApp(tester, server, user: baloo, openedBy: akela);
      expect(find.text('Bonjour Akela'), findsOneWidget);
      expect(find.text(banner), findsNothing);
      // The administrator's own account is read behind the page.
      await tester.runAsync(pumpEventQueue);
      expect(
        server.requests
            .where((r) => r.route == 'GET /api/me')
            .map((r) => r.token),
        ['session-token', 'own-token'],
      );
    },
  );

  testWidgets(
    'a page of the member still being read when the administrator comes back does not sign them out',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta': (_) => (401, {'error': 'unauthenticated'}),
        'POST /api/auth/logout': (_) => (200, {'ok': true}),
      });
      final app = await pumpApp(tester, server, user: baloo, openedBy: akela);
      server.routes['GET /api/me'] = (_) => (200, {'user': akela});
      await tester.runAsync(() async {
        final reading = expectLater(app.compta(), throwsA(anything));
        await app.logout();
        await reading;
      });
      await tester.pumpAndSettle();
      expect(find.text('Bonjour Akela'), findsOneWidget);
    },
  );
}
