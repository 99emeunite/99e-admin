import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide Route;
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'support.dart';

Finder field(String label) => find.widgetWithText(TextField, label);

Finder logo(String asset) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName == asset,
);

const thisYear = {'id': 1, 'startYear': 2026, 'current': true};
const nextYear = {'id': 2, 'startYear': 2027, 'current': false};

/// The registry as an administrator reads it; [delegates] null and [canImport] false for an
/// animateur. [people]: those to search among.
Map<String, dynamic> registryJson(
  List<Map<String, dynamic>> sections, {
  int? delegates = 0,
  bool canImport = true,
  bool linked = true,
  List<Map<String, dynamic>> people = const [],
  Map<String, dynamic> year = thisYear,
}) => {
  'year': year,
  'years': [nextYear, thisYear],
  'sections': sections,
  'people': people,
  'delegates': delegates,
  'canImport': canImport,
  'linked': linked,
  'lastDeskImport': null,
};

Map<String, dynamic> person(
  int id,
  String first,
  String last,
  List<String> functions, {
  Map<String, dynamic>? user,
  String? totem,
  Map<String, dynamic>? cubTotem,
  List<Map<String, dynamic>> contacts = const [],
  List<Map<String, dynamic>> family = const [],
}) => {
  'id': id,
  'firstName': first,
  'lastName': last,
  'gender': 'H',
  'birthDate': '2016-03-04',
  'email': '${first.toLowerCase()}@example.be',
  'phone': null,
  'mobile': '0470 12 34 56',
  'address': {
    'street': 'Rue des Loups',
    'number': '7',
    'box': null,
    'postalCode': '1080',
    'city': 'Molenbeek-Saint-Jean',
  },
  'contacts': contacts,
  'family': family,
  'totem': totem,
  'cubTotem': cubTotem,
  'user': user,
  'functions': functions,
};

const meute = {'id': 3, 'name': 'Meute', 'branch': 'louveteaux', 'members': 3};
const troupe = {
  'id': 4,
  'name': 'Troupe',
  'branch': 'eclaireurs',
  'members': 1,
};

/// [person] as the registry gives them, in each of [sections] with the functions they hold there.
Map<String, dynamic> registered(
  Map<String, dynamic> person, [
  List<Map<String, dynamic>> sections = const [meute],
]) => {
  ...person,
  'sections': [for (final s in sections) s['name']],
  'memberships': [
    for (final s in sections)
      {
        'sectionId': s['id'],
        'name': s['name'],
        'branch': s['branch'],
        'functions': person['functions'],
        'treasurer': person['treasurer'] ?? false,
      },
  ],
};

/// The registry and the page of the Meute, whose members are [people].
Map<String, Route> meuteRoutes(
  List<Map<String, dynamic>> Function() people, {
  bool admin = true,
}) => {
  'GET /api/members': (_) => (
    200,
    registryJson(
      [meute],
      delegates: admin ? 0 : null,
      canImport: admin,
      people: [for (final p in people()) registered(p)],
    ),
  ),
  'GET /api/members/sections/3': (_) =>
      (200, {'section': meute, 'people': people()}),
};

Future<void> back(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Retour'));
  await tester.pumpAndSettle();
}

/// Tall enough for a member's whole page to be built.
Future<void> tall(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 1600));
  await tester.pumpAndSettle();
}

/// The address the browser shows.
String address(WidgetTester tester) {
  final router = GoRouter.of(tester.element(find.byType(Scaffold).last));
  return router.routeInformationParser
      .restoreRouteInformation(router.routerDelegate.currentConfiguration)!
      .uri
      .toString();
}

