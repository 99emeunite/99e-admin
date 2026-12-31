import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:admin_scouts/data/app_state.dart';
import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/main.dart';
import 'package:admin_scouts/ui/shell.dart';

import 'support.dart';

Finder _barButton(String tooltip) => find.ancestor(
  of: find.byTooltip(tooltip),
  matching: find.byType(BarButton),
);

/// The asset a button of the bar draws, in a square.
Future<String> _barIcon(WidgetTester tester, String tooltip) async {
  final loader =
      tester
              .widget<SvgPicture>(
                find.descendant(
                  of: _barButton(tooltip),
                  matching: find.byType(SvgPicture),
                ),
              )
              .bytesLoader
          as SvgAssetLoader;
  final drawing = await tester.runAsync(() => vg.loadPicture(loader, null));
  expect(drawing!.size, const Size(96, 96));
  drawing.picture.dispose();
  return loader.assetName;
}

void main() {
  testWidgets(
    'the home page lists the modules, Compta, Membres, Ventes, Locaux, Tâches, Calendrier, CU, Camps, Formations and Explos π: Compta opens from it, and the modules button comes back',
    (tester) async {
      final member = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': member}),
        'GET /api/compta': (_) => (
          200,
          {
            'years': [],
            'activities': [],
            'sections': [],
            'unitTreasurer': false,
            'linked': true,
          },
        ),
      });
      await pumpApp(tester, server, user: member);
      expect(find.byTooltip('Modules'), findsNothing);
      expect(find.text('Membres'), findsOneWidget);
      expect(find.text('Ventes'), findsOneWidget);
      expect(find.text('Locaux'), findsOneWidget);
      expect(find.text('Tâches'), findsOneWidget);
      expect(find.text('Calendrier'), findsOneWidget);
      expect(find.text('CU'), findsOneWidget);
      expect(find.text('Camps'), findsOneWidget);
      expect(find.text('Formations'), findsOneWidget);
      expect(find.text('Explos π'), findsOneWidget);

      await tester.tap(find.text('Compta'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tu n’as accès à la comptabilité d’aucune section'),
        findsOneWidget,
      );
      expect(find.text('Compta'), findsOneWidget);

      await tester.tap(find.byTooltip('Modules'));
      await tester.pumpAndSettle();
      expect(find.text('Bonjour Baloo'), findsOneWidget);
    },
  );

  testWidgets(
    'Android’s back gesture closes a dialog, then the page over a module, then the module; it leaves the app from the home page alone',
    (tester) async {
      // Android closes the app by itself, without asking it, once told that nothing is left to go
      // back to.
      bool? handlesBack;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            handlesBack = call.arguments as bool;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      Future<void> back() async {
        expect(handlesBack, isTrue);
        expect(await tester.binding.handlePopRoute(), isTrue);
        await tester.pumpAndSettle();
      }

      final staff = userJson(isAdmin: false, unitStaff: true);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': staff}),
        'GET /api/rooms': (_) => (
          200,
          {
            'reads': true,
            'decides': true,
            'linked': true,
            'calendarLinked': true,
            'meetingsLinked': false,
            'today': '2099-01-06',
            'sections': [],
            'rooms': [],
            'bookings': [],
          },
        ),
        'GET /api/rooms/bookings': (_) => (200, {'bookings': []}),
      });
      await pumpApp(tester, server, user: staff, location: '/rooms/list');
      await tester.tap(find.text('Nouveau local'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await back();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Liste des locaux'), findsOneWidget);

      await back();
      expect(find.text('Liste des locaux'), findsNothing);
      expect(find.byTooltip('Modules'), findsOneWidget);

      await back();
      expect(find.text('Bonjour Akela'), findsOneWidget);
      expect(handlesBack, isFalse);
      expect(await tester.binding.handlePopRoute(), isFalse);

      for (final page in ['Mon compte', 'Notifications']) {
        await tester.tap(find.byTooltip(page));
        await tester.pumpAndSettle();
        await back();
        expect(find.text('Bonjour Akela'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'Cotisations and Attestations are on the home page of the unit staff and of the administrators alone',
    (tester) async {
      for (final (user, shown) in [
        (userJson(id: 2, name: 'Baloo', isAdmin: false), findsNothing),
        (
          userJson(id: 5, name: 'Hathi', isAdmin: false, unitStaff: true),
          findsOneWidget,
        ),
        (userJson(), findsOneWidget),
      ]) {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': user}),
        });
        await pumpApp(tester, server, user: user);
        expect(find.text('Bonjour ${user['name']}'), findsOneWidget);
        expect(find.text('Cotisations'), shown);
        expect(find.text('Attestations'), shown);
      }
    },
  );

  testWidgets(
    'the home page greets a member by their totem, or by their name without one: « Bonjour » from 5:00, « Bonsoir » from 18:00, also when the app comes back to the front',
    (tester) async {
      final baloo = userJson(
        id: 2,
        name: 'Baloo Ours',
        isAdmin: false,
        totem: 'Ours brun',
      );
      var me = baloo;
      var now = DateTime(2026, 10, 1, 4, 59);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': me}),
      });
      final app = await pumpApp(tester, server, user: baloo, now: () => now);
      expect(find.text('Bonsoir Ours brun'), findsOneWidget);
      expect(find.textContaining('Baloo Ours'), findsNothing);

      Future<void> comeBackAt(int hour, int minute) async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        now = DateTime(2026, 10, 1, hour, minute);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
      }

      await comeBackAt(5, 0);
      expect(find.text('Bonjour Ours brun'), findsOneWidget);
      await comeBackAt(17, 59);
      expect(find.text('Bonjour Ours brun'), findsOneWidget);
      await comeBackAt(18, 0);
      expect(find.text('Bonsoir Ours brun'), findsOneWidget);

      me = userJson(id: 2, name: 'Baloo Ours', isAdmin: false);
      await tester.runAsync(app.refreshUser);
      await tester.pumpAndSettle();
      expect(find.text('Bonsoir Baloo Ours'), findsOneWidget);
    },
  );

  testWidgets('each module has its crest on the home page', (tester) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
    });
    await pumpApp(tester, server, user: userJson());
    for (final (name, crest) in [
      ('Compta', 'compta'),
      ('Membres', 'members'),
      ('Cotisations', 'dues'),
      ('Attestations', 'attestations'),
      ('Ventes', 'sales'),
      ('Locaux', 'rooms'),
      ('Tâches', 'tasks'),
      ('Calendrier', 'schedule'),
      ('CU', 'cu'),
      ('Camps', 'camps'),
      ('Formations', 'trainings'),
      ('Explos π', 'explos'),
    ]) {
      final picture = tester.widget<SvgPicture>(
        find.descendant(
          of: find.widgetWithText(InkWell, name),
          matching: find.byType(SvgPicture),
        ),
      );
      final drawing = await tester.runAsync(
        () => vg.loadPicture(picture.bytesLoader, null),
      );
      expect(
        (picture.bytesLoader as SvgAssetLoader).assetName,
        'assets/modules/$crest.svg',
      );
      expect(drawing!.size, const Size(96, 96));
      drawing.picture.dispose();
    }
  });

  testWidgets(
    'the scout of Mon compte wears the shirt of the member’s branch, the Route’s t-shirt for the Iama too, and the shirt of before for an account linked to no member',
    (tester) async {
      for (final (branch, icon) in [
        (null, 'account'),
        ('baladins', 'account_baladins'),
        ('louveteaux', 'account_louveteaux'),
        ('eclaireurs', 'account_eclaireurs'),
        ('pionniers', 'account_pionniers'),
        ('route', 'account_route'),
        ('iama', 'account_route'),
        ('staff', 'account_staff'),
      ]) {
        final user = userJson(branch: branch);
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': user}),
          'GET /api/auth/status': (_) => (200, status()),
          'GET /api/notifications': (_) => (200, {'notifications': []}),
        });
        await pumpApp(tester, server, user: user);
        expect(
          await _barIcon(tester, 'Mon compte'),
          'assets/bar/$icon.svg',
          reason: '$branch',
        );
      }
    },
  );

  testWidgets(
    'the bar has its icons in colour, the shield lighter on the dark theme, and a ring around the one that is open',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) => (200, status()),
        'GET /api/notifications': (_) => (200, {'notifications': []}),
      });
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      bool ringed(String tooltip) =>
          (tester
                      .widget<Material>(
                        find.descendant(
                          of: _barButton(tooltip),
                          matching: find.byType(Material),
                        ),
                      )
                      .shape!
                  as OutlinedBorder)
              .side
              .width ==
          2;

      await pumpApp(tester, server, user: userJson(), location: '/account');
      expect(
        [
          await _barIcon(tester, 'Modules'),
          await _barIcon(tester, 'Passer en mode admin'),
          await _barIcon(tester, 'Notifications'),
          await _barIcon(tester, 'Mon compte'),
        ],
        [
          'assets/bar/modules.svg',
          'assets/bar/admin.svg',
          'assets/bar/notifications.svg',
          'assets/bar/account.svg',
        ],
      );
      expect([ringed('Notifications'), ringed('Mon compte')], [false, true]);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(
        await _barIcon(tester, 'Passer en mode admin'),
        'assets/bar/admin_dark.svg',
      );

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect([ringed('Notifications'), ringed('Mon compte')], [true, false]);
    },
  );

  testWidgets('on a phone, the modules stand in the middle of the home page', (
    tester,
  ) async {
    tester.view.physicalSize =
        const Size(400, 800) * tester.view.devicePixelRatio;
    addTearDown(tester.view.resetPhysicalSize);
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
    });
    await pumpApp(tester, server, user: userJson());
    expect(tester.getCenter(find.text('Compta')).dx, 88);
    expect(tester.getCenter(find.text('Membres')).dx, 200);
    expect(tester.getCenter(find.text('Cotisations')).dx, 312);
  });

  testWidgets(
    'on a wide screen, the wheel scrolls a page wherever the mouse is, at its sides too',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
      });
      await pumpApp(tester, server, user: userJson());
      await expectWheelScrollsAnywhere(tester, find.text('Bonjour Akela'));
    },
  );

  testWidgets('Mon compte opens from the bar, under its own title', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/auth/status': (_) => (200, status()),
    });
    await pumpApp(tester, server, user: userJson());
    await tester.tap(find.byTooltip('Mon compte'));
    await tester.pumpAndSettle();
    expect(find.text('Mon compte'), findsOneWidget);
    await wholePage(tester);
    expect(find.text('Se déconnecter'), findsOneWidget);
    await tester.tap(find.byTooltip('Modules'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Akela'), findsOneWidget);
  });

  testWidgets(
    'the app is light or dark as the device is, until the member chooses in Mon compte: the choice holds at the next opening, signed out too, until « Automatique »',
    (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/auth/status': (_) => (200, status()),
        'POST /api/auth/logout': (_) => (200, {'ok': true}),
      });
      Brightness shown() =>
          Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await pumpApp(tester, server, user: userJson(), location: '/account');
      await wholePage(tester);
      expect(shown(), Brightness.dark);
      await tap('Clair');
      expect(shown(), Brightness.light);

      final reopened = AppState(
        serverUrl: 'http://server.test',
        filePick: FakeFilePick([]),
        store: MemoryStore(),
        httpClient: server.client,
      );
      await tester.runAsync(reopened.init);
      await tester.pumpWidget(
        AdminApp(
          key: UniqueKey(),
          state: reopened,
          initialLocation: '/account',
        ),
      );
      await tester.pumpAndSettle();
      expect(shown(), Brightness.light);

      await tap('Automatique');
      expect(shown(), Brightness.dark);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(shown(), Brightness.light);

      await tap('Sombre');
      await tap('Se déconnecter');
      expect(find.text('Se connecter'), findsWidgets);
      expect(shown(), Brightness.dark);
    },
  );

  testWidgets('signing out from Mon compte leads to the sign-in page', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/auth/status': (_) => (200, status()),
      'POST /api/auth/logout': (_) => (200, {'ok': true}),
    });
    await pumpApp(tester, server, user: userJson(), location: '/account');
    await wholePage(tester);
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Se déconnecter'), findsNothing);
    expect(find.text('Se connecter'), findsWidgets);
  });
}
