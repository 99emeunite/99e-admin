import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;
import 'package:qr_flutter/qr_flutter.dart';

import 'support.dart';

final _baloo = userJson(
  id: 2,
  name: 'Baloo',
  email: 'baloo@example.be',
  isAdmin: false,
);

Map<String, dynamic> _notification(
  int id, {
  String title = 'Demain : Poubelles',
  String url = '/tasks',
  bool read = false,
  bool toDo = false,
  String? until,
}) => {
  'id': id,
  'title': title,
  'body': 'C’est le tour de la Meute.',
  'url': url,
  'at': DateTime(2027, 1, 4, 18).millisecondsSinceEpoch,
  'read': read,
  'toDo': toDo,
  'until': until,
};

/// The server of a member whose notifications are [list], but those they put away.
FakeServer _serverOf(
  List<Map<String, dynamic>> list, {
  Map<String, Route> routes = const {},
}) {
  final away = <Map<String, dynamic>>[];
  Map<String, int> counts() => {
    'unread': list.where((n) => n['read'] == false).length,
    'toDo': list.where((n) => n['toDo'] == true).length,
  };
  return FakeServer({
    'GET /api/me': (_) => (200, {'user': _baloo}),
    'GET /api/auth/status': (_) => (200, status()),
    'GET /api/notifications': (_) => (200, {'notifications': list}),
    'GET /api/notifications/unread': (_) => (200, counts()),
    'POST /api/notifications/read': (body) {
      for (final n in list) {
        if ((n['id'] as int) <= (body['upTo'] as int)) n['read'] = true;
      }
      return (200, counts());
    },
    'POST /api/notifications/dismissed': (body) {
      final ids = body['ids'] as List;
      final (from, to) = body['dismissed'] as bool
          ? (list, away)
          : (away, list);
      final moved = [
        for (final n in from)
          if (ids.contains(n['id'])) n,
      ];
      from.removeWhere(moved.contains);
      to
        ..addAll(moved)
        ..sort((a, b) => (b['id'] as int).compareTo(a['id'] as int));
      return (200, counts());
    },
    ...routes,
  });
}

