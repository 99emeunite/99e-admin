import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'books_test.dart' show baloo, books, openCamp, page;
import 'dues_test.dart' show hathi, member, module, unpaidDue, yearDues;
import 'receipts_test.dart' show camera, pumpReceipts, receipt, receiptsPath;
import 'sales_test.dart' show calendar, raksha, sale, shop, today, waffles;
import 'support.dart';

/// The server answers again, and the app, which asks it every 15 seconds, learns it.
Future<void> comeBack(WidgetTester tester, FakeServer server) async {
  server.offline = false;
  await tester.pump(const Duration(seconds: 15));
  await tester.pumpAndSettle();
}

/// From the payment of a sale, shown.
Future<void> sellOnCreditToKaa(WidgetTester tester) async {
  await tester.ensureVisible(find.text('À crédit, à un membre'));
  await tester.tap(find.text('À crédit, à un membre'));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('Kaa Python'));
  await tester.pumpAndSettle();
}

/// What a sale made without a connection is called, read on the page.
String referenceShown(WidgetTester tester) => tester
    .widget<Text>(find.textContaining(RegExp(r'^Vente [A-HJ-NP-Z2-9]{6}$')))
    .data!
    .substring('Vente '.length);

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
    'without a connection, the articles a device kept before they were in lists are still sold',
    (tester) async {
      final before = shop(
        articles: [
          for (final a in [calendar, waffles]) {...a}..remove('listIds'),
        ],
      )..remove('lists');
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/sales/sections/1': (_) => (200, before),
      });
      final store = MemoryStore();
      await pumpApp(
        tester,
        server,
        user: raksha,
        store: store,
        location: '/sales/sections/1',
      );
      server.offline = true;
      await reopen(tester, server, store, location: '/sales/sections/1');
      await tester.tap(find.byTooltip('Un de plus : Gaufres'));
      await tester.pump();
      expect(find.text('Encaisser ${euros(350)}'), findsOneWidget);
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

  group('a sale without a connection', () {
    /// The meute's shop, opened with a connection, then without.
    Future<FakeServer> shopOffline(
      WidgetTester tester, {
      required List<Map<String, dynamic>> Function() sales,
      Map<String, (int, Object) Function(Map<String, dynamic>)> more = const {},
    }) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': raksha}),
        'GET /api/sales/sections/1': (_) => (200, shop(sales: sales())),
        ...more,
      });
      await pumpApp(
        tester,
        server,
        user: raksha,
        location: '/sales/sections/1',
      );
      server.offline = true;
      return server;
    }

    testWidgets(
      'is called by a reference in place of a number, shows the QR code of the section’s account, and waits on the device, paid in cash, until the server answers: it is then sent once, whole',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final server = await shopOffline(
          tester,
          sales: () => sales,
          more: {
            'POST /api/sales/sections/1/sales': (body) {
              sales = [
                {
                  ...sale(12, [(calendar, 3)], cash: true),
                  'reference': body['reference'],
                },
              ];
              return (201, sales.single);
            },
          },
        );
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.byTooltip('Un de plus : Calendrier'));
          await tester.pump();
        }
        await tester.tap(find.text('Encaisser ${euros(3000)}'));
        await tester.pumpAndSettle();

        final reference = referenceShown(tester);
        expect(find.byType(QrImageView), findsOneWidget);
        expect(
          find.text(
            'Unité scoute 99e · BE68 5390 0754 7034\nVente $reference : 3 × Calendrier',
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<QrImageView>(find.byType(QrImageView)).semanticsLabel,
          'QR code de paiement',
        );
        await tester.tap(find.text('Payé en espèces'));
        await tester.pumpAndSettle();
        expect(find.text('Hors ligne · 1 saisie en attente'), findsNothing);
        expect(
          find.textContaining(
            RegExp(r'^Hors ligne · .* · 1 saisie en attente$'),
          ),
          findsOneWidget,
        );
        expect(find.text('En attente de paiement'), findsNothing);

        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Vente $reference · Raksha · Espèces · En attente d’envoi',
          ),
          findsOneWidget,
        );

        await comeBack(tester, server);
        // The first try, lost, was for a numbered sale.
        const lines = [
          {'articleId': 5, 'quantity': 3},
        ];
        expect(server.bodiesOf('POST /api/sales/sections/1/sales'), [
          {'date': today, 'lines': lines},
          {
            'date': today,
            'lines': lines,
            'reference': reference,
            'paid': {'cash': true},
          },
        ]);
        expect(find.textContaining('Hors ligne'), findsNothing);
        expect(find.textContaining('en attente'), findsNothing);
        expect(find.textContaining('En attente d’envoi'), findsNothing);
        expect(
          find.textContaining('Vente $reference · Raksha · Espèces'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'is still there when the app is closed and opened again without a connection, and is sent by the app opened with one; signing out meanwhile tells that it waits',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(sales: sales)),
          'POST /api/sales/sections/1/sales': (body) {
            sales = [
              {
                ...sale(12, [(waffles, 1)], cash: true),
                'reference': body['reference'],
              },
            ];
            return (201, sales.single);
          },
        });
        final store = MemoryStore();
        await pumpApp(
          tester,
          server,
          user: raksha,
          store: store,
          location: '/sales/sections/1',
        );
        server.offline = true;
        await tester.tap(find.byTooltip('Un de plus : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(350)}'));
        await tester.pumpAndSettle();
        final reference = referenceShown(tester);
        await tester.tap(find.text('Payé en espèces'));
        await tester.pumpAndSettle();

        await reopen(tester, server, store, location: '/sales/sections/1');
        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Vente $reference · Raksha · Espèces · En attente d’envoi',
          ),
          findsOneWidget,
        );

        await reopen(tester, server, store, location: '/account');
        await tester.scrollUntilVisible(
          find.text('Se déconnecter'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Se déconnecter'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Une saisie attend d’être envoyée : elle restera sur cet appareil, et partira quand tu t’y reconnecteras.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Annuler'));
        await tester.pumpAndSettle();

        server.offline = false;
        await reopen(tester, server, store, location: '/sales/sections/1');
        // What waits is sent while the app opens, outside the test's own clock.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/sales/sections/1/sales').last['reference'],
          reference,
        );
        expect(find.textContaining('en attente'), findsNothing);
        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Vente $reference · Raksha · Espèces'),
          findsOneWidget,
        );
        expect(find.textContaining('En attente d’envoi'), findsNothing);
      },
    );

    testWidgets(
      'left unpaid, waits in « En attente de paiement », and is cancelled there without ever being sent',
      (tester) async {
        final server = await shopOffline(tester, sales: () => []);
        await tester.tap(find.byTooltip('Un de plus : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(350)}'));
        await tester.pumpAndSettle();
        final reference = referenceShown(tester);
        await tester.tap(
          find.byTooltip('Fermer : la vente attend son paiement'),
        );
        await tester.pumpAndSettle();
        expect(find.text('En attente de paiement'), findsOneWidget);
        expect(
          find.textContaining('Vente $reference · Raksha · En attente d’envoi'),
          findsOneWidget,
        );

        await tester.tap(find.text('1 × Gaufres'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Annuler la vente'));
        await tester.tap(find.text('Annuler la vente'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Annuler la vente'));
        await tester.pumpAndSettle();
        expect(find.text('En attente de paiement'), findsNothing);
        expect(find.textContaining('en attente'), findsNothing);

        final tried = server.requests.length;
        await comeBack(tester, server);
        expect(
          server.requests.skip(tried).where((r) => r.route.startsWith('POST')),
          isEmpty,
        );
      },
    );

    testWidgets(
      'one the server already has is paid without a connection, which the server learns later',
      (tester) async {
        var sales = [
          sale(12, [(calendar, 1)], paid: false),
        ];
        final server = await shopOffline(
          tester,
          sales: () => sales,
          more: {
            'POST /api/sales/12/paid': (_) {
              sales = [
                sale(12, [(calendar, 1)]),
              ];
              return (200, sales.single);
            },
          },
        );
        await tester.tap(find.text('1 × Calendrier'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Virement reçu'));
        await tester.pumpAndSettle();
        expect(find.text('En attente de paiement'), findsNothing);
        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Vente 12 · Raksha · Virement'),
          findsOneWidget,
        );

        await comeBack(tester, server);
        // Tried at once, in vain, then sent.
        expect(server.bodiesOf('POST /api/sales/12/paid'), [
          {'cash': false},
          {'cash': false},
        ]);
        expect(find.textContaining('en attente'), findsNothing);
      },
    );

    testWidgets(
      'is made on credit to a member, whose name shows at once, and sent whole',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final server = await shopOffline(
          tester,
          sales: () => sales,
          more: {
            'POST /api/sales/sections/1/sales': (body) {
              sales = [
                {
                  ...sale(12, [(waffles, 1)], debtor: 'Kaa Python'),
                  'reference': body['reference'],
                },
              ];
              return (201, sales.single);
            },
          },
        );
        await tester.tap(find.byTooltip('Un de plus : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(350)}'));
        await tester.pumpAndSettle();
        final reference = referenceShown(tester);
        await sellOnCreditToKaa(tester);
        expect(find.text('En attente de paiement'), findsNothing);
        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Vente $reference · Raksha · À crédit : Kaa Python · En attente d’envoi',
          ),
          findsOneWidget,
        );

        await comeBack(tester, server);
        expect(server.bodiesOf('POST /api/sales/sections/1/sales').last, {
          'date': today,
          'lines': [
            {'articleId': 6, 'quantity': 1},
          ],
          'reference': reference,
          'credit': {'personId': 21},
        });
        expect(find.textContaining('En attente d’envoi'), findsNothing);
        expect(find.textContaining('À crédit : Kaa Python'), findsOneWidget);
      },
    );

    testWidgets(
      'one the server already has is put on a member’s credit without a connection, which the server learns later',
      (tester) async {
        var sales = [
          sale(12, [(calendar, 1)], paid: false),
        ];
        final server = await shopOffline(
          tester,
          sales: () => sales,
          more: {
            'POST /api/sales/12/credit': (_) {
              sales = [
                sale(12, [(calendar, 1)], debtor: 'Kaa Python'),
              ];
              return (200, sales.single);
            },
          },
        );
        await tester.tap(find.text('1 × Calendrier'));
        await tester.pumpAndSettle();
        await sellOnCreditToKaa(tester);
        expect(find.text('En attente de paiement'), findsNothing);
        await tester.tap(find.text('Ventes'));
        await tester.pumpAndSettle();
        expect(find.textContaining('À crédit : Kaa Python'), findsOneWidget);

        await comeBack(tester, server);
        // Tried at once, in vain, then sent.
        expect(server.bodiesOf('POST /api/sales/12/credit'), [
          {'personId': 21},
          {'personId': 21},
        ]);
        expect(find.textContaining('en attente'), findsNothing);
      },
    );

    testWidgets(
      'whose answer was lost with the connection is sent again under the same key, for the server to make it once',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(sales: sales)),
          'POST /api/sales/sections/1/sales': (_) {
            sales = [
              sale(12, [(waffles, 1)], paid: false),
            ];
            return (201, sales.single);
          },
        });
        await pumpApp(
          tester,
          server,
          user: raksha,
          location: '/sales/sections/1',
        );
        server.answersLost = true;
        await tester.tap(find.byTooltip('Un de plus : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(350)}'));
        await tester.pumpAndSettle();
        referenceShown(tester);
        await tester.tap(
          find.byTooltip('Fermer : la vente attend son paiement'),
        );
        await tester.pumpAndSettle();

        server.answersLost = false;
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
        final sent = [
          for (final r in server.requests)
            if (r.route == 'POST /api/sales/sections/1/sales') r.key,
        ];
        expect(sent, hasLength(2));
        expect(sent.first, matches(RegExp(r'^[0-9a-f]{32}$')));
        expect(sent.last, sent.first);
        expect(find.textContaining('Vente 12 · Raksha'), findsOneWidget);
      },
    );

    testWidgets(
      'that the server refuses is told with its reason under « En attente d’envoi », where it is tried again or given up',
      (tester) async {
        var refuses = true;
        final server = await shopOffline(
          tester,
          sales: () => [],
          more: {
            'POST /api/sales/sections/1/sales': (_) => refuses
                ? (403, {'error': 'forbidden'})
                : (201, sale(12, [(waffles, 1)], cash: true)),
          },
        );
        await tester.tap(find.byTooltip('Un de plus : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(350)}'));
        await tester.pumpAndSettle();
        final reference = referenceShown(tester);
        await tester.tap(find.text('Payé en espèces'));
        await tester.pumpAndSettle();

        await comeBack(tester, server);
        expect(find.text('1 saisie refusée'), findsOneWidget);
        await tester.tap(find.text('1 saisie refusée'));
        await tester.pumpAndSettle();
        expect(find.text('En attente d’envoi'), findsOneWidget);
        expect(find.text('Vente $reference · ${euros(350)}'), findsOneWidget);
        expect(
          find.text('Refusée : Tu n’as pas le droit de faire cela.'),
          findsOneWidget,
        );

        refuses = false;
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();
        expect(
          find.text('Tout ce que tu as saisi est sur le serveur.'),
          findsOneWidget,
        );
        expect(find.text('1 saisie refusée'), findsNothing);
      },
    );
  });

  group('the Compta without a connection', () {
    testWidgets(
      'a treasurer enters an expense that a baker, not yet among the creditors, advanced: it is listed in its activity, waiting, and both are sent in their order once the server answers, the expense under the id the server gave the creditor',
      (tester) async {
        var entries = <Map<String, dynamic>>[];
        var creditors = <Map<String, dynamic>>[];
        final server = books(
          canWrite: true,
          entries: () => entries,
          more: {
            'GET /api/compta/sections/1/years/1/entries': (_) => (
              200,
              page(canWrite: true, entries: entries, counterparties: creditors),
            ),
            'POST /api/compta/counterparties': (body) {
              creditors = [
                {'id': 5, ...body},
              ];
              return (201, creditors.single);
            },
            'POST /api/compta/sections/1/entries': (body) {
              entries = [
                {
                  'id': 9,
                  'sectionId': 1,
                  'receipts': 0,
                  ...body,
                  'counterpartyName': 'Boulangerie Dupont',
                  'partyId': 5,
                },
              ];
              return (201, entries.single);
            },
          },
        );
        await openCamp(tester, server, baloo);
        server.offline = true;

        await tester.tap(find.text('Dépense'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Montant'), '12');
        await tester.enterText(
          find.widgetWithText(TextField, 'Description'),
          'Pain',
        );
        await tester.ensureVisible(find.text('Payée par la section'));
        await tester.tap(find.text('Payée par la section'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nouveau créditeur'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Externe'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Nom'),
          'Boulangerie Dupont',
        );
        await tester.pump();
        await tester.tap(find.text('Enregistrer').last);
        await tester.pumpAndSettle();
        expect(find.text('Boulangerie Dupont'), findsOneWidget);
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();

        expect(find.text('Pain'), findsOneWidget);
        expect(
          find.textContaining('Avancée par Boulangerie Dupont'),
          findsOneWidget,
        );
        expect(find.textContaining('En attente d’envoi'), findsOneWidget);
        expect(find.text(euros(-1200)), findsWidgets);
        expect(
          find.textContaining(RegExp(r'2 saisies en attente$')),
          findsOneWidget,
        );

        await comeBack(tester, server);
        final sent = server.bodiesOf('POST /api/compta/sections/1/entries');
        expect(
          [sent.single['description'], sent.single['counterpartyId']],
          ['Pain', 5],
        );
        expect(find.text('Pain'), findsOneWidget);
        expect(find.textContaining('En attente d’envoi'), findsNothing);
        expect(find.textContaining('en attente'), findsNothing);
      },
    );

    testWidgets(
      'a treasurer adds a receipt’s photo, read on the device, and enters its expense: the receipt opens on the photo the device kept, both wait, and the server receives the photo, then the expense linked to the receipt it made of it',
      (tester) async {
        var receipts = <Map<String, dynamic>>[];
        var entries = <Map<String, dynamic>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': baloo}),
          'GET /api/compta/sections/1/years/1/entries': (_) =>
              (200, page(canWrite: true, entries: entries)),
          'GET $receiptsPath': (_) => (
            200,
            {'canWrite': true, 'driveLinked': true, 'receipts': receipts},
          ),
          'GET /api/compta/receipts/7/file': (_) => (200, camera),
          'POST /api/compta/sections/1/receipts': (body) {
            receipts = [
              {...receipt(7), ...body}..remove('file'),
            ];
            return (201, receipts.single);
          },
          'POST /api/compta/sections/1/entries': (body) {
            entries = [
              {'id': 12, 'sectionId': 1, 'receipts': 1, ...body}
                ..remove('receiptId'),
            ];
            receipts = [
              {
                ...receipts.single,
                'entries': [
                  {
                    for (final field in ['id', 'date', 'amount', 'description'])
                      field: entries.single[field],
                  },
                ],
              },
            ];
            return (201, entries.single);
          },
        });
        await pumpReceipts(
          tester,
          server,
          files: FakeFilePick(
            [],
            receiptPicks: [
              [camera],
            ],
          ),
          readText: (_) async =>
              'COLRUYT\nPAIN GRIS 2,35\nTOTAL TVAC 42,50\n03/11/2026 14:32',
        );
        server.offline = true;

        await tester.tap(find.text('Nouveau ticket'));
        await tester.pumpAndSettle();
        expect(find.text('Ticket'), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        expect(find.widgetWithText(TextField, 'COLRUYT'), findsOneWidget);
        await tester.ensureVisible(find.text('Créer une dépense'));
        await tester.tap(find.text('Créer une dépense'));
        await tester.pumpAndSettle();
        expect(find.text('Nouvelle dépense'), findsOneWidget);
        await tester.tap(find.text('Enregistrer').last);
        await tester.pumpAndSettle();
        expect(find.text('03/11/2026 · ${euros(4250)}'), findsOneWidget);
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();

        expect(
          find.text('03/11/2026 · 1 dépense · En attente d’envoi'),
          findsOneWidget,
        );
        expect(
          find.textContaining(RegExp(r'2 saisies en attente$')),
          findsOneWidget,
        );

        await comeBack(tester, server);
        final photo = server.bodiesOf('POST /api/compta/sections/1/receipts');
        expect(photo.last['file'], isNotEmpty);
        expect(
          [photo.last['name'], photo.last['date'], photo.last['amount']],
          ['COLRUYT', '2026-11-03', 4250],
        );
        expect(photo.last['toReview'], false);
        final sent = server.bodiesOf('POST /api/compta/sections/1/entries');
        expect([sent.single['receiptId'], sent.single['amount']], [7, 4250]);
        expect(find.text('03/11/2026 · 1 dépense'), findsOneWidget);
        expect(find.textContaining('en attente'), findsNothing);
      },
    );
  });

  testWidgets(
    'without a connection, the unit treasurer records a member’s dues paid with a solidarity amount: the member reads paid at once, and the server receives both once it answers',
    (tester) async {
      var paid = false;
      Map<String, dynamic> dues() => {
        ...yearDues(),
        'families': [
          {
            'key': null,
            'animes': 1,
            'members': [
              member(
                9,
                'Mang',
                'Chauve-souris',
                'Troupe',
                12000,
                dues: [
                  paid ? {...unpaidDue, 'repaidOn': today} : unpaidDue,
                ],
                solidarity: [
                  if (paid) {'entryId': 150, 'amount': 1500, 'paidOn': today},
                ],
              ),
            ],
          },
        ],
        'solidarityPaid': paid ? 1500 : 0,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/dues': (_) => (200, module()),
        'GET /api/dues/years/1': (_) => (200, dues()),
        'PATCH /api/compta/entries/101/repaid': (_) =>
            (200, <String, dynamic>{}),
        'POST /api/dues/years/1/members/9/solidarity': (_) {
          paid = true;
          return (201, dues());
        },
      });
      await pumpApp(tester, server, user: hathi, location: '/dues');
      await tester.binding.setSurfaceSize(const Size(400, 2000));
      await tester.pump();
      server.offline = true;

      await tester.tap(find.text('Mang Chauve-souris'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Montant solidaire'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Montant solidaire reçu'),
        '15',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      final read =
          'Animé · Troupe\nPayée le ${frDate(DateTime.now())} · montant d’après la règle : ${euros(12000)} · solidarité : ${euros(1500)}';
      expect(find.text(read), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'2 saisies en attente$')),
        findsOneWidget,
      );
      await tester.tap(find.textContaining('2 saisies en attente'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Cotisation de Mang Chauve-souris · paiement du ${frDate(DateTime.now())}',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Montant solidaire de Mang Chauve-souris · ${euros(1500)}'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();

      await comeBack(tester, server);
      expect(server.bodiesOf('PATCH /api/compta/entries/101/repaid').last, {
        'repaidOn': today,
      });
      expect(server.bodiesOf('POST /api/dues/years/1/members/9/solidarity'), [
        {'date': today, 'amount': 1500},
      ]);
      expect(find.text(read), findsOneWidget);
      expect(find.textContaining('en attente'), findsNothing);
    },
  );
}
