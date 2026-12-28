import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

void main() {
  testWidgets(
    'the home page lists the modules, Compta, Membres, Ventes, Locaux and Tâches: Compta opens from it, and the modules button comes back',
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
    expect(find.text('Se déconnecter'), findsOneWidget);
    await tester.tap(find.byTooltip('Modules'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Akela'), findsOneWidget);
  });

  testWidgets('signing out from Mon compte leads to the sign-in page', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/auth/status': (_) => (200, status()),
      'POST /api/auth/logout': (_) => (200, {'ok': true}),
    });
    await pumpApp(tester, server, user: userJson(), location: '/account');
    await tester.ensureVisible(find.text('Se déconnecter'));
    await tester.tap(find.text('Se déconnecter'));
    await tester.pumpAndSettle();
    expect(find.text('Se déconnecter'), findsNothing);
    expect(find.text('Se connecter'), findsWidgets);
  });
}
