import 'package:admin_scouts/data/device_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sales_test.dart' show calendar, raksha, shop, waffles;
import 'support.dart';

/// The app closed, then opened again on [location] with what [store] kept.
Future<void> reopen(
  WidgetTester tester,
  FakeServer server,
  DeviceStore store, {
  required String location,
}) async {
  await tester.pumpWidget(const SizedBox());
  await pumpApp(tester, server, user: raksha, store: store, location: location);
}

void main() {
  testWidgets(
    'a page opened before is read again without a connection, under « Hors ligne » and the day the server gave it; once the server answers again, it is read anew',
    (tester) async {
      var articles = [calendar];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/sales/sections/1': (_) => (200, shop(articles: articles)),
      });
      final store = MemoryStore();
      await pumpApp(
        tester,
        server,
        user: raksha,
        store: store,
        location: '/sales/sections/1',
      );
      expect(find.text('Calendrier'), findsOneWidget);
      expect(find.textContaining('Hors ligne'), findsNothing);

      server.offline = true;
      await reopen(tester, server, store, location: '/sales/sections/1');
      expect(find.text('Calendrier'), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^Hors ligne · données du \d\d/\d\d à \d\d:\d\d$'),
        ),
        findsOneWidget,
      );

      server.offline = false;
      articles = [calendar, waffles];
      await tester.pump(const Duration(seconds: 15));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors ligne'), findsNothing);
      expect(find.text('Gaufres'), findsOneWidget);
    },
  );

  testWidgets(
    'without a connection, a page never opened on the device says so, and is read once the banner is tapped with the server back',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/sales/sections/1': (_) => (200, shop()),
      }, offline: true);
      await pumpApp(
        tester,
        server,
        user: raksha,
        location: '/sales/sections/1',
      );
      expect(
        find.text(
          'Hors ligne : cette page n’a pas encore été ouverte sur cet appareil.',
        ),
        findsOneWidget,
      );
      expect(find.text('Hors ligne'), findsOneWidget);

      server.offline = false;
      await tester.tap(find.text('Hors ligne'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors ligne'), findsNothing);
      expect(find.text('Calendrier'), findsOneWidget);
    },
  );

  testWidgets('signing out takes the pages kept off the device', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': raksha}),
      'GET /api/sales/sections/1': (_) => (200, shop()),
      'POST /api/auth/logout': (_) => (200, {'ok': true}),
      'GET /api/auth/status': (_) => (200, status()),
    });
    final store = MemoryStore();
    final app = await pumpApp(
      tester,
      server,
      user: raksha,
      store: store,
      location: '/sales/sections/1',
    );
    expect(await store.keys(), ['page:/api/sales/sections/1']);

    await tester.runAsync(app.logout);
    await tester.pumpAndSettle();
    expect(find.text('Connexion'), findsOneWidget);
    expect(await store.keys(), isEmpty);
  });
}
