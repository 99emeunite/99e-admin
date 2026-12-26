import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const banner = 'Nouvelle version disponible · Recharger';

/// The member leaves the app for another, then comes back to it.
Future<void> comeBack(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpAndSettle();
}

void main() {
  late String? deployed;
  late FakeServer server;
  setUp(() {
    deployed = 'one';
    server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/auth/status': (_) => (200, status(revision: deployed)),
    });
  });

  testWidgets(
    'a web app left open during a deploy says « Nouvelle version disponible » when the member comes back to it; tapped, it opens the new version',
    (tester) async {
      var opened = 0;
      await pumpApp(
        tester,
        server,
        user: userJson(),
        webVersion: (
          revision: 'one',
          // The page is reloaded: nothing comes after.
          openLatest: () {
            opened++;
            return Completer<void>().future;
          },
        ),
      );
      await comeBack(tester);
      expect(find.text(banner), findsNothing);

      deployed = 'two';
      await comeBack(tester);
      await tester.tap(find.text(banner));
      await tester.pump();
      await tester.tap(find.text('Chargement de la nouvelle version…'));
      expect(opened, 1);
    },
  );

  testWidgets(
    'a web app opened without a connection, from the files kept, says a new version is there once the server answers, not before',
    (tester) async {
      deployed = 'two';
      server.offline = true;
      await pumpApp(
        tester,
        server,
        user: userJson(),
        webVersion: (revision: 'one', openLatest: () async {}),
      );
      expect(find.text(banner), findsNothing);
      server.offline = false;
      await tester.tap(find.text('Hors ligne'));
      await tester.pumpAndSettle();
      expect(find.text(banner), findsOneWidget);
    },
  );

  testWidgets(
    'the phones’ apps, and a web app whose server names no version, say nothing',
    (tester) async {
      deployed = 'two';
      await pumpApp(tester, server, user: userJson());
      await comeBack(tester);
      expect(find.text(banner), findsNothing);
      expect(server.bodiesOf('GET /api/auth/status'), isEmpty);

      deployed = null;
      await tester.pumpWidget(const SizedBox());
      await pumpApp(
        tester,
        server,
        user: userJson(),
        webVersion: (revision: 'one', openLatest: () async {}),
      );
      expect(find.text(banner), findsNothing);
    },
  );
}