void main() {
  testWidgets(
    'the bell of every page tells how many notifications are unread; opened, the list reads them, those new still marked, and each leads to its page',
    (tester) async {
      final server = _serverOf([
        _notification(9, title: 'Demain : Poubelles', url: '/rooms'),
        _notification(8, title: 'Aujourd’hui : Nettoyage'),
        _notification(3, title: 'Hier', read: true),
      ]);
      await pumpApp(tester, server, user: _baloo);
      expect(find.byTooltip('Notifications : 2 non lues'), findsOneWidget);
      expect(
        find.descendant(of: find.byType(Badge), matching: find.text('2')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Notifications : 2 non lues'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/notifications/read'), [
        {'upTo': 9},
      ]);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      expect(
        find.textContaining('C’est le tour de la Meute.'),
        findsNWidgets(3),
      );
      expect(find.textContaining('à 18:00'), findsNWidgets(3));
      bool marked(String title) =>
          tester.widget<Text>(find.text(title)).style?.fontWeight ==
          FontWeight.w600;
      expect(
        [
          marked('Demain : Poubelles'),
          marked('Aujourd’hui : Nettoyage'),
          marked('Hier'),
        ],
        [true, true, false],
      );

      await tester.tap(find.text('Demain : Poubelles'));
      await tester.pumpAndSettle();
      expect(find.text('Locaux'), findsOneWidget);
    },
  );

  testWidgets(
    'the bell counts what is still to do in a badge of another colour, which reading the list leaves; the list has them first',
    (tester) async {
      await pumpApp(
        tester,
        _serverOf([
          _notification(9, title: 'Local réservé'),
          _notification(8, title: 'Tour à faire', toDo: true),
          _notification(3, title: 'Facture à payer', read: true, toDo: true),
          _notification(2, title: 'Hier', read: true),
        ]),
        user: _baloo,
      );
      const bell = 'Notifications : 2 non lues, 2 à traiter';
      final scheme = Theme.of(tester.element(find.byTooltip(bell))).colorScheme;
      expect(
        [
          for (final b in tester.widgetList<Badge>(
            find.descendant(
              of: find.byTooltip(bell),
              matching: find.byType(Badge),
            ),
          ))
            b.backgroundColor,
        ],
        [scheme.secondary, null],
      );

      await tester.tap(find.byTooltip(bell));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications : 2 à traiter'), findsOneWidget);
      final tops = [
        for (final title in [
          'Tour à faire',
          'Facture à payer',
          'Les autres',
          'Local réservé',
          'Hier',
        ])
          tester.getTopLeft(find.text(title)).dy,
      ];
      expect(tops, [...tops]..sort());
      // The heading, and the mark of each.
      expect(find.text('À traiter'), findsNWidgets(3));
      expect(find.text('Nouvelle'), findsNWidgets(2));
    },
  );

  testWidgets(
    'one that comes meanwhile is counted when the member opens another page, and when they come back to the app',
    (tester) async {
      final list = [_notification(1, read: true)];
      await pumpApp(tester, _serverOf(list), user: _baloo);
      expect(find.byTooltip('Notifications'), findsOneWidget);
      list.insert(0, _notification(2));
      await tester.tap(find.byTooltip('Mon compte'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications : 1 non lue'), findsOneWidget);
      list.insert(0, _notification(3));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.byTooltip('Notifications : 2 non lues'), findsOneWidget);
    },
  );

  testWidgets('without any, the list says so', (tester) async {
    await pumpApp(
      tester,
      _serverOf([]),
      user: _baloo,
      location: '/notifications',
    );
    expect(find.text('Aucune notification pour l’instant.'), findsOneWidget);
  });

  testWidgets(
    'what only informs is put away by its tick, by sliding it aside, or all at once, and « Annuler » brings it back; what is to do has no tick, does not slide, and says what it stays for',
    (tester) async {
      const put = 'POST /api/notifications/dismissed';
      final server = _serverOf([
        _notification(9, title: 'Local réservé'),
        _notification(
          8,
          title: 'Tour à faire',
          toDo: true,
          until: 'Jusqu’à ce que le tour soit coché',
        ),
        _notification(5, title: 'Rapport du CU'),
        _notification(3, title: 'Nouveau compte'),
      ]);
      await pumpApp(tester, server, user: _baloo, location: '/notifications');
      expect(find.text('Jusqu’à ce que le tour soit coché'), findsOneWidget);
      expect(find.byTooltip('Marquer comme traitée'), findsNWidgets(3));
      await tester.drag(find.text('Tour à faire'), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Tour à faire'), findsOneWidget);
      expect(server.bodiesOf(put), isEmpty);

      await tester.tap(find.byTooltip('Marquer comme traitée').first);
      await tester.pumpAndSettle();
      expect(find.text('Local réservé'), findsNothing);
      expect(find.text('Notification traitée.'), findsOneWidget);
      expect(find.byTooltip('Notifications : 1 à traiter'), findsOneWidget);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('Local réservé'), findsOneWidget);

      await tester.drag(find.text('Rapport du CU'), const Offset(500, 0));
      await tester.pumpAndSettle();
      expect(find.text('Rapport du CU'), findsNothing);

      await tester.tap(find.text('Tout marquer comme traité'));
      await tester.pumpAndSettle();
      expect(find.text('2 notifications traitées.'), findsOneWidget);
      expect(find.text('Tour à faire'), findsOneWidget);
      expect(find.textContaining('C’est le tour de la Meute.'), findsOneWidget);
      expect(server.bodiesOf(put), [
        {
          'ids': [9],
          'dismissed': true,
        },
        {
          'ids': [9],
          'dismissed': false,
        },
        {
          'ids': [5],
          'dismissed': true,
        },
        {
          'ids': [9, 3],
          'dismissed': true,
        },
      ]);
    },
  );

  testWidgets(
    'an administrator signed in as a member sees their notifications, and neither reads them nor puts them away',
    (tester) async {
      final server = _serverOf([_notification(1)]);
      await pumpApp(
        tester,
        server,
        user: _baloo,
        openedBy: userJson(),
        location: '/notifications',
      );
      expect(find.text('Demain : Poubelles'), findsOneWidget);
      expect(find.byTooltip('Marquer comme traitée'), findsNothing);
      expect(server.bodiesOf('POST /api/notifications/read'), isEmpty);
      expect(find.byTooltip('Notifications : 1 non lue'), findsOneWidget);
    },
  );

  testWidgets(
    'Mon compte lists, once « Détails » is open, the types that concern the member, module by module, each on until they turn it off; one the server does not take stays as it was',
    (tester) async {
      Map<String, dynamic> type(String id, String group, String title) => {
        'id': id,
        'group': group,
        'title': title,
        'detail': 'Quand',
        'on': true,
      };
      var refuses = false;
      final server = _serverOf(
        [],
        routes: {
          'GET /api/notifications/types': (_) => (
            200,
            {
              'types': [
                type('a', 'Tâches', 'Tour à faire'),
                type('b', 'Tâches', 'Tour en retard'),
                type('c', 'Locaux', 'Réponse à une réservation'),
              ],
            },
          ),
          'PATCH /api/notifications/types/b': (_) =>
              refuses ? (500, {'error': 'server_error'}) : (200, {'ok': true}),
        },
      );
      await pumpApp(tester, server, user: _baloo, location: '/account');
      expect(find.text('Tour à faire'), findsNothing);
      expect(find.text('Tous les types sont activés'), findsOneWidget);
      await tester.tap(find.text('Détails'));
      await tester.pumpAndSettle();
      expect(
        [
          find.text('Tâches').evaluate().length,
          find.text('Locaux').evaluate().length,
        ],
        [1, 1],
      );
      bool on(String title) => tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, title))
          .value;
      expect([on('Tour à faire'), on('Tour en retard')], [true, true]);

      await tester.tap(find.text('Tour en retard'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/notifications/types/b'), [
        {'on': false},
      ]);
      expect([on('Tour à faire'), on('Tour en retard')], [true, false]);
      expect(find.text('1 type désactivé'), findsOneWidget);

      refuses = true;
      await tester.tap(find.text('Tour en retard'));
      await tester.pumpAndSettle();
      expect(on('Tour en retard'), isFalse);
    },
  );

  testWidgets(
    'from Mon compte, « Ce que je dois » shows what the member owes each section and how to pay it, and what one owes them',
    (tester) async {
      Map<String, dynamic> debt(
        String name, {
        required int balance,
        List<Object> due = const [],
        List<Object> owed = const [],
        bool account = false,
      }) => {
        'section': {'id': 1, 'name': name, 'branch': 'louveteaux'},
        'name': 'Baloo Ours',
        'due': due,
        'owed': owed,
        'balance': balance,
        'account': account
            ? {'holder': 'Meute', 'iban': 'BE68539007547034'}
            : null,
        'qr': account ? 'BCD' : null,
      };
      Map<String, dynamic> line(String description, int amount) => {
        'date': '2026-11-02',
        'amount': amount,
        'description': description,
        'activity': 'Camp',
      };
      var sections = [
        debt(
          'Meute',
          balance: 2500,
          due: [line('Week-end', 3500)],
          owed: [line('Bois', 1000)],
          account: true,
        ),
        debt('Troupe', balance: 700, due: [line('Gaufres', 700)]),
        debt('Staff', balance: -1200, owed: [line('Peinture', 1200)]),
      ];
      final server = _serverOf(
        [],
        routes: {
          'GET /api/notifications/types': (_) => (200, {'types': <Object>[]}),
          'GET /api/me/debts': (_) => (200, {'sections': sections}),
        },
      );
      await pumpApp(tester, server, user: _baloo, location: '/account');
      await tester.tap(find.text('Ce que je dois'));
      await tester.pumpAndSettle();
      expect(find.text('Tu dois ${euros(2500)}'), findsOneWidget);
      expect(find.text('02/11/2026 · Camp · Week-end'), findsOneWidget);
      expect(find.byType(QrImageView), findsOneWidget);
      expect(
        find.text('BE68 5390 0754 7034\nMeute\nCommunication : Baloo Ours'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('La section te doit ${euros(1200)}'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Demande au comptable de la section'),
        findsOneWidget,
      );

      sections = [];
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, server, user: _baloo, location: '/account/debts');
      expect(find.textContaining('Tu ne dois rien'), findsOneWidget);
    },
  );

  group('the notifications on a device, asked for in Mon compte', () {
    // [asked]: how the server reaches each device that asked; [app]: whether it reaches the
    // Android app.
    FakeServer serverOf(List<String> asked, {bool app = false}) => FakeServer({
      'GET /api/me': (_) => (200, {'user': _baloo}),
      'GET /api/auth/status': (_) => (200, status()),
      'GET /api/notifications/types': (_) => (200, {'types': <Object>[]}),
      'GET /api/push': (_) => (200, {'key': 'server-key', 'app': app}),
      'POST /api/push/devices': (body) {
        final address = (body['endpoint'] ?? body['token']) as String;
        if (!asked.contains(address)) asked.add(address);
        return (201, {'ok': true});
      },
      'DELETE /api/push/devices': (_) {
        asked.clear();
        return (200, {'ok': true});
      },
      'POST /api/push/test': (_) => (200, {'sent': asked.length}),
      'POST /api/auth/logout': (_) => (200, {'ok': true}),
    });

    testWidgets(
      'an animateur asks for them on this device, tries one, and gives them up',
      (tester) async {
        final asked = <String>[];
        final server = serverOf(asked);
        final device = FakePushDevice();
        await pumpApp(
          tester,
          server,
          user: _baloo,
          push: device,
          location: '/account',
        );
        expect(
          find.textContaining('même quand l’application est fermée'),
          findsOneWidget,
        );
        expect(find.text('Envoyer une notification d’essai'), findsNothing);
        expect(asked, isEmpty);

        await wholePage(tester);
        await tester.tap(find.text('Notifications sur cet appareil'));
        await tester.pumpAndSettle();
        expect(device.keys, ['server-key']);
        expect(server.bodiesOf('POST /api/push/devices'), [
          {
            'endpoint': 'https://push.test/1',
            'p256dh': 'point',
            'auth': 'secret',
          },
        ]);

        await tester.tap(find.text('Envoyer une notification d’essai'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Notification d’essai envoyée'),
          findsOneWidget,
        );

        await tester.tap(find.text('Notifications sur cet appareil'));
        await tester.pumpAndSettle();
        expect(device.subscribed, isNull);
        expect(asked, isEmpty);
        expect(find.text('Envoyer une notification d’essai'), findsNothing);
      },
    );

    testWidgets(
      'a member whose browser refuses them reads how to allow them, and nothing is asked of the server',
      (tester) async {
        final asked = <String>[];
        await pumpApp(
          tester,
          serverOf(asked),
          user: _baloo,
          push: FakePushDevice(granted: false),
          location: '/account',
        );
        await tester.ensureVisible(find.text('Notifications sur cet appareil'));
        await tester.tap(find.text('Notifications sur cet appareil'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Les notifications sont refusées'),
          findsOneWidget,
        );
        expect(asked, isEmpty);
        expect(find.text('Envoyer une notification d’essai'), findsNothing);
      },
    );

    testWidgets(
      'a device that asked for them before is the member’s who opens the app on it, until they sign out',
      (tester) async {
        final asked = <String>[];
        final device = FakePushDevice(subscribed: 'https://push.test/9');
        await pumpApp(
          tester,
          serverOf(asked),
          user: _baloo,
          push: device,
          location: '/account',
        );
        expect(asked, ['https://push.test/9']);
        expect(find.text('Envoyer une notification d’essai'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Se déconnecter'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Se déconnecter'));
        await tester.pumpAndSettle();
        expect(device.subscribed, isNull);
        expect(asked, isEmpty);
      },
    );

    testWidgets(
      'the Android app asks for them by its token, where the server reaches it; touched, a notification opens its page, and one that comes with the app in front is said',
      (tester) async {
        final asked = <String>[];
        final server = serverOf(asked, app: true);
        final device = FakePushDevice(throughFirebase: true);
        addTearDown(device.close);
        await pumpApp(tester, server, user: _baloo, push: device);
        device.received.add((
          title: 'Demain : Sortie des poubelles',
          body: 'C’est le tour de Meute Fleur Rouge.',
          url: '/account',
          opened: true,
        ));
        await tester.pumpAndSettle();
        expect(find.text('Mon compte'), findsOneWidget);

        await tester.ensureVisible(find.text('Notifications sur cet appareil'));
        await tester.tap(find.text('Notifications sur cet appareil'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/push/devices'), [
          {'token': 'https://push.test/1'},
        ]);

        device.received.add((
          title: '99e Admin',
          body: 'Les notifications arrivent bien sur cet appareil.',
          url: '/tasks',
          opened: false,
        ));
        await tester.pumpAndSettle();
        expect(
          find.text(
            '99e Admin\nLes notifications arrivent bien sur cet appareil.',
          ),
          findsOneWidget,
        );
        expect(find.text('Voir'), findsOneWidget);

        await tester.ensureVisible(find.text('Notifications sur cet appareil'));
        await tester.tap(find.text('Notifications sur cet appareil'));
        await tester.pumpAndSettle();
        expect(asked, isEmpty);
      },
    );

    testWidgets(
      'where the device shows none, Mon compte says so, how an iPhone gets them in its browser, and that the bell has them all',
      (tester) async {
        for (final (push, said) in [
          (FakePushDevice(throughFirebase: true), 'par la cloche'),
          (null, 'par la cloche'),
          (FakePushDevice(supported: false), 'à l’écran d’accueil'),
        ]) {
          await tester.pumpWidget(const SizedBox());
          await pumpApp(
            tester,
            serverOf([]),
            user: _baloo,
            push: push,
            location: '/account',
          );
          expect(find.textContaining(said), findsOneWidget);
          expect(find.text('Notifications sur cet appareil'), findsNothing);
        }
      },
    );
  });
}