void main() {
  testWidgets(
    'on a wide screen, what the bar of a section’s page holds stands over the page, not at the edges of the window; on a phone, it takes the whole width',
    (tester) async {
      final server = FakeServer(meuteRoutes(() => []));
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final (window, left, right) in [
        (1920.0, 600.0, 1320.0),
        (400.0, 0.0, 400.0),
      ]) {
        await tester.binding.setSurfaceSize(Size(window, 900));
        await tester.pumpAndSettle();
        expect(
          tester.getTopLeft(find.byTooltip('Retour')).dx,
          inInclusiveRange(left, left + 16),
        );
        expect(
          tester.getTopRight(find.byTooltip('Supprimer')).dx,
          inInclusiveRange(right - 16, right),
        );
      }
    },
  );

  testWidgets(
    'a new section is sent with its name and branch, and listed with its branch’s logo',
    (tester) async {
      var sections = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (200, registryJson(sections)),
        'POST /api/admin/sections': (body) {
          sections = [
            {'id': 1, ...body, 'members': 0},
          ];
          return (201, {'id': 1, ...body});
        },
      });
      await pumpApp(tester, server, user: userJson());
      await tester.tap(find.text('Membres'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune section pour l’instant.'), findsOneWidget);

      await tester.tap(find.text('Nouvelle section'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Nom'), ' Seeonee ');
      await tester.tap(find.text('Louveteaux'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(server.bodiesOf('POST /api/admin/sections'), [
        {'name': 'Seeonee', 'branch': 'louveteaux'},
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.widgetWithText(ListTile, 'Seeonee'), findsOneWidget);
      expect(find.text('Louveteaux · 0 membre'), findsOneWidget);
      expect(logo('assets/logos/louveteaux.png'), findsOneWidget);
    },
  );

  testWidgets(
    'the Membres module lists the sections, then under « Unité » the Route, the unit staff and the délégués, all three with the app’s logo; the délégués’ page lists the délégués and suppléants délégués, each with the sections they lead, their details opening as in their section',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            [
              {'id': 1, 'name': 'Meute', 'branch': 'louveteaux', 'members': 4},
              {'id': 2, 'name': 'Troupe', 'branch': 'eclaireurs', 'members': 3},
              {'id': 4, 'name': 'Clan', 'branch': 'iama', 'members': 13},
              {'id': 3, 'name': 'Équipe', 'branch': 'staff', 'members': 5},
            ],
            delegates: 2,
            people: [
              registered(
                person(4, 'Baloo', 'Ours', ['Animateur'], totem: 'Ours brun'),
              ),
            ],
          ),
        ),
        'GET /api/members/delegates': (_) => (
          200,
          {
            'delegates': [
              {
                ...person(4, 'Baloo', 'Ours', ['Délégué'], totem: 'Ours brun'),
                'sections': ['Meute'],
              },
              {
                ...person(5, 'Kaa', 'Python', ['Suppléant délégué']),
                'sections': ['Troupe'],
              },
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: userJson());
      await tall(tester);
      await tester.tap(find.text('Membres'));
      await tester.pumpAndSettle();

      final lines = [
        'Sections',
        'Louveteaux · 4 membres',
        'Éclaireurs · 3 membres',
        'Unité',
        'Iama · 13 membres',
        'Équipe',
        'Délégués',
      ];
      final ys = [for (final l in lines) tester.getTopLeft(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('5 membres'), findsOneWidget);
      expect(find.text('2 membres'), findsOneWidget);
      expect(logo('assets/logos/unite.png'), findsNWidgets(3));
      expect(find.textContaining('Baloo'), findsNothing);

      await tester.ensureVisible(find.text('Délégués'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Délégués'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Délégués'), findsOneWidget);
      final rows = [
        'Délégué (1)',
        'Baloo Ours · Ours brun',
        'Suppléant délégué (1)',
        'Kaa Python',
      ];
      final rowYs = [for (final r in rows) tester.getTopLeft(find.text(r)).dy];
      expect(rowYs, orderedEquals([...rowYs]..sort()));
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Kaa Python'),
          matching: find.text('Troupe'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Baloo Ours · Ours brun'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Baloo Ours'), findsOneWidget);
      expect(find.text('Totem : Ours brun'), findsOneWidget);
      await back(tester);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Unité'), findsOneWidget);
    },
  );

  testWidgets('« Modules » brings back the home page from the Membres', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      ...meuteRoutes(() => []),
    });
    await pumpApp(tester, server, user: userJson(), location: '/members');
    expect(find.text('Meute'), findsOneWidget);
    await tester.tap(find.byTooltip('Modules'));
    await tester.pumpAndSettle();
    expect(find.text('Bonjour Akela'), findsOneWidget);
  });

  testWidgets(
    'a member’s card lists, under their own details, each contact Desk gives them: who they are, their e-mail address and their phones, each to copy',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            person(
              1,
              'Mowgli',
              'Jungle',
              ['Scout'],
              contacts: [
                {
                  'kind': 'Père',
                  'lastName': 'Jungle',
                  'firstName': 'Shere',
                  'email': 'shere@example.be',
                  'phone': null,
                  'mobile': '+32470123456',
                },
                {
                  'kind': 'Mère',
                  'lastName': 'Louve',
                  'firstName': null,
                  'email': null,
                  'phone': '024123456',
                  'mobile': null,
                },
                {
                  'kind': 'Autre',
                  'lastName': 'Panthère',
                  'firstName': 'Bagheera',
                  'email': 'bagheera@example.be',
                  'phone': null,
                  'mobile': null,
                },
              ],
            ),
          ],
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();

      final lines = [
        'mowgli@example.be',
        'Père : Shere Jungle',
        'shere@example.be',
        '+32470123456',
        'Mère : Louve',
        '024123456',
        'Autre contact : Bagheera Panthère',
        'bagheera@example.be',
        'Pas de compte dans 99e Admin.',
      ];
      await tall(tester);
      final ys = [for (final l in lines) tester.getTopLeft(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'shere@example.be'),
          matching: find.byTooltip('Copier'),
        ),
        findsOneWidget,
      );
    },
  );

  for (final (platform, app, url) in [
    (
      TargetPlatform.android,
      'Google Maps',
      'https://www.google.com/maps/search/?api=1&query=Rue+des+Loups+7%2C+1080+Molenbeek-Saint-Jean',
    ),
    (
      TargetPlatform.iOS,
      'Plans',
      'https://maps.apple.com/?q=Rue+des+Loups+7%2C+1080+Molenbeek-Saint-Jean',
    ),
  ]) {
    testWidgets('a member’s address opens in $app on ${platform.name}', (
      tester,
    ) async {
      final launcher = fakeUrlLauncher();
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            person(1, 'Mowgli', 'Jungle', ['Scout']),
          ],
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/people/1',
      );

      await tester.tap(find.byTooltip('Ouvrir dans $app'));
      await tester.pumpAndSettle();
      expect(launcher.opened, [(url, PreferredLaunchMode.externalApplication)]);
    }, variant: TargetPlatformVariant.only(platform));
  }

  testWidgets(
    'a member’s page lists the sections they are in, what they are there, and the other members of their family, with their totems as the search shows them, each opening on its page, whose address the browser shows; back returns the way one came',
    (tester) async {
      final mowgli = person(
        1,
        'Mowgli',
        'Jungle',
        ['Scout'],
        family: [
          {
            'id': 2,
            'firstName': 'Kaa',
            'lastName': 'Python',
            'totem': 'Python royal',
            'cubTotem': 'Kaa',
            'sections': ['Meute', 'Troupe'],
          },
        ],
      );
      final kaa = person(
        2,
        'Kaa',
        'Python',
        ['Animateur'],
        totem: 'Python royal',
        cubTotem: {'name': 'Kaa', 'fixed': false},
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            [meute, troupe],
            people: [
              registered(mowgli),
              registered(kaa, [meute, troupe]),
            ],
          ),
        ),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'section': meute,
            'people': [mowgli, kaa],
          },
        ),
        'GET /api/members/sections/4': (_) => (
          200,
          {
            'section': troupe,
            'people': [kaa],
          },
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      await tall(tester);
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/sections/3');
      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/people/1');
      expect(find.widgetWithText(ListTile, 'Animé'), findsOneWidget);

      await tester.tap(find.text('Kaa Python · Python royal · Kaa'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/people/2');
      expect(find.widgetWithText(AppBar, 'Kaa Python'), findsOneWidget);
      expect(find.text('De la même famille'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Meute'), findsOneWidget);

      await tester.tap(find.text('Troupe'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/sections/4');
      expect(find.widgetWithText(AppBar, 'Troupe'), findsOneWidget);

      await back(tester);
      expect(find.widgetWithText(AppBar, 'Kaa Python'), findsOneWidget);
      await back(tester);
      expect(find.widgetWithText(AppBar, 'Mowgli Jungle'), findsOneWidget);
      await back(tester);
      expect(address(tester), '/members/sections/3');
    },
  );

  testWidgets(
    'a member’s address opens their page, with the way back to Membres; an animateur sees there the other sections and the family they have no access to, without a link',
    (tester) async {
      final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            [meute],
            delegates: null,
            canImport: false,
            people: [
              registered(
                person(
                  1,
                  'Mowgli',
                  'Jungle',
                  ['Scout'],
                  family: [
                    {
                      'id': 2,
                      'firstName': 'Kaa',
                      'lastName': 'Python',
                      'totem': null,
                      'cubTotem': null,
                      'sections': ['Troupe'],
                    },
                  ],
                ),
                [meute, troupe],
              ),
            ],
          ),
        ),
      });
      await pumpApp(tester, server, user: baloo, location: '/members/people/1');
      await tall(tester);
      expect(find.widgetWithText(AppBar, 'Mowgli Jungle'), findsOneWidget);
      for (final (title, opens) in [('Meute', true), ('Kaa Python', false)]) {
        final tile = tester.widget<ListTile>(
          find.widgetWithText(ListTile, title),
        );
        expect(tile.onTap != null, opens, reason: title);
      }
      expect(
        tester
            .widgetList<ListTile>(find.widgetWithText(ListTile, 'Troupe'))
            .map((t) => t.onTap),
        everyElement(isNull),
      );
      await back(tester);
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);
    },
  );

  testWidgets(
    'the address of a member the reader has no access to, or who left the unit, says so',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(() => []),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/people/7',
      );
      expect(
        find.text(
          'Ce membre n’est pas dans le registre de cette année, ou tu n’as pas accès à sa fiche.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a member who reads the Route alone sees it under « Unité », and no empty « Sections »',
    (tester) async {
      final akru = userJson(id: 2, name: 'Akru', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': akru}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            [
              {'id': 1, 'name': 'Clan', 'branch': 'route', 'members': 13},
            ],
            delegates: null,
            canImport: false,
          ),
        ),
      });
      await pumpApp(tester, server, user: akru, location: '/members');
      expect(find.text('Unité'), findsOneWidget);
      expect(find.text('Route · 13 membres'), findsOneWidget);
      expect(find.text('Sections'), findsNothing);
      expect(find.text('Aucune section pour l’instant.'), findsNothing);
    },
  );

  testWidgets(
    'the route, the Iama, the unit staff and the délégués show the app’s logo',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson([
            {'id': 1, 'name': 'Clan', 'branch': 'route', 'members': 1},
            {'id': 2, 'name': 'Clan Iama', 'branch': 'iama', 'members': 13},
            {'id': 3, 'name': 'Staff d’unité', 'branch': 'staff', 'members': 8},
          ]),
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      expect(find.text('Route · 1 membre'), findsOneWidget);
      expect(find.text('Iama · 13 membres'), findsOneWidget);
      expect(logo('assets/logos/unite.png'), findsNWidgets(4));
    },
  );

  testWidgets(
    'a section opens on its members, each with their totem, Akela for the meute’s lead: the animateurs first, the animateur responsable, named so, at their head, the Animés last; with its name in Desk',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson([
            {'id': 3, 'name': 'Meute', 'branch': 'louveteaux', 'members': 4},
          ]),
        ),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'section': {
              'id': 3,
              'name': 'Meute',
              'branch': 'louveteaux',
              'deskCode': 'BH099L1',
              'deskName': 'MEUTE FLEUR ROUGE',
            },
            'people': [
              person(1, 'Mowgli', 'Jungle', ['Scout']),
              person(
                2,
                'Akru',
                'Aigle',
                ['Animateur'],
                totem: 'Aigle royal',
                cubTotem: {'name': null, 'fixed': false},
              ),
              person(3, 'Raksha', 'Louve', ['Scout']),
              person(
                4,
                'Baloo',
                'Ours',
                ['Animateur responsable'],
                totem: 'Ours brun',
                cubTotem: {'name': 'Akela', 'fixed': true},
              ),
            ],
          },
        ),
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();

      expect(find.text('Louveteaux · 4 membres'), findsOneWidget);
      expect(
        find.text('Dans Desk : MEUTE FLEUR ROUGE (BH099L1)'),
        findsOneWidget,
      );
      final headers = [
        'Animateurs (2)',
        'Baloo Ours · Akela',
        // No louveteau totem entered yet: Desk's.
        'Akru Aigle · Aigle royal',
        'Animés (2)',
        'Mowgli Jungle',
      ];
      final ys = [for (final h in headers) tester.getTopLeft(find.text(h)).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.textContaining('Scout'), findsNothing);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Baloo Ours · Akela'),
          matching: find.textContaining('Animateur responsable · 04/03/2016'),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Animateur responsable'), findsOneWidget);
      // A member without a totem shows only their name.
      expect(find.text('Mowgli Jungle'), findsOneWidget);

      await tester.tap(find.byTooltip('Retour'));
      await tester.pumpAndSettle();
      expect(find.text('Louveteaux · 4 membres'), findsOneWidget);
    },
  );

  testWidgets(
    'a function’s title is in the plural once several members hold it',
    (tester) async {
      const plurals = {
        'Animateur': 'Animateurs',
        "Animateur d'unité": "Animateurs d'unité",
        "Equipier d'unité": "Equipiers d'unité",
        'Délégué': 'Délégués',
        'Suppléant délégué': 'Suppléants délégués',
      };
      final functions = plurals.keys.toList();
      // Counted once among the animateurs, though they hold both functions.
      var people = [
        person(1, 'Akru', 'Aigle', [...functions, 'Animateur responsable']),
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'section': {'id': 3, 'name': 'Meute', 'branch': 'louveteaux'},
            'people': people,
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      // Tall enough for every function to be built.
      await tester.binding.setSurfaceSize(const Size(400, 3000));
      await tester.pump();
      for (final f in functions) {
        expect(find.text('$f (1)'), findsOneWidget);
      }

      people = [...people, person(2, 'Baloo', 'Ours', functions)];
      await tester.fling(find.byType(ListView), const Offset(0, 1500), 1000);
      await tester.pumpAndSettle();
      for (final title in plurals.values) {
        expect(find.text('$title (2)'), findsOneWidget);
      }
    },
  );

  testWidgets('a member is linked to an account that has no member yet', (
    tester,
  ) async {
    var baloo = person(2, 'Baloo', 'Ours', ['Animateur']);
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      ...meuteRoutes(() => [baloo]),
      'GET /api/admin/users': (_) => (
        200,
        {
          'users': [
            accountJson(userJson(), personId: 9),
            accountJson(
              userJson(id: 5, name: 'Baloo O.', email: 'baloo@example.be'),
            ),
          ],
        },
      ),
      'PATCH /api/admin/people/2': (body) {
        baloo = {
          ...baloo,
          'user': {'id': 5, 'name': 'Baloo O.'},
        };
        return (200, {'ok': true});
      },
    });
    await pumpApp(
      tester,
      server,
      user: userJson(),
      location: '/members/sections/3',
    );
    await tester.tap(find.text('Baloo Ours'));
    await tester.pumpAndSettle();
    expect(find.text('Pas de compte dans 99e Admin.'), findsOneWidget);
    expect(
      find.text('Rue des Loups 7, 1080 Molenbeek-Saint-Jean'),
      findsOneWidget,
    );

    await tall(tester);
    await tester.tap(find.text('Relier à un compte'));
    await tester.pumpAndSettle();
    // Akela's account is already linked to another member.
    expect(find.text('Akela'), findsNothing);
    await tester.tap(find.text('Baloo O.'));
    await tester.pumpAndSettle();

    expect(server.bodiesOf('PATCH /api/admin/people/2'), [
      {'userId': 5},
    ]);
    expect(find.text('Compte : Baloo O.'), findsOneWidget);
    await back(tester);
    expect(find.byTooltip('Compte : Baloo O.'), findsOneWidget);
  });

  testWidgets(
    'an animateur is designated the section’s treasurer from their details; a member led cannot be',
    (tester) async {
      var raksha = person(
        2,
        'Raksha',
        'Louve',
        ['Animateur'],
        user: {'id': 5, 'name': 'Raksha'},
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            raksha,
            person(4, 'Mowgli', 'Jungle', ['Scout']),
          ],
        ),
        'PATCH /api/admin/sections/3/people/2': (body) {
          raksha = {...raksha, 'treasurer': body['treasurer']};
          return (200, {'ok': true});
        },
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      expect(find.byTooltip('Comptable de la section'), findsNothing);

      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.text('Comptable de la section'), findsNothing);
      await back(tester);

      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comptable de la section'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/sections/3/people/2'), [
        {'treasurer': true},
      ]);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await back(tester);
      expect(find.byTooltip('Comptable de la section'), findsOneWidget);

      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comptable de la section'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/sections/3/people/2').last, {
        'treasurer': false,
      });
      await back(tester);
      expect(find.byTooltip('Comptable de la section'), findsNothing);
    },
  );

  testWidgets(
    'an animateur without an account is invited from their details, a scout or a linked animateur not',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            person(2, 'Kaa', 'Python', ['Animateur']),
            person(
              5,
              'Raksha',
              'Louve',
              ['Animateur'],
              user: {'id': 5, 'name': 'Raksha'},
            ),
            person(4, 'Mowgli', 'Jungle', ['Scout']),
          ],
        ),
        'POST /api/admin/invites': (_) => (
          201,
          {
            'code': 'ABCDEFGHJK',
            'expiresAt': DateTime(2026, 12, 28).millisecondsSinceEpoch,
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      for (final name in ['Mowgli Jungle', 'Raksha Louve']) {
        await tester.tap(find.text(name));
        await tester.pumpAndSettle();
        expect(find.text('Inviter'), findsNothing);
        await back(tester);
      }

      await tester.tap(find.text('Kaa Python'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inviter'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/admin/invites'), [
        {'personId': 2},
      ]);
      expect(find.text('Invitation pour Kaa Python'), findsOneWidget);
      expect(find.text('ABCDE FGHJK'), findsOneWidget);
      expect(
        find.textContaining('Envoie ce code à Kaa Python, à kaa@example.be.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'the invite of an animateur says it was sent to them by e-mail; one whose e-mail did not leave says why, and is to pass on',
    (tester) async {
      Map<String, dynamic>? error;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            person(2, 'Kaa', 'Python', ['Animateur']),
          ],
        ),
        'POST /api/admin/invites': (_) => (
          201,
          {
            'code': 'ABCDEFGHJK',
            'expiresAt': DateTime(2026, 12, 28).millisecondsSinceEpoch,
            'email': {'to': 'kaa@example.be', 'error': error},
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      Future<void> invite() async {
        await tester.tap(find.text('Kaa Python'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Inviter'));
        await tester.pumpAndSettle();
        expect(find.text('ABCDE FGHJK'), findsOneWidget);
      }

      await invite();
      expect(
        find.textContaining(
          'Ce code a été envoyé par e-mail à Kaa Python, à kaa@example.be. Il sert une fois, jusqu’au 28/12/2026',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      await back(tester);

      error = {
        'error': 'mail_tests_only',
        'emails': ['kaa@example.be'],
      };
      await invite();
      expect(
        find.textContaining(
          'Ce serveur n’écrit qu’à ses adresses de test : kaa@example.be n’en est pas. Envoie ce code à Kaa Python, à kaa@example.be.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'from the page of an animateur who has no account, an administrator opens one made for them, told so first: the app is the animateur’s, under a line that brings the administrator back to the page of that account; one made ahead is opened too, and its animateur still invited; no such button for who signs in to theirs',
    (tester) async {
      final akela = userJson();
      final kaa = userJson(
        id: 9,
        name: 'Kaa Python',
        email: 'kaa@example.be',
        isAdmin: false,
        hasPassword: false,
      );
      var me = akela;
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': me}),
        ...meuteRoutes(
          () => [
            person(2, 'Kaa', 'Python', ['Animateur']),
            person(
              3,
              'Chil',
              'Vautour',
              ['Animateur'],
              user: {'id': 6, 'name': 'Chil Vautour', 'signsIn': false},
            ),
            person(
              5,
              'Raksha',
              'Louve',
              ['Animateur'],
              user: {'id': 5, 'name': 'Raksha', 'signsIn': true},
            ),
          ],
        ),
        'GET /api/admin/users': (_) => (
          200,
          {
            'users': [accountJson(akela), accountJson(kaa)],
          },
        ),
        'POST /api/admin/people/2/impersonate': (_) {
          me = kaa;
          return (201, {'token': 'kaa-token', 'user': kaa});
        },
        'POST /api/auth/logout': (_) {
          me = akela;
          return (200, {'ok': true});
        },
      });
      await pumpApp(
        tester,
        server,
        user: akela,
        location: '/members/sections/3',
      );
      await tall(tester);

      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      expect(find.text('Compte : Raksha'), findsOneWidget);
      expect(find.text('Se connecter à sa place'), findsNothing);
      await back(tester);

      await tester.tap(find.text('Chil Vautour'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Compte : Chil Vautour, créé d’avance : personne ne s’y connecte encore.',
        ),
        findsOneWidget,
      );
      expect(find.text('Inviter'), findsOneWidget);
      expect(find.text('Délier le compte'), findsOneWidget);
      await tester.tap(find.text('Se connecter à sa place'));
      await tester.pumpAndSettle();
      expect(find.textContaining('pas encore de compte'), findsNothing);
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      await back(tester);

      await tester.tap(find.text('Kaa Python'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Se connecter à sa place'));
      await tester.pumpAndSettle();
      expect(find.text('Ouvrir le compte de Kaa Python ?'), findsOneWidget);
      expect(
        find.text(
          'Kaa n’a pas encore de compte : il lui en sera créé un, que son invitation lui remettra. Tu verras 99e Admin comme cette personne, avec ses droits. Ce que tu y feras sera enregistré à son nom.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Ouvrir son compte'));
      await tester.pumpAndSettle();

      const banner = 'Compte de Kaa Python · Revenir à mon compte';
      expect(find.text('Bonjour Kaa Python'), findsOneWidget);
      expect(find.text(banner), findsOneWidget);

      await tester.tap(find.text(banner));
      await tester.pumpAndSettle();
      expect(find.text(banner), findsNothing);
      expect(find.widgetWithText(AppBar, 'Kaa Python'), findsOneWidget);
      expect(
        find.textContaining('Créé d’avance par un administrateur'),
        findsOneWidget,
      );
      expect(server.requests.last.token, 'session-token');
    },
  );

  testWidgets(
    'a meute’s animateur is given their louveteau totem in their details, Akela’s being fixed',
    (tester) async {
      var akru = person(
        2,
        'Akru',
        'Aigle',
        ['Animateur'],
        totem: 'Aigle royal',
        cubTotem: {'name': null, 'fixed': false},
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        ...meuteRoutes(
          () => [
            akru,
            person(
              4,
              'Baloo',
              'Ours',
              ['Animateur responsable'],
              totem: 'Ours brun',
              cubTotem: {'name': 'Akela', 'fixed': true},
            ),
          ],
        ),
        'PATCH /api/admin/people/2': (body) {
          akru = {
            ...akru,
            'cubTotem': {'name': body['cubTotem'], 'fixed': false},
          };
          return (200, {'ok': true});
        },
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );

      await tester.tap(find.text('Baloo Ours · Akela'));
      await tester.pumpAndSettle();
      expect(find.text('Totem : Ours brun'), findsOneWidget);
      expect(find.text('Totem louveteau : Akela'), findsOneWidget);
      expect(find.byTooltip('Modifier le totem louveteau'), findsNothing);
      await back(tester);

      await tester.tap(find.text('Akru Aigle · Aigle royal'));
      await tester.pumpAndSettle();
      expect(find.text('Totem louveteau : à définir'), findsOneWidget);
      await tester.tap(find.byTooltip('Modifier le totem louveteau'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Totem louveteau'), ' Chil ');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      expect(server.bodiesOf('PATCH /api/admin/people/2'), [
        {'cubTotem': 'Chil'},
      ]);
      expect(find.text('Totem louveteau : Chil'), findsOneWidget);
      await back(tester);
      expect(find.text('Akru Aigle · Chil'), findsOneWidget);
    },
  );

  testWidgets(
    'a Desk file is shown before it is imported: its new members and those leaving, with their totem or louveteau totem, and each section’s members',
    (tester) async {
      final file = utf8.encode('ID Membre,Membre : Nom\n1000001,Jungle\n');
      var sections = <Map<String, dynamic>>[];
      Map<String, dynamic> member(
        String first,
        String last,
        String? totem,
        String key,
        List<String> values, {
        String? cubTotem,
      }) => {
        'firstName': first,
        'lastName': last,
        'totem': totem,
        'cubTotem': cubTotem,
        key: values,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (200, registryJson(sections)),
        'POST /api/members/desk-import': (body) {
          if (body['apply'] == true) {
            sections = [
              {
                'id': 1,
                'name': 'MEUTE FLEUR ROUGE',
                'branch': 'louveteaux',
                'members': 3,
              },
            ];
          }
          return (
            200,
            {
              'people': 244,
              'comparedTo': 2026,
              'moving': [
                {
                  ...member('Kaa', 'Python', null, 'sections', ['LA TROUPE']),
                  'from': ['MEUTE FLEUR ROUGE'],
                },
              ],
              'arriving': [
                member('Mowgli', 'Jungle', null, 'sections', [
                  'MEUTE FLEUR ROUGE',
                ]),
                member('Baloo', 'Ours', 'Ours brun', 'sections', [
                  'MEUTE FLEUR ROUGE',
                  'Staff d’unité',
                ], cubTotem: 'Akela'),
              ],
              'leaving': [
                member('Raksha', 'Louve', 'Louve grise', 'sections', [
                  'MEUTE FLEUR ROUGE',
                ]),
              ],
              'delegates': [
                member('Bagheera', 'Panthère', null, 'functions', ['Délégué']),
              ],
              'sections': [
                {
                  'name': 'MEUTE FLEUR ROUGE',
                  'branch': 'louveteaux',
                  'members': 4,
                  'state': 'created',
                  'people': [
                    member('Mowgli', 'Jungle', null, 'functions', ['Scout']),
                    member('Akru', 'Aigle', 'Aigle royal', 'functions', [
                      'Scout',
                    ]),
                    member('Raksha', 'Louve', null, 'functions', ['Animateur']),
                    member('Baloo', 'Ours', 'Ours brun', 'functions', [
                      'Animateur responsable',
                    ], cubTotem: 'Akela'),
                  ],
                },
                {
                  'name': 'Staff d’unité',
                  'branch': 'staff',
                  'members': 8,
                  'state': 'linked',
                  'people': [],
                },
              ],
            },
          );
        },
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        files: FakeFilePick([file]),
        location: '/members',
      );
      await tester.tap(find.text('Importer de Desk'));
      await tester.pumpAndSettle();

      expect(find.text('Importer de Desk en 2026-2027 ?'), findsOneWidget);
      expect(
        find.text('244 membres dans le fichier, dont 2 nouveaux.'),
        findsOneWidget,
      );
      expect(find.text('Baloo Ours · Akela'), findsOneWidget);
      expect(find.text('MEUTE FLEUR ROUGE, Staff d’unité'), findsOneWidget);
      expect(
        find.text(
          '1 membre n’est plus dans Desk : il sera retiré de 2026-2027.',
        ),
        findsOneWidget,
      );
      expect(find.text('Raksha Louve · Louve grise'), findsOneWidget);
      expect(find.text('1 membre change de section.'), findsOneWidget);
      expect(find.text('MEUTE FLEUR ROUGE → LA TROUPE'), findsOneWidget);
      expect(find.text('4 membres · nouvelle section'), findsOneWidget);
      expect(
        find.text('8 membres · rejoint la section du même nom'),
        findsOneWidget,
      );

      expect(find.text('1 membre, compté dans sa section'), findsOneWidget);
      await tester.ensureVisible(find.text('1 membre, compté dans sa section'));
      await tester.tap(find.text('1 membre, compté dans sa section'));
      await tester.pumpAndSettle();
      expect(find.text('Délégué (1)'), findsOneWidget);
      expect(find.text('Bagheera Panthère'), findsOneWidget);

      // A section unfolds on its members, its lead first, the Animés last.
      expect(find.text('Akru Aigle · Aigle royal'), findsNothing);
      await tester.tap(find.text('4 membres · nouvelle section'));
      await tester.pumpAndSettle();
      final lines = [
        'Animateurs (2)',
        'Animateur responsable',
        'Raksha Louve',
        'Animés (2)',
        'Akru Aigle · Aigle royal',
      ];
      final ys = [for (final l in lines) tester.getTopLeft(find.text(l)).dy];
      expect(ys, orderedEquals([...ys]..sort()));
      // Among the new members, and in the section.
      expect(find.text('Baloo Ours · Akela'), findsNWidgets(2));

      await tester.tap(find.text('Importer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/members/desk-import'), [
        {'file': base64Encode(file), 'yearId': 1, 'apply': false},
        {'file': base64Encode(file), 'yearId': 1, 'apply': true},
      ]);
      expect(
        find.text('Import Desk de 2026-2027 terminé : 244 membres.'),
        findsOneWidget,
      );
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);
    },
  );

  testWidgets(
    'the Membres open on the current year; another year chosen, the import, the section’s page and the member’s card are that year’s, where no treasurer is designated and no one is invited',
    (tester) async {
      await tall(tester);
      final baloo = person(4, 'Baloo', 'Ours', ['Animateur']);
      late final FakeServer server;
      Map<String, dynamic> asked() =>
          server.requests.last.query['yearId'] == '2' ? nextYear : thisYear;
      server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson([meute], people: [registered(baloo)], year: asked()),
        ),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'year': asked(),
            'section': meute,
            'people': [baloo],
          },
        ),
        'POST /api/members/desk-import': (_) => (
          200,
          {
            'people': 2,
            'comparedTo': 2026,
            'arriving': [],
            'moving': [],
            'leaving': [
              {
                'firstName': 'Kaa',
                'lastName': 'Python',
                'totem': null,
                'cubTotem': null,
                'sections': ['Meute'],
              },
            ],
            'delegates': [],
            'sections': [],
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        files: FakeFilePick([utf8.encode('x')]),
        location: '/members',
      );
      expect(server.requests.last.query, isEmpty);

      // Without a connection, a year not read yet leaves the one shown.
      server.offline = true;
      await tester.tap(find.byTooltip('Année suivante'));
      await tester.pumpAndSettle();
      server.offline = false;
      expect(find.text('2026-2027'), findsOneWidget);
      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/sections/3');
      await back(tester);

      await tester.tap(find.byTooltip('Année suivante'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Les membres de 2027-2028 ne sont pas encore'),
        findsOneWidget,
      );

      await tester.tap(find.text('Importer de Desk'));
      await tester.pumpAndSettle();
      expect(find.text('Importer de Desk en 2027-2028 ?'), findsOneWidget);
      expect(
        find.text(
          '1 membre quitte l’unité : il reste dans 2026-2027, sans être repris en 2027-2028.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(
        server.bodiesOf('POST /api/members/desk-import').single['yearId'],
        2,
      );

      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/sections/3?year=2');
      expect(find.text('Année scoute 2027-2028'), findsOneWidget);
      await tester.tap(find.text('Baloo Ours'));
      await tester.pumpAndSettle();
      expect(address(tester), '/members/people/4?year=2');
      expect(find.text('Année scoute 2027-2028'), findsOneWidget);
      expect(find.text('Comptable de la section'), findsNothing);
      expect(find.text('Inviter'), findsNothing);
      expect(find.text('Relier à un compte'), findsOneWidget);
    },
  );

  testWidgets('a file that is not a Desk export says what it lacks', (
    tester,
  ) async {
    final server = FakeServer({
      'GET /api/me': (_) => (200, {'user': userJson()}),
      'GET /api/members': (_) => (200, registryJson([])),
      'POST /api/members/desk-import': (_) => (
        400,
        {
          'error': 'desk_columns_missing',
          'columns': ['ID Membre', 'Type de contact'],
        },
      ),
    });
    await pumpApp(
      tester,
      server,
      user: userJson(),
      files: FakeFilePick([utf8.encode('Tiers,Nom\n1000001,Jungle\n')]),
      location: '/members',
    );
    await tester.tap(find.text('Importer de Desk'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Ce fichier n’est pas l’« Export des membres avec contacts » de Desk : il y manque ID Membre, Type de contact.',
      ),
      findsOneWidget,
    );
    expect(server.bodiesOf('POST /api/members/desk-import'), hasLength(1));
  });

  testWidgets(
    'a name already taken keeps the dialog open and says so; changed, the section is saved',
    (tester) async {
      var name = 'Troupe';
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'section': {
              'id': 3,
              'name': name,
              'branch': 'eclaireurs',
              'deskCode': 'BH099E1',
              'deskName': 'TROUPE',
            },
            'people': [],
          },
        ),
        'PATCH /api/admin/sections/3': (body) {
          if (body['name'] == 'Clan') {
            return (409, {'error': 'section_name_taken'});
          }
          name = body['name'] as String;
          return (200, {'id': 3, ...body});
        },
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      expect(find.text('Éclaireurs · 0 membre'), findsOneWidget);

      await tester.tap(find.byTooltip('Modifier'));
      await tester.pumpAndSettle();
      expect(find.text('Modifier la section'), findsOneWidget);
      // Desk's name stays as it is: only the name here changes.
      expect(
        find.text(
          'Dans Desk : TROUPE (BH099E1). L’import la reconnaît à ce code, quel que soit son nom ici.',
        ),
        findsOneWidget,
      );
      await tester.enterText(field('Nom'), 'Clan');
      await tester.tap(find.text('Route'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('Une section porte déjà ce nom.'), findsOneWidget);

      await tester.enterText(field('Nom'), 'Poste');
      await tester.tap(find.text('Pionniers'));
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/admin/sections/3'), [
        {'name': 'Clan', 'branch': 'route'},
        {'name': 'Poste', 'branch': 'pionniers'},
      ]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.widgetWithText(AppBar, 'Poste'), findsOneWidget);
    },
  );

  testWidgets(
    'a section is deleted once confirmed, back on the list without it',
    (tester) async {
      var sections = [
        {'id': 4, 'name': 'Ribambelle', 'branch': 'baladins', 'members': 0},
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (200, registryJson(sections)),
        'GET /api/members/sections/4': (_) =>
            (200, {'section': sections.single, 'people': []}),
        'DELETE /api/admin/sections/4': (_) {
          sections = [];
          return (200, {'ok': true});
        },
      });
      await pumpApp(tester, server, user: userJson(), location: '/members');
      await tester.tap(find.text('Ribambelle'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Supprimer la section Ribambelle ?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Aucune section pour l’instant.'), findsOneWidget);
    },
  );

  testWidgets(
    'an animateur opens Membres on the section they lead, with nothing of the unit, no import and no new section; its members’ cards show their details and who keeps the books, with nothing to change',
    (tester) async {
      final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),

        ...meuteRoutes(
          () => [
            person(1, 'Mowgli', 'Jungle', ['Scout']),
            {
              ...person(
                2,
                'Raksha',
                'Louve',
                ['Animateur'],
                cubTotem: {'name': null, 'fixed': false},
              ),
              'treasurer': true,
            },
          ],
          admin: false,
        ),
      });
      await pumpApp(tester, server, user: baloo);
      await tester.tap(find.text('Membres'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Membres'), findsOneWidget);
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);
      for (final hidden in [
        'Unité',
        'Délégués',
        'Nouvelle section',
        'Importer de Desk',
      ]) {
        expect(find.text(hidden), findsNothing, reason: hidden);
      }

      await tester.tap(find.text('Meute'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Modifier'), findsNothing);
      expect(find.byTooltip('Supprimer'), findsNothing);

      await tester.tap(find.text('Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.text('mowgli@example.be'), findsOneWidget);
      expect(find.text('Pas de compte dans 99e Admin.'), findsOneWidget);
      expect(find.text('Relier à un compte'), findsNothing);
      await back(tester);

      await tester.tap(find.text('Raksha Louve'));
      await tester.pumpAndSettle();
      expect(find.text('Totem louveteau : à définir'), findsOneWidget);
      expect(find.byTooltip('Modifier le totem louveteau'), findsNothing);
      expect(find.text('Comptable de la section'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Inviter'), findsNothing);
      expect(find.text('Relier à un compte'), findsNothing);
    },
  );

  testWidgets(
    'the unit staff reads every section and the délégués, and imports from Desk; only an administrator adds a section',
    (tester) async {
      final hathi = userJson(id: 2, name: 'Hathi', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': hathi}),
        'GET /api/members': (_) => (
          200,
          registryJson([
            {'id': 3, 'name': 'Meute', 'branch': 'louveteaux', 'members': 3},
            {'id': 4, 'name': 'Équipe', 'branch': 'staff', 'members': 2},
          ], delegates: 1),
        ),
      });
      await pumpApp(tester, server, user: hathi, location: '/members');
      for (final shown in ['Meute', 'Unité', 'Équipe', 'Délégués']) {
        expect(find.text(shown), findsOneWidget, reason: shown);
      }
      expect(find.text('Importer de Desk'), findsOneWidget);
      expect(find.text('Nouvelle section'), findsNothing);
    },
  );

  testWidgets(
    'an account that reads no section is told why: it is linked to no member, or to one who leads no section',
    (tester) async {
      var linked = false;
      final mowgli = userJson(id: 2, name: 'Mowgli', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': mowgli}),
        'GET /api/members': (_) => (
          200,
          registryJson([], delegates: null, canImport: false, linked: linked),
        ),
      });
      await pumpApp(tester, server, user: mowgli, location: '/members');
      expect(
        find.textContaining('Ton compte n’est relié à aucun membre'),
        findsOneWidget,
      );
      expect(find.text('Sections'), findsNothing);

      linked = true;
      await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tu n’as accès aux membres d’aucune section'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a search lists, in place of the sections, the members whose card holds each word typed, in any field but the address: their name, either totem, their e-mail address, a phone however typed, a contact; whatever the accents, the case or the words’ order. One found opens on their card',
    (tester) async {
      final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            [
              {'id': 3, 'name': 'Meute', 'branch': 'louveteaux', 'members': 3},
            ],
            delegates: null,
            canImport: false,
            people: [
              registered(person(1, 'Hathi', 'Éléphant', ['Scout']), [
                meute,
                {'id': 9, 'name': 'Équipe', 'branch': 'staff'},
              ]),
              registered(
                person(
                  2,
                  'Baloo',
                  'Ours',
                  ['Animateur responsable'],
                  totem: 'Ours brun',
                  cubTotem: {'name': 'Akela', 'fixed': true},
                ),
              ),
              registered(
                person(
                  3,
                  'Mowgli',
                  'Jungle',
                  ['Scout'],
                  contacts: [
                    {
                      'kind': 'Père',
                      'lastName': 'Khan',
                      'firstName': 'Shere',
                      'email': 'tigre@example.be',
                      'phone': null,
                      'mobile': '+32 470 99 88 77',
                    },
                  ],
                ),
              ),
            ],
          ),
        ),
      });
      await pumpApp(tester, server, user: baloo, location: '/members');
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);
      expect(find.textContaining('Hathi'), findsNothing);

      Future<void> search(String typed) async {
        await tester.enterText(field('Rechercher un membre'), typed);
        await tester.pump();
      }

      const hathi = 'Hathi Éléphant';
      const akela = 'Baloo Ours · Ours brun · Akela';
      const mowgli = 'Mowgli Jungle';
      for (final (typed, found) in [
        ('BRUN balo', akela),
        ('akéla', akela),
        ('elephant', hathi),
        ('hathi@example', hathi),
        ('shere khan', mowgli),
        ('père', mowgli),
        ('tigre@', mowgli),
        ('0470998877', mowgli),
        ('+32470998877', mowgli),
        ('99 88 77', mowgli),
      ]) {
        await search(typed);
        for (final name in [hathi, akela, mowgli]) {
          expect(
            find.text(name),
            name == found ? findsOneWidget : findsNothing,
            reason: '« $typed » for $name',
          );
        }
      }
      expect(find.text('Sections'), findsNothing);
      expect(find.text('Louveteaux · 3 membres'), findsNothing);

      // Everyone's phone.
      await search('0470123456');
      expect(find.byType(ListTile), findsNWidgets(3));
      // Everyone's street and town: an address is not searched.
      for (final typed in ['loups', '1080', 'Molenbeek']) {
        await search(typed);
        expect(find.byType(ListTile), findsNothing, reason: typed);
      }
      await search('Bagheera');
      expect(find.text('Aucun membre ne correspond.'), findsOneWidget);

      await search('elephant');
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, hathi),
          matching: find.text('Meute, Équipe'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text(hathi));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, hathi), findsOneWidget);
      expect(find.text('hathi@example.be'), findsOneWidget);
      await back(tester);

      await tester.tap(find.byTooltip('Effacer'));
      await tester.pump();
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);
      expect(find.textContaining('Hathi'), findsNothing);
    },
  );

  testWidgets(
    'a section’s page has the same search: it keeps the members whose card holds what is typed, under their functions, a meute’s animateur found by their louveteau totem',
    (tester) async {
      final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'section': {'id': 3, 'name': 'Meute', 'branch': 'louveteaux'},
            'people': [
              person(
                1,
                'Mowgli',
                'Jungle',
                ['Scout'],
                contacts: [
                  {
                    'kind': 'Mère',
                    'lastName': 'Louve',
                    'firstName': 'Raksha',
                    'email': null,
                    'phone': '02 412 34 56',
                    'mobile': null,
                  },
                ],
              ),
              person(2, 'Akru', 'Aigle', ['Scout']),
              person(
                4,
                'Baloo',
                'Ours',
                ['Animateur responsable'],
                totem: 'Ours brun',
                cubTotem: {'name': 'Akela', 'fixed': true},
              ),
            ],
          },
        ),
      });
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/members/sections/3',
      );
      expect(find.text('Animés (2)'), findsOneWidget);

      Future<void> search(String typed) async {
        await tester.enterText(field('Rechercher un membre'), typed);
        await tester.pump();
      }

      await search('akela');
      expect(find.text('Baloo Ours · Akela'), findsOneWidget);
      expect(find.text('Animateur (1)'), findsOneWidget);
      expect(find.textContaining('Animés'), findsNothing);
      expect(find.text('Mowgli Jungle'), findsNothing);

      for (final typed in ['raksha', '024123456', 'jungle MOW']) {
        await search(typed);
        expect(find.text('Animés (1)'), findsOneWidget, reason: typed);
        expect(find.text('Mowgli Jungle'), findsOneWidget, reason: typed);
        expect(find.text('Akru Aigle'), findsNothing, reason: typed);
        expect(find.textContaining('Baloo'), findsNothing, reason: typed);
      }
      // The section still counts all its members.
      expect(find.text('Louveteaux · 3 membres'), findsOneWidget);

      await search('Bagheera');
      expect(find.text('Aucun membre ne correspond.'), findsOneWidget);
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pump();
      expect(find.text('Animés (2)'), findsOneWidget);
      expect(find.text('Baloo Ours · Akela'), findsOneWidget);
    },
  );

  testWidgets(
    'the animés of a meute are listed by sizaine, those in none last, the sizeniers first in theirs; a reader of the page makes a new one, or changes one and who leads it, and dissolves it once confirmed',
    (tester) async {
      Map<String, dynamic> cub(
        int id,
        String first,
        String last, [
        String? sizaine,
        bool sizenier = false,
      ]) => {
        ...person(id, first, last, ['Scout']),
        'patrol': sizaine,
        'leadsPatrol': sizenier,
      };
      final server = FakeServer({
        'GET /api/me': (_) =>
            (200, {'user': userJson(id: 2, name: 'Baloo', isAdmin: false)}),
        'GET /api/members/sections/3': (_) => (
          200,
          {
            'year': thisYear,
            'section': meute,
            'people': [
              cub(1, 'Mowgli', 'Jungle'),
              cub(2, 'Rikki', 'Mangouste', 'Gris'),
              cub(3, 'Ikki', 'Porc-épic', 'Bruns'),
              cub(4, 'Rama', 'Buffle', 'Gris', true),
              person(5, 'Baloo', 'Ours', ['Animateur']),
            ],
          },
        ),
        'PATCH /api/members/sections/3/patrols': (_) => (200, {'ok': true}),
      });
      Future<void> press(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      List<Map<String, dynamic>> sent() =>
          server.bodiesOf('PATCH /api/members/sections/3/patrols');
      await pumpApp(
        tester,
        server,
        user: userJson(id: 2, name: 'Baloo', isAdmin: false),
        location: '/members/sections/3',
      );
      await wholePage(tester);
      final ys = [
        for (final h in [
          'Animés (4)',
          'Sizaine Bruns (1)',
          'Ikki Porc-épic',
          'Sizaine Gris (2)',
          'Rama Buffle',
          'Rikki Mangouste',
          'Sans sizaine (1)',
          'Mowgli Jungle',
        ])
          tester.getTopLeft(find.text(h)).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('Sizenier'), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ListTile, 'Rama Buffle'),
          matching: find.text('Sizenier'),
        ),
        findsOneWidget,
      );

      Finder sizenier(String name) => find.descendant(
        of: find
            .ancestor(
              of: find.widgetWithText(CheckboxListTile, name),
              matching: find.byType(Row),
            )
            .first,
        matching: find.widgetWithText(FilterChip, 'Sizenier'),
      );
      await press(find.text('Nouvelle sizaine'));
      expect(sizenier('Mowgli Jungle'), findsNothing);
      expect(find.widgetWithText(CheckboxListTile, 'Baloo Ours'), findsNothing);
      await tester.enterText(field('Nom'), 'Blancs');
      await press(find.widgetWithText(CheckboxListTile, 'Mowgli Jungle'));
      await press(find.widgetWithText(CheckboxListTile, 'Rama Buffle'));
      await press(sizenier('Mowgli Jungle'));
      await press(sizenier('Rama Buffle'));
      await press(find.text('Enregistrer'));
      expect(sent().last, {
        'yearId': 1,
        'from': null,
        'name': 'Blancs',
        'personIds': [1, 4],
        'leaderIds': [1, 4],
      });

      await press(find.byTooltip('Modifier : Sizaine Gris'));
      expect(
        tester.widget<FilterChip>(sizenier('Rama Buffle')).selected,
        isTrue,
      );
      await tester.enterText(field('Nom'), 'Loups gris');
      await press(sizenier('Rikki Mangouste'));
      await press(find.widgetWithText(CheckboxListTile, 'Rama Buffle'));
      await press(find.text('Enregistrer'));
      expect(sent().last, {
        'yearId': 1,
        'from': 'Gris',
        'name': 'Loups gris',
        'personIds': [2],
        'leaderIds': [2],
      });

      await press(find.byTooltip('Modifier : Sizaine Bruns'));
      await press(find.text('Supprimer la sizaine'));
      expect(find.text('Supprimer la sizaine Bruns ?'), findsOneWidget);
      expect(sent(), hasLength(2));
      await press(find.text('Supprimer'));
      expect(sent().last, {
        'yearId': 1,
        'from': 'Bruns',
        'name': 'Bruns',
        'personIds': [],
        'leaderIds': [],
      });
      expect(find.text('Nouvelle sizaine'), findsOneWidget);
    },
  );

  testWidgets(
    'the animés of a new patrouille are listed with their totem, those in none first, and searched by first name, surname or totem; those ticked stay so out of the search',
    (tester) async {
      Map<String, dynamic> scout(
        int id,
        String first,
        String last, {
        String? totem,
        String? patrouille,
      }) => {
        ...person(id, first, last, ['Scout'], totem: totem),
        'patrol': patrouille,
      };
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members/sections/4': (_) => (
          200,
          {
            'year': thisYear,
            'section': troupe,
            'people': [
              scout(1, 'Zoé', 'Adam', patrouille: 'Aigles'),
              scout(2, 'Léo', 'Dupont', totem: 'Écureuil'),
              scout(3, 'Noa', 'Peeters', totem: 'Lynx', patrouille: 'Castors'),
              scout(4, 'Lina', 'Willems'),
            ],
          },
        ),
        'PATCH /api/members/sections/4/patrols': (_) => (200, {'ok': true}),
      });
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/4',
      );
      await wholePage(tester);
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder row(String name) => find.widgetWithText(CheckboxListTile, name);
      Finder listed() => find.byType(CheckboxListTile);
      double top(Finder finder) => tester.getTopLeft(finder).dy;
      Future<void> search(String words) async {
        await tester.enterText(field('Rechercher un nom ou un totem'), words);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Modifier : Patrouille Castors'));
      expect(
        top(row('Lina Willems')),
        lessThan(top(row('Noa Peeters · Lynx'))),
      );
      expect(top(row('Noa Peeters · Lynx')), lessThan(top(row('Zoé Adam'))));
      await tap(find.byTooltip('Annuler'));

      await tap(find.text('Nouvelle patrouille'));
      final ys = [
        for (final name in [
          'Léo Dupont · Écureuil',
          'Lina Willems',
          'Zoé Adam',
          'Noa Peeters · Lynx',
        ])
          top(row(name)),
      ];
      expect(ys, orderedEquals([...ys]..sort()));
      expect(find.text('Sans patrouille (2)'), findsWidgets);

      await tester.enterText(field('Nom'), 'Loutres');
      for (final (words, name) in [
        ('ecur', 'Léo Dupont · Écureuil'),
        ('peet', 'Noa Peeters · Lynx'),
        ('zoe', 'Zoé Adam'),
      ]) {
        await search(words);
        expect(listed(), findsOneWidget, reason: words);
        expect(row(name), findsOneWidget, reason: words);
      }
      await tap(row('Zoé Adam'));
      await search('lynx');
      await tap(row('Noa Peeters · Lynx'));
      expect(find.text('2 animés choisis'), findsOneWidget);
      await search('personne');
      expect(find.text('Aucun animé ne correspond.'), findsOneWidget);
      await tap(find.text('Enregistrer'));
      expect(server.bodiesOf('PATCH /api/members/sections/4/patrols'), [
        {
          'yearId': 1,
          'from': null,
          'name': 'Loutres',
          'personIds': [1, 3],
          'leaderIds': [],
        },
      ]);
    },
  );

  testWidgets(
    'an animé’s page says their patrouille and whether they are its CP, and changes both: another of the troupe, which they do not lead unasked, none, or a new one; one who does not read the section reads it alone, and a section of another branch has none to define',
    (tester) async {
      Map<String, dynamic> scout(
        int id,
        String first,
        String? patrouille, {
        bool cp = false,
      }) {
        final p = registered(person(id, first, 'Scout-Test', ['Scout']), [
          troupe,
        ]);
        (p['memberships'] as List).cast<Map>().single
          ..['patrol'] = patrouille
          ..['leadsPatrol'] = cp;
        return p;
      }

      const poste = {'id': 6, 'name': 'Poste', 'branch': 'pionniers'};
      var read = [troupe];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            read,
            people: [
              scout(4, 'Kaa', 'Aigles', cp: true),
              scout(5, 'Ikki', 'Castors'),
              scout(6, 'Rama', null),
            ],
          ),
        ),
        'PATCH /api/members/sections/4/people/4/patrol': (_) =>
            (200, {'ok': true}),
        'PATCH /api/members/sections/4/people/6/patrol': (_) =>
            (200, {'ok': true}),
        'GET /api/members/sections/6': (_) => (
          200,
          {
            'year': thisYear,
            'section': poste,
            'people': [
              person(7, 'Akru', 'Aigle', ['Scout']),
            ],
          },
        ),
      });
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> go(String address) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(address);
        await tester.pumpAndSettle();
      }

      List<Object?> sent(int id) => [
        for (final b in server.bodiesOf(
          'PATCH /api/members/sections/4/people/$id/patrol',
        ))
          [b['yearId'], b['patrol'], b['leads']],
      ];
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/people/4',
      );
      await wholePage(tester);
      expect(find.text('Patrouille : Aigles'), findsOneWidget);
      expect(find.text('CP'), findsOneWidget);
      await tap(find.byTooltip('Modifier la patrouille'));
      expect(find.text('Patrouille de Kaa'), findsOneWidget);
      await tap(find.widgetWithText(ChoiceChip, 'Castors'));
      await tap(find.text('Enregistrer'));
      await tap(find.byTooltip('Modifier la patrouille'));
      await tap(find.widgetWithText(ChoiceChip, 'Aucune'));
      expect(find.byType(SwitchListTile), findsNothing);
      await tap(find.text('Enregistrer'));
      expect(sent(4), [
        [1, 'Castors', false],
        [1, null, false],
      ]);

      await go('/members/people/6');
      expect(find.text('Patrouille : à définir'), findsOneWidget);
      expect(find.text('CP'), findsNothing);
      await tap(find.byTooltip('Modifier la patrouille'));
      await tap(find.widgetWithText(ChoiceChip, 'Nouvelle…'));
      await tester.enterText(field('Nom de la patrouille'), 'Loutres');
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(SwitchListTile, 'CP'));
      await tap(find.text('Enregistrer'));
      expect(sent(6), [
        [1, 'Loutres', true],
      ]);

      read = [];
      await go('/members/people/4');
      expect(find.text('Patrouille : Aigles'), findsOneWidget);
      expect(find.byTooltip('Modifier la patrouille'), findsNothing);

      await go('/members/sections/6');
      expect(find.text('Akru Aigle'), findsOneWidget);
      expect(find.textContaining('Nouvelle'), findsNothing);
    },
  );

  testWidgets(
    'an animé’s year in the section is listed beside their age and searched; their page changes it, telling the one of their birth year, and one who does not read the section only reads it there',
    (tester) async {
      var mowglis = 3;
      Map<String, dynamic> cub(int id, String first, int? year, int? byBirth) =>
          {
            ...person(id, first, 'Jungle', ['Scout']),
            'sectionYear': {'year': year, 'byBirth': byBirth, 'of': 4},
          };
      List<Map<String, dynamic>> people() => [
        cub(1, 'Mowgli', mowglis, 3),
        cub(2, 'Ikki', null, null),
        {
          ...person(3, 'Baloo', 'Ours', ['Animateur']),
          'sectionYear': null,
        },
      ];
      var read = [meute];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': userJson()}),
        'GET /api/members': (_) => (
          200,
          registryJson(
            read,
            people: [
              for (final p in people())
                {
                  ...registered(p),
                  'memberships': [
                    {
                      ...(registered(p)['memberships'] as List).single as Map,
                      'sectionYear': p['sectionYear'],
                    },
                  ],
                },
            ],
          ),
        ),
        'GET /api/members/sections/3': (_) =>
            (200, {'year': thisYear, 'section': meute, 'people': people()}),
        'PATCH /api/members/sections/3/people/1/section-year': (body) {
          mowglis = body['sectionYear'] as int;
          return (200, {'ok': true});
        },
      });
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Finder row(String name, String text) => find.descendant(
        of: find.widgetWithText(ListTile, name),
        matching: find.textContaining(text),
      );
      await pumpApp(
        tester,
        server,
        user: userJson(),
        location: '/members/sections/3',
      );
      await wholePage(tester);
      expect(row('Mowgli Jungle', ' · 3e année'), findsOneWidget);
      expect(row('Ikki Jungle', ' · année à définir'), findsOneWidget);
      expect(row('Baloo Ours', 'année'), findsNothing);
      await tester.enterText(field('Rechercher un membre'), '3e année');
      await tester.pumpAndSettle();
      expect(find.text('Mowgli Jungle'), findsOneWidget);
      expect(find.text('Ikki Jungle'), findsNothing);

      await tap(find.text('Mowgli Jungle'));
      expect(find.text('Année : 3e'), findsOneWidget);
      expect(find.textContaining('d’après'), findsNothing);
      await tap(find.byTooltip('Modifier l’année'));
      expect(find.text('Année de Mowgli dans la section'), findsOneWidget);
      expect(find.text('5e année'), findsNothing);
      expect(row('3e année', 'D’après l’année de naissance'), findsOneWidget);
      await tap(find.text('1re année'));
      expect(
        server.bodiesOf('PATCH /api/members/sections/3/people/1/section-year'),
        [
          {'yearId': 1, 'sectionYear': 1},
        ],
      );
      expect(find.text('Année : 1re'), findsOneWidget);
      expect(find.text('3e d’après l’année de naissance'), findsOneWidget);

      read = [];
      GoRouter.of(
        tester.element(find.byType(Scaffold).first),
      ).go('/members/people/2');
      await tester.pumpAndSettle();
      expect(find.text('Année : à définir'), findsOneWidget);
      expect(find.byTooltip('Modifier l’année'), findsNothing);
    },
  );
}
