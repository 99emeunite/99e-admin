import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_scouts/core/models.dart';
import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/ui/icons.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'shrink_test.dart' show photo;
import 'support.dart';

final raksha = userJson(id: 3, name: 'Raksha', isAdmin: false);

/// The scout year under way and the next one.
final current = scoutYearOf(DateTime.now());
final years = [
  {'id': 2, 'startYear': current + 1, 'current': false},
  {'id': 1, 'startYear': current, 'current': true},
];
final today = isoDate(DateTime.now());

const calendar = <String, Object?>{
  'id': 5,
  'listIds': [40],
  'name': 'Calendrier',
  'price': 1000,
  'activityId': null,
  'categoryId': null,
  'onSale': true,
  'imageId': null,
  'activityIssue': null,
};
const waffles = <String, Object?>{
  'id': 6,
  'listIds': [40],
  'name': 'Gaufres',
  'price': 350,
  'activityId': null,
  'categoryId': null,
  'onSale': true,
  'imageId': null,
  'activityIssue': null,
};
const bar = <String, Object?>{'id': 40, 'name': 'Bar', 'onSale': true};
const meuteAccount = {
  'id': 7,
  'name': 'Compte de la meute',
  'holder': 'Unité scoute 99e',
  'iban': 'BE68539007547034',
};

/// As the server names the unit's members to an animateur who sells.
const members = [
  {
    'id': 21,
    'firstName': 'Kaa',
    'lastName': 'Python',
    'totem': null,
    'cubTotem': null,
    'sections': ['Troupe'],
  },
  {
    'id': 22,
    'firstName': 'Mowgli',
    'lastName': 'Seeonee',
    'totem': null,
    'cubTotem': 'Grenouille',
    'sections': ['Meute'],
  },
];

String qrOf(int id, int amount, String text) => [
  'BCD',
  '002',
  '1',
  'SCT',
  '',
  'Unité scoute 99e',
  'BE68539007547034',
  'EUR${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}',
  '',
  '',
  text,
].join('\n');

/// [lines]: (article, quantity).
Map<String, dynamic> sale(
  int id,
  List<(Map<String, Object?>, int)> lines, {
  String? date,
  bool paid = true,
  bool cash = false,
  int? entryId,
  bool withQr = true,
  String? debtor,
}) {
  final amount = lines.fold(0, (sum, l) => sum + (l.$1['price'] as int) * l.$2);
  final what = [for (final (a, n) in lines) '$n × ${a['name']}'].join(', ');
  return {
    'id': id,
    'sectionId': 1,
    'date': date ?? today,
    'amount': amount,
    'lines': [
      for (final (i, (a, n)) in lines.indexed)
        {
          'id': id * 10 + i,
          'articleId': a['id'],
          'name': a['name'],
          'price': a['price'],
          'quantity': n,
          'activityId': a['activityId'],
          'categoryId': a['categoryId'],
          'entryId': entryId,
        },
    ],
    'description': 'Vente $id : $what',
    'bankAccountId': cash ? null : 7,
    'paid': paid && debtor == null,
    'debtorId': debtor == null ? null : 90,
    'debtor': debtor,
    'seller': 'Raksha',
    'qr': !paid && withQr && debtor == null
        ? qrOf(id, amount, 'Vente $id : ${what.replaceAll('×', 'x')}')
        : null,
  };
}

Map<String, dynamic> shop({
  bool canSell = true,
  bool canValidate = false,
  bool driveLinked = true,
  List<Map<String, Object?>> lists = const [bar],
  List<Map<String, Object?>> articles = const [calendar, waffles],
  Map<String, Object?>? account = meuteAccount,
  List<Map<String, dynamic>> sales = const [],
  List<Map<String, dynamic>> activities = const [],
  List<Map<String, dynamic>> categories = const [],
}) => {
  'section': {
    'id': 1,
    'name': 'Meute',
    'branch': 'louveteaux',
    'deskCode': null,
    'deskName': null,
  },
  'canSell': canSell,
  'canValidate': canValidate,
  'driveLinked': driveLinked,
  'lists': lists,
  'articles': articles,
  'account': account,
  'members': canSell ? members : const [],
  'sales': sales,
  'years': years,
  'activities': activities,
  'categories': categories,
};

Future<void> openShop(WidgetTester tester, FakeServer server) =>
    pumpApp(tester, server, user: raksha, location: '/sales/sections/1');

/// The bytes of the images shown on the page.
List<Uint8List> imagesShown(WidgetTester tester) => [
  for (final i in tester.widgetList<Image>(find.byType(Image)))
    if (i.image case MemoryImage(:final bytes)) bytes,
];

void main() {
  group('the module', () {
    testWidgets(
      'lists the sections whose sales a member reads, each with its sales waiting to be paid and to be validated, and opens one',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales': (_) => (
            200,
            {
              'sections': [
                {
                  'id': 1,
                  'name': 'Meute',
                  'branch': 'louveteaux',
                  'deskCode': null,
                  'deskName': null,
                  'canSell': true,
                  'canValidate': true,
                  'unpaid': 1,
                  'toValidate': 2,
                },
                {
                  'id': 2,
                  'name': 'Troupe',
                  'branch': 'eclaireurs',
                  'deskCode': null,
                  'deskName': null,
                  'canSell': false,
                  'canValidate': false,
                  'unpaid': 0,
                  'toValidate': 0,
                },
              ],
              'linked': true,
            },
          ),
          'GET /api/sales/sections/1': (_) => (200, shop()),
        });
        await pumpApp(tester, server, user: raksha, location: '/sales');
        expect(find.text('Louveteaux · Comptable'), findsOneWidget);
        expect(
          find.text('1 vente en attente de paiement · 2 ventes à valider'),
          findsOneWidget,
        );
        expect(find.text('Éclaireurs · Lecture seule'), findsOneWidget);

        await tester.tap(find.text('Meute'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(Tab, 'Vendre'), findsOneWidget);
        expect(find.text('Calendrier'), findsOneWidget);
      },
    );

    testWidgets(
      'tells a member whose account is linked to no one why it is empty',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales': (_) => (200, {'sections': [], 'linked': false}),
        });
        await pumpApp(tester, server, user: raksha, location: '/sales');
        expect(
          find.textContaining('Ton compte n’est relié à aucun membre'),
          findsOneWidget,
        );
      },
    );
  });

  group('selling', () {
    testWidgets(
      'an animateur picks how many of each article the buyer takes, then shows the payment QR code until the transfer is received',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final made = sale(12, [(calendar, 3), (waffles, 2)], paid: false);
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(sales: sales)),
          'POST /api/sales/sections/1/sales': (_) {
            sales = [made];
            return (201, made);
          },
          'POST /api/sales/12/paid': (_) {
            sales = [
              sale(12, [(calendar, 3), (waffles, 2)]),
            ];
            return (200, sales.single);
          },
        });
        await openShop(tester, server);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Encaisser'),
              )
              .onPressed,
          isNull,
        );
        for (final article in [
          'Gaufres',
          'Calendrier',
          'Calendrier',
          'Gaufres',
          'Calendrier',
          'Gaufres',
        ]) {
          await tester.tap(find.byTooltip('Un de plus : $article'));
          await tester.pump();
        }
        await tester.tap(find.byTooltip('Un de moins : Gaufres'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(3700)}'));
        await tester.pumpAndSettle();

        expect(server.bodiesOf('POST /api/sales/sections/1/sales'), [
          {
            'date': today,
            'lines': [
              {'articleId': 5, 'quantity': 3},
              {'articleId': 6, 'quantity': 2},
            ],
          },
        ]);
        expect(find.text('Vente 12'), findsOneWidget);
        expect(find.text(euros(3700)), findsOneWidget);
        expect(
          tester.widget<QrImageView>(find.byType(QrImageView)),
          isA<QrImageView>(),
        );
        expect(
          find.text(
            'Unité scoute 99e · BE68 5390 0754 7034\nVente 12 : 3 × Calendrier, 2 × Gaufres',
          ),
          findsOneWidget,
        );

        await tester.tap(find.text('Virement reçu'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/12/paid'), [
          {'cash': false},
        ]);
        expect(find.byType(QrImageView), findsNothing);
        expect(find.text('En attente de paiement'), findsNothing);
        expect(find.text('0'), findsNWidgets(2));
      },
    );

    testWidgets(
      'a sale left unpaid waits in « En attente de paiement », where it is paid in cash later, or cancelled once confirmed',
      (tester) async {
        var sales = [
          sale(12, [(calendar, 1)], paid: false),
          sale(13, [(waffles, 1)], paid: false),
        ];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(sales: sales)),
          'POST /api/sales/12/paid': (_) {
            sales = [
              sale(12, [(calendar, 1)], cash: true),
              sales.last,
            ];
            return (200, sales.first);
          },
          'DELETE /api/sales/13': (_) {
            sales = [sales.first];
            return (200, {'ok': true});
          },
        });
        await openShop(tester, server);
        expect(find.text('En attente de paiement'), findsOneWidget);
        await tester.tap(find.text('1 × Calendrier'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Payé en espèces'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/12/paid'), [
          {'cash': true},
        ]);
        expect(find.text('1 × Calendrier'), findsNothing);

        await tester.tap(find.text('1 × Gaufres'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byTooltip('Fermer : la vente attend son paiement'),
        );
        await tester.pumpAndSettle();
        expect(server.bodiesOf('DELETE /api/sales/13'), isEmpty);
        await tester.tap(find.text('1 × Gaufres'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Annuler la vente'));
        await tester.tap(find.widgetWithText(TextButton, 'Annuler la vente'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Annuler la vente'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('DELETE /api/sales/13'), hasLength(1));
        expect(find.text('En attente de paiement'), findsNothing);
      },
    );

    testWidgets(
      'an animateur sells on credit to a member of the unit, searched by totem: the sale no longer waits to be paid, and waits to be validated under the member’s name',
      (tester) async {
        var sales = <Map<String, dynamic>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(sales: sales)),
          'POST /api/sales/sections/1/sales': (_) {
            sales = [
              sale(12, [(calendar, 1)], paid: false),
            ];
            return (201, sales.single);
          },
          'POST /api/sales/12/credit': (_) {
            sales = [
              sale(12, [(calendar, 1)], debtor: 'Mowgli Seeonee'),
            ];
            return (200, sales.single);
          },
        });
        await openShop(tester, server);
        await tester.tap(find.byTooltip('Un de plus : Calendrier'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(1000)}'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('À crédit, à un membre'));
        await tester.tap(find.text('À crédit, à un membre'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Kaa Python'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Rechercher'),
          'grenouille',
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Kaa Python'), findsNothing);
        await tester.tap(find.textContaining('Mowgli Seeonee'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/12/credit'), [
          {'personId': 22},
        ]);
        expect(find.text('Vente 12'), findsNothing);
        expect(find.text('En attente de paiement'), findsNothing);

        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Vente 12 · Raksha · À crédit : Mowgli Seeonee'),
          findsOneWidget,
        );
        expect(
          find.text(
            '1 vente en ${scoutYearLabel(current)}, dont ${euros(1000)} à crédit',
          ),
          findsOneWidget,
        );
        expect(find.text('À valider'), findsOneWidget);
      },
    );

    testWidgets(
      'without the holder of the section’s account, the animateur is told so, and a sale has no QR code but is paid in cash',
      (tester) async {
        final unpaid = sale(12, [(calendar, 1)], paid: false, withQr: false);
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(account: {...meuteAccount, 'holder': null}, sales: [unpaid]),
          ),
        });
        await openShop(tester, server);
        expect(
          find.textContaining(
            'Le compte « Compte de la meute » n’a pas encore de titulaire',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('1 × Calendrier'));
        await tester.pumpAndSettle();
        expect(find.byType(QrImageView), findsNothing);
        expect(
          find.text(
            'Le compte de la section n’a pas encore de titulaire : cette vente se paie en espèces.',
          ),
          findsOneWidget,
        );
        expect(find.text('Virement reçu'), findsNothing);
        expect(find.text('Payé en espèces'), findsOneWidget);
      },
    );
  });

  group('lists of articles', () {
    const souper = <String, Object?>{
      'id': 41,
      'name': 'Souper',
      'onSale': true,
    };
    final soup = {
      ...waffles,
      'id': 8,
      'listIds': [41],
      'name': 'Soupe',
    };

    testWidgets(
      'an animateur goes from a list to another while selling: each shows its own articles, and what the buyer takes of them all is one sale',
      (tester) async {
        final made = sale(12, [(calendar, 2), (soup, 1)], paid: false);
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(lists: const [bar, souper], articles: [calendar, soup]),
          ),
          'POST /api/sales/sections/1/sales': (_) => (201, made),
        });
        await openShop(tester, server);
        expect(find.text('Calendrier'), findsOneWidget);
        expect(find.text('Soupe'), findsNothing);
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byTooltip('Un de plus : Calendrier'));
          await tester.pump();
        }

        await tester.tap(find.widgetWithText(ChoiceChip, 'Souper'));
        await tester.pumpAndSettle();
        expect(find.text('Calendrier'), findsNothing);
        expect(find.widgetWithText(ChoiceChip, 'Bar · 2'), findsOneWidget);
        await tester.tap(find.byTooltip('Un de plus : Soupe'));
        await tester.pump();
        await tester.tap(find.text('Encaisser ${euros(2350)}'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/sales/sections/1/sales').single['lines'],
          [
            {'articleId': 5, 'quantity': 2},
            {'articleId': 8, 'quantity': 1},
          ],
        );

        await tester.tap(
          find.byTooltip('Fermer : la vente attend son paiement'),
        );
        await tester.pumpAndSettle();
        expect(find.widgetWithText(ChoiceChip, 'Bar'), findsOneWidget);
        expect(find.byTooltip('Un de plus : Soupe'), findsOneWidget);
      },
    );

    testWidgets(
      'a list withdrawn from sale is no longer offered in « Vendre », with its articles, until it is on sale again; the only one left needs no choice',
      (tester) async {
        var lists = [bar, souper];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) =>
              (200, shop(lists: lists, articles: [calendar, soup])),
          'PATCH /api/sales/lists/40': (body) {
            lists = [
              {'id': 40, ...body},
              souper,
            ];
            return (200, lists.first);
          },
        });
        await openShop(tester, server);
        expect(find.byType(ChoiceChip), findsNWidgets(2));
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Retirer de la vente : Bar'));
        await tester.pumpAndSettle();
        expect(find.text('Liste pas en vente'), findsOneWidget);
        expect(
          tester
              .widget<AppIcon>(
                find.descendant(
                  of: find.byTooltip('Mettre en vente : Bar'),
                  matching: find.byType(AppIcon),
                ),
              )
              .icon,
          AppIcons.eyeSlash,
        );
        expect(find.text('Calendrier'), findsOneWidget);
        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('Calendrier'), findsNothing);
        expect(find.text('Soupe'), findsOneWidget);

        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Mettre en vente : Bar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.byType(ChoiceChip), findsNWidgets(2));
        expect(server.bodiesOf('PATCH /api/sales/lists/40'), [
          {'name': 'Bar', 'onSale': false},
          {'name': 'Bar', 'onSale': true},
        ]);
      },
    );

    testWidgets(
      'an animateur adds a first list, then an article in it, moves the article to another list, renames that list and deletes the one left empty',
      (tester) async {
        var lists = <Map<String, Object?>>[];
        var articles = <Map<String, Object?>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) =>
              (200, shop(lists: lists, articles: articles)),
          'POST /api/sales/sections/1/lists': (body) {
            final list = {'id': 40 + lists.length, ...body};
            lists = [...lists, list];
            return (201, list);
          },
          'PATCH /api/sales/lists/41': (body) {
            lists = [
              lists.first,
              {'id': 41, ...body},
            ];
            return (200, lists.last);
          },
          'DELETE /api/sales/lists/40': (_) {
            if (articles.any((a) => listEquals(a['listIds'] as List, [40]))) {
              return (409, {'error': 'list_has_articles'});
            }
            lists = [lists.last];
            return (200, {'ok': true});
          },
          'POST /api/sales/sections/1/articles': (body) {
            articles = [
              {'id': 5, ...body, 'activityIssue': null},
            ];
            return (201, articles.single);
          },
          'PATCH /api/sales/articles/5': (body) {
            articles = [
              {'id': 5, ...body, 'activityIssue': null},
            ];
            return (200, articles.single);
          },
        });
        Future<void> name(String name) async {
          await tester.enterText(find.widgetWithText(TextField, 'Nom'), name);
          await tester.pump();
        }

        Future<void> tap(Finder what) async {
          await tester.ensureVisible(what);
          await tester.pumpAndSettle();
          await tester.tap(what);
          await tester.pumpAndSettle();
        }

        await openShop(tester, server);
        await tap(find.widgetWithText(Tab, 'Articles'));
        expect(find.textContaining('Aucune liste'), findsOneWidget);
        expect(find.text('Ajouter un article'), findsNothing);
        await tap(find.text('Ajouter une liste'));
        await name('Bar');
        await tap(find.text('Enregistrer'));

        await tap(find.text('Ajouter un article'));
        await name('Gaufres');
        await tester.enterText(find.widgetWithText(TextField, 'Prix'), '3,5');
        await tester.pump();
        await tap(find.text('Enregistrer'));
        expect(articles.single['listIds'], [40]);

        await tap(find.byTooltip('Supprimer Bar'));
        await tap(find.widgetWithText(FilledButton, 'Supprimer'));
        expect(
          find.textContaining('Des articles ne sont que dans cette liste'),
          findsOneWidget,
        );

        await tap(find.text('Ajouter une liste'));
        await name('Souper');
        await tap(find.text('Enregistrer'));
        await tap(find.byTooltip('Modifier Gaufres'));
        await tap(find.widgetWithText(FilterChip, 'Souper'));
        await tap(find.widgetWithText(FilterChip, 'Bar'));
        await tap(find.text('Enregistrer'));
        expect(articles.single['listIds'], [41]);

        await tap(find.byTooltip('Modifier Souper'));
        await name('Souper de section');
        await tap(find.text('Enregistrer'));
        await tap(find.byTooltip('Supprimer Bar'));
        await tap(find.widgetWithText(FilledButton, 'Supprimer'));
        expect(find.text('Bar'), findsNothing);
        expect(find.text('Souper de section'), findsOneWidget);
        expect(server.bodiesOf('POST /api/sales/sections/1/lists'), [
          {'name': 'Bar', 'onSale': true},
          {'name': 'Souper', 'onSale': true},
        ]);
        expect(server.bodiesOf('PATCH /api/sales/lists/41'), [
          {'name': 'Souper de section', 'onSale': true},
        ]);
      },
    );

    testWidgets(
      'among several lists, a new article is saved once its own is chosen',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) =>
              (200, shop(lists: const [bar, souper])),
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        await tester.enterText(find.widgetWithText(TextField, 'Nom'), 'Soupe');
        await tester.enterText(find.widgetWithText(TextField, 'Prix'), '4');
        await tester.pump();
        final save = find.widgetWithText(FilledButton, 'Enregistrer');
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        await tester.tap(find.widgetWithText(FilterChip, 'Souper'));
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
      },
    );

    testWidgets(
      'an animateur gives a second list an article of the same name at another price: each list sells its own, and the results tell them apart',
      (tester) async {
        var articles = [calendar, soup];
        var sales = <Map<String, dynamic>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(lists: const [bar, souper], articles: articles, sales: sales),
          ),
          'POST /api/sales/sections/1/articles': (body) {
            articles = [
              calendar,
              {...calendar, 'id': 9, ...body},
              soup,
            ];
            return (201, articles[1]);
          },
          'POST /api/sales/sections/1/sales': (_) {
            sales = [
              sale(12, [(articles[0], 1), (articles[1], 2)]),
            ];
            return (201, sales.single);
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Nom'),
          'Calendrier',
        );
        await tester.enterText(find.widgetWithText(TextField, 'Prix'), '12');
        await tester.tap(find.widgetWithText(FilterChip, 'Souper'));
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        final sent = server
            .bodiesOf('POST /api/sales/sections/1/articles')
            .single;
        expect(
          [sent['name'], sent['price'], sent['listIds']],
          [
            'Calendrier',
            1200,
            [41],
          ],
        );

        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.text(euros(1000)), findsOneWidget);
        await tester.tap(find.byTooltip('Un de plus : Calendrier'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Souper'));
        await tester.pumpAndSettle();
        expect(find.text(euros(1200)), findsOneWidget);
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.byTooltip('Un de plus : Calendrier'));
          await tester.pump();
        }
        expect(find.widgetWithText(ChoiceChip, 'Bar · 1'), findsOneWidget);
        await tester.tap(find.text('Encaisser ${euros(3400)}'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/sales/sections/1/sales').single['lines'],
          [
            {'articleId': 5, 'quantity': 1},
            {'articleId': 9, 'quantity': 2},
          ],
        );
        await tester.tap(
          find.byTooltip('Fermer : la vente attend son paiement'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        expect(find.text('1 × ${euros(1000)}'), findsOneWidget);
        expect(find.text('2 × ${euros(1200)}'), findsOneWidget);
      },
    );

    testWidgets(
      'an article put in a second list is offered in both, counted once in the sale, and still in the one left on sale when the other is withdrawn',
      (tester) async {
        var lists = [bar, souper];
        var articles = [calendar, soup];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) =>
              (200, shop(lists: lists, articles: articles)),
          'PATCH /api/sales/articles/5': (body) {
            articles = [
              {...calendar, ...body},
              soup,
            ];
            return (200, articles.first);
          },
          'PATCH /api/sales/lists/40': (body) {
            lists = [
              {'id': 40, ...body},
              souper,
            ];
            return (200, lists.first);
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Modifier Calendrier'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilterChip, 'Souper'));
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('PATCH /api/sales/articles/5').single['listIds'],
          [40, 41],
        );
        expect(find.text('Calendrier'), findsNWidgets(2));
        await tester.tap(find.byTooltip('Supprimer Calendrier').first);
        await tester.pumpAndSettle();
        expect(find.textContaining('aucune de ses 2 listes'), findsOneWidget);
        await tester.tap(find.text('Annuler'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Un de plus : Calendrier'));
        await tester.pump();
        await tester.tap(find.widgetWithText(ChoiceChip, 'Souper · 1'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Un de plus : Calendrier'));
        await tester.pump();
        expect(find.text('Encaisser ${euros(2000)}'), findsOneWidget);

        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Retirer de la vente : Bar'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('Calendrier'), findsOneWidget);
        expect(find.text('Soupe'), findsOneWidget);
      },
    );
  });

  group('articles', () {
    testWidgets(
      'an animateur adds an article with its price, edits it and deletes it',
      (tester) async {
        var articles = <Map<String, Object?>>[];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(articles: articles)),
          'POST /api/sales/sections/1/articles': (body) {
            articles = [
              {'id': 5, ...body, 'activityIssue': null},
            ];
            return (201, articles.single);
          },
          'PATCH /api/sales/articles/5': (body) {
            articles = [
              {'id': 5, ...body, 'activityIssue': null},
            ];
            return (200, articles.single);
          },
          'DELETE /api/sales/articles/5': (_) {
            articles = [];
            return (200, {'ok': true});
          },
        });
        await openShop(tester, server);
        expect(
          find.textContaining('Aucun article pour l’instant : ajoute'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Nom'),
          ' Gaufres ',
        );
        await tester.enterText(find.widgetWithText(TextField, 'Prix'), '3,5');
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/sections/1/articles'), [
          {
            'listIds': [40],
            'name': 'Gaufres',
            'price': 350,
            'activityId': null,
            'categoryId': null,
            'onSale': true,
          },
        ]);
        expect(
          find.text('${euros(350)} · Sans activité · Autre'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Modifier Gaufres'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Les ventes déjà faites gardent le nom, le prix, l’activité et la catégorie d’alors.',
          ),
          findsOneWidget,
        );
        await tester.enterText(find.widgetWithText(TextField, 'Prix'), '4');
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('PATCH /api/sales/articles/5'), [
          {
            'listIds': [40],
            'name': 'Gaufres',
            'price': 400,
            'activityId': null,
            'categoryId': null,
            'onSale': true,
          },
        ]);

        await tester.tap(find.byTooltip('Supprimer Gaufres'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('DELETE /api/sales/articles/5'), hasLength(1));
        expect(find.text('Aucun article dans cette liste.'), findsOneWidget);
      },
    );

    testWidgets(
      'an article withdrawn from sale stays among the articles, and is no longer offered in « Vendre » until it is on sale again',
      (tester) async {
        var articles = <Map<String, Object?>>[calendar];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(articles: articles)),
          'PATCH /api/sales/articles/5': (body) {
            articles = [
              {...calendar, ...body},
            ];
            return (200, articles.single);
          },
        });
        Future<void> switchSale() async {
          await tester.tap(find.widgetWithText(Tab, 'Articles'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Modifier Calendrier'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('En vente'));
          await tester.pump();
          await tester.tap(find.text('Enregistrer'));
          await tester.pumpAndSettle();
        }

        await openShop(tester, server);
        await tester.tap(find.byTooltip('Un de plus : Calendrier'));
        await tester.pump();
        await switchSale();
        expect(find.text('Calendrier'), findsOneWidget);
        expect(find.text('Pas en vente'), findsOneWidget);
        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.text('Calendrier'), findsNothing);
        expect(find.textContaining('Encaisser'), findsNothing);
        expect(
          find.textContaining('Aucun article en vente pour l’instant'),
          findsOneWidget,
        );

        await switchSale();
        expect(find.text('Pas en vente'), findsNothing);
        await tester.tap(find.widgetWithText(Tab, 'Vendre'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Un de plus : Calendrier'), findsOneWidget);
        expect(
          [
            for (final body in server.bodiesOf('PATCH /api/sales/articles/5'))
              body['onSale'],
          ],
          [false, true],
        );
      },
    );

    testWidgets(
      'an animateur withdraws an article from sale by its eye, which is then barred, and puts it back: it is offered in « Vendre » only meanwhile on sale',
      (tester) async {
        var articles = <Map<String, Object?>>[calendar, waffles];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(articles: articles)),
          'POST /api/sales/articles/5/on-sale': (body) {
            articles = [
              {...calendar, ...body},
              waffles,
            ];
            return (200, articles.first);
          },
        });
        Future<void> tapIn(String tab, String tooltip) async {
          await tester.tap(find.widgetWithText(Tab, tab));
          await tester.pumpAndSettle();
          if (tab == 'Vendre') return;
          await tester.tap(find.byTooltip(tooltip));
          await tester.pumpAndSettle();
        }

        Finder eyeOf(String tooltip) => find.descendant(
          of: find.byTooltip(tooltip),
          matching: find.byType(AppIcon),
        );

        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<AppIcon>(eyeOf('Retirer de la vente : Calendrier'))
              .icon,
          AppIcons.eye,
        );
        expect(
          tester.widget<AppIcon>(eyeOf('Retirer de la vente : Bar')).icon,
          AppIcons.eye,
        );
        await tapIn('Articles', 'Retirer de la vente : Calendrier');
        expect(
          tester.widget<AppIcon>(eyeOf('Mettre en vente : Calendrier')).icon,
          AppIcons.eyeSlash,
        );
        expect(find.text('Pas en vente'), findsOneWidget);
        expect(find.byTooltip('Retirer de la vente : Gaufres'), findsOneWidget);
        await tapIn('Vendre', '');
        expect(find.text('Calendrier'), findsNothing);
        expect(find.text('Gaufres'), findsOneWidget);

        await tapIn('Articles', 'Mettre en vente : Calendrier');
        expect(find.text('Pas en vente'), findsNothing);
        await tapIn('Vendre', '');
        expect(find.text('Calendrier'), findsOneWidget);
        expect(server.bodiesOf('POST /api/sales/articles/5/on-sale'), [
          {'onSale': false},
          {'onSale': true},
        ]);
      },
    );

    testWidgets(
      'an animateur imports an image for an article, in colour and shrunk: it is beside the article in « Articles » and « Vendre », without a connection too, until they take it away',
      (tester) async {
        var articles = <Map<String, Object?>>[calendar];
        late Uint8List stored;
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(articles: articles)),
          'GET /api/sales/images/9': (_) => (200, stored),
          'PATCH /api/sales/articles/5': (body) {
            final image = body['image'] as String?;
            if (image != null) stored = base64Decode(image);
            articles = [
              {...calendar, 'imageId': image == null ? null : 9},
            ];
            return (200, articles.single);
          },
        });
        final store = MemoryStore();
        Future<void> open() => pumpApp(
          tester,
          server,
          user: raksha,
          store: store,
          files: FakeFilePick([
            Uint8List.fromList('not an image'.codeUnits),
            img.encodePng(photo(1200, 900)),
          ]),
          location: '/sales/sections/1',
        );
        Future<void> edit() async {
          await tester.tap(find.widgetWithText(Tab, 'Articles'));
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Modifier Calendrier'));
          await tester.pumpAndSettle();
        }

        await open();
        await edit();
        await tester.tap(find.text('Importer une image'));
        await tester.pumpAndSettle();
        expect(
          find.text('Ce fichier n’est pas une image lisible.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Importer une image'));
        await tester.pumpAndSettle();
        expect(find.textContaining('lisible'), findsNothing);
        expect(find.text('Changer l’image'), findsOneWidget);
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        final shrunk = img.decodeJpg(stored)!;
        expect((shrunk.width, shrunk.height), (512, 384));
        final red = shrunk.getPixel(100, 100);
        expect(red.r - red.b, greaterThan(100));
        expect(imagesShown(tester), [stored]);

        server.offline = true;
        await tester.pumpWidget(const SizedBox());
        await open();
        expect(imagesShown(tester), [stored]);

        server.offline = false;
        await tester.pump(const Duration(seconds: 15));
        await tester.pumpAndSettle();
        await edit();
        await tester.tap(find.text('Retirer l’image'));
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        final sent = server.bodiesOf('PATCH /api/sales/articles/5').last;
        expect((sent.containsKey('image'), sent['image']), (true, null));
        expect(imagesShown(tester), isEmpty);
      },
    );

    testWidgets(
      'without a linked Drive, no image is imported, and the animateur is told why',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(driveLinked: false)),
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ajouter un article'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Les images vont dans le Google Drive de l’unité',
          ),
          findsOneWidget,
        );
        await tester.tap(find.text('Importer une image'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('Changer l’image'), findsNothing);
      },
    );

    testWidgets(
      'an article whose activity is closed is to edit, until an animateur gives it another of the current year',
      (tester) async {
        var articles = <Map<String, Object?>>[
          {
            ...calendar,
            'activityId': 30,
            'categoryId': 20,
            'activityIssue': 'closed',
          },
        ];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              articles: articles,
              activities: [
                {
                  'id': 30,
                  'yearId': 1,
                  'name': 'Vente de calendriers',
                  'closed': true,
                },
                {
                  'id': 34,
                  'yearId': 1,
                  'name': 'Vente de gaufres',
                  'closed': false,
                },
                {'id': 31, 'yearId': 2, 'name': 'Camp', 'closed': false},
              ],
              categories: [
                {'id': 20, 'kind': 'income', 'name': 'Ventes'},
              ],
            ),
          ),
          'PATCH /api/sales/articles/5': (body) {
            articles = [
              {'id': 5, ...body, 'activityIssue': null},
            ];
            return (200, articles.single);
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        expect(
          find.text('${euros(1000)} · Vente de calendriers · Ventes'),
          findsOneWidget,
        );
        expect(
          find.text(
            'À éditer : son activité, « Vente de calendriers », est clôturée',
          ),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Modifier Calendrier'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'À éditer : son activité, « Vente de calendriers », est clôturée.',
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Aucune'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Aucune'));
        await tester.pumpAndSettle();
        expect(find.text('Camp'), findsNothing);
        await tester.tap(find.text('Vente de gaufres').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('PATCH /api/sales/articles/5'), [
          {
            'listIds': [40],
            'name': 'Calendrier',
            'price': 1000,
            'activityId': 34,
            'categoryId': 20,
            'onSale': true,
          },
        ]);
        expect(
          find.text('${euros(1000)} · Vente de gaufres · Ventes'),
          findsOneWidget,
        );
        expect(find.textContaining('À éditer'), findsNothing);
      },
    );

    testWidgets(
      'an animateur moves the articles to edit, those of a year gone, into an activity of the current one at once',
      (tester) async {
        Map<String, Object?> of(
          Map<String, Object?> article,
          int? activityId,
          String? issue,
        ) => {...article, 'activityId': activityId, 'activityIssue': issue};
        const candles = <String, Object?>{
          'id': 7,
          'listIds': [40],
          'name': 'Bougies',
          'price': 500,
          'activityId': null,
          'categoryId': null,
          'onSale': true,
          'imageId': null,
          'activityIssue': null,
        };
        var articles = [
          of(calendar, 30, 'other_year'),
          of(waffles, 30, 'other_year'),
          candles,
        ];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            {
              ...shop(
                articles: articles,
                activities: [
                  {'id': 30, 'yearId': 1, 'name': 'Ventes', 'closed': false},
                  {
                    'id': 35,
                    'yearId': 2,
                    'name': 'Ventes de l’année',
                    'closed': false,
                  },
                ],
              ),
              'years': [
                {'id': 2, 'startYear': current + 1, 'current': true},
                {'id': 1, 'startYear': current, 'current': false},
              ],
            },
          ),
          'POST /api/sales/sections/1/articles/activity': (body) {
            articles = [of(calendar, 35, null), of(waffles, 35, null), candles];
            return (200, {'articles': articles});
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'À éditer : son activité, « Ventes », est de ${scoutYearLabel(current)}, pas de l’année en cours',
          ),
          findsNWidgets(2),
        );

        await tester.scrollUntilVisible(
          find.text('Changer l’activité d’articles'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Changer l’activité d’articles'));
        await tester.pumpAndSettle();
        final save = find.widgetWithText(FilledButton, 'Changer 2 articles');
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        expect(
          find.text('${euros(500)} · Bar · Sans activité'),
          findsOneWidget,
        );
        await tester.tap(find.text('Bougies').last);
        await tester.pump();
        expect(find.text('Changer 3 articles'), findsOneWidget);
        await tester.tap(find.text('Bougies').last);
        await tester.pump();
        await tester.tap(find.byType(DropdownButtonFormField<int>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ventes de l’année').last);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(
          server.bodiesOf('POST /api/sales/sections/1/articles/activity'),
          [
            {
              'articleIds': [5, 6],
              'activityId': 35,
            },
          ],
        );
        expect(find.textContaining('À éditer'), findsNothing);
        expect(
          find.text('${euros(1000)} · Ventes de l’année · Autre'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'the unit staff, who do not sell there, read the articles and the results without the « Vendre » tab',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (200, shop(canSell: false)),
        });
        await openShop(tester, server);
        expect(find.widgetWithText(Tab, 'Vendre'), findsNothing);
        await tester.tap(find.widgetWithText(Tab, 'Articles'));
        await tester.pumpAndSettle();
        expect(find.text('Calendrier'), findsOneWidget);
        expect(find.byTooltip('Modifier Calendrier'), findsNothing);
        expect(find.text('Ajouter un article'), findsNothing);
      },
    );
  });

  group('results', () {
    final lastYear = isoDate(DateTime(current, 3, 1));

    testWidgets(
      'the sales paid in a scout year add up, by article, those to validate apart',
      (tester) async {
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              sales: [
                sale(14, [(calendar, 1)], paid: false),
                sale(13, [(calendar, 2), (waffles, 1)], cash: true),
                sale(12, [(calendar, 3)], entryId: 40),
                sale(11, [(waffles, 4)], date: lastYear, entryId: 41),
              ],
            ),
          ),
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        expect(find.text(euros(5350)), findsOneWidget);
        expect(
          find.text(
            '2 ventes en ${scoutYearLabel(current)}, dont ${euros(2350)} en espèces',
          ),
          findsOneWidget,
        );
        expect(find.text('5 × ${euros(1000)}'), findsOneWidget);
        expect(find.text('1 × ${euros(350)}'), findsOneWidget);
        expect(
          find.text(
            '${euros(2350)} à valider, pas encore dans la comptabilité',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'Un comptable de la section en fait des recettes de sa comptabilité.',
          ),
          findsOneWidget,
        );
        expect(find.byType(Checkbox), findsNothing);
        expect(find.text('Validées'), findsOneWidget);

        await tester.tap(find.text(scoutYearLabel(current + 1)));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Aucune vente payée ou à crédit en ${scoutYearLabel(current + 1)}.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a treasurer makes the sales checked incomes of an activity of the year, in a category, its closed activities not offered',
      (tester) async {
        var sales = [
          sale(13, [(calendar, 2)]),
          sale(12, [(waffles, 1)], cash: true),
        ];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              canValidate: true,
              sales: sales,
              activities: [
                {
                  'id': 30,
                  'yearId': 1,
                  'name': 'Vente de calendriers',
                  'closed': false,
                },
                {'id': 31, 'yearId': 2, 'name': 'Camp', 'closed': false},
                {'id': 32, 'yearId': 1, 'name': 'Souper', 'closed': true},
              ],
              categories: [
                {'id': 20, 'kind': 'income', 'name': 'Ventes'},
              ],
            ),
          ),
          'POST /api/sales/sections/1/validate': (_) {
            sales = [
              sale(13, [(calendar, 2)], entryId: 50),
              sales.last,
            ];
            return (200, {'sales': []});
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Valider 2 ventes · ${euros(2350)}'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.byType(Checkbox).last);
        await tester.pump();
        await tester.tap(find.text('Valider 1 vente · ${euros(2000)}'));
        await tester.pumpAndSettle();
        expect(find.text('2 × Calendrier · ${euros(2000)}'), findsOneWidget);
        expect(find.text('Vente de calendriers'), findsOneWidget);
        expect(find.text('Camp'), findsNothing);
        await tester.tap(find.text('Vente de calendriers'));
        await tester.pumpAndSettle();
        expect(find.text('Souper'), findsNothing);
        await tester.tap(find.text('Vente de calendriers').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Autre'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ventes').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/sections/1/validate'), [
          {
            'lines': [
              {'id': 130, 'activityId': 30, 'categoryId': 20},
            ],
          },
        ]);
        expect(find.text('Validées'), findsOneWidget);
        expect(find.textContaining('Dans la comptabilité'), findsOneWidget);
        expect(find.text('Valider 1 vente · ${euros(350)}'), findsOneWidget);
      },
    );

    testWidgets(
      'a treasurer validates a sale on credit, told which member owes what',
      (tester) async {
        final calendars = {...calendar, 'activityId': 30};
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              canValidate: true,
              sales: [
                sale(12, [(calendars, 2)], debtor: 'Kaa Python'),
              ],
              activities: [
                {
                  'id': 30,
                  'yearId': 1,
                  'name': 'Vente de calendriers',
                  'closed': false,
                },
              ],
            ),
          ),
          'POST /api/sales/sections/1/validate': (_) => (200, {'sales': []}),
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        final validate = find.text('Valider 1 vente · ${euros(2000)}');
        await tester.scrollUntilVisible(
          validate,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(validate);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Vente 12 : Kaa Python doit ${euros(2000)}, jusqu’à ce que son paiement soit noté dans la Compta.',
          ),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/sections/1/validate'), [
          {
            'lines': [
              {'id': 120, 'activityId': 30, 'categoryId': null},
            ],
          },
        ]);
      },
    );

    testWidgets(
      'a treasurer validates each article of the sales into its activity and its category, or others chosen',
      (tester) async {
        final calendars = {...calendar, 'activityId': 30, 'categoryId': 20};
        final gaufres = {...waffles, 'activityId': 34};
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              canValidate: true,
              sales: [
                sale(13, [(calendars, 2), (gaufres, 1)]),
                sale(12, [(calendars, 1)], cash: true),
              ],
              activities: [
                {
                  'id': 30,
                  'yearId': 1,
                  'name': 'Vente de calendriers',
                  'closed': false,
                },
                {
                  'id': 34,
                  'yearId': 1,
                  'name': 'Vente de gaufres',
                  'closed': false,
                },
              ],
              categories: [
                {'id': 21, 'kind': 'income', 'name': 'Dons'},
                {'id': 20, 'kind': 'income', 'name': 'Ventes'},
              ],
            ),
          ),
          'POST /api/sales/sections/1/validate': (_) => (200, {'sales': []}),
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        final validate = find.text('Valider 2 ventes · ${euros(3350)}');
        await tester.scrollUntilVisible(
          validate,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(validate);
        await tester.pumpAndSettle();
        expect(find.text('3 × Calendrier · ${euros(3000)}'), findsOneWidget);
        expect(find.text('1 × Gaufres · ${euros(350)}'), findsOneWidget);
        expect(find.text('Vente de calendriers'), findsOneWidget);
        expect(find.text('Vente de gaufres'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Ventes'),
          ),
          findsOneWidget,
        );

        await tester.ensureVisible(find.text('Autre'));
        await tester.tap(find.text('Autre'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Dons').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Valider'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/sections/1/validate'), [
          {
            'lines': [
              {'id': 130, 'activityId': 30, 'categoryId': 20},
              {'id': 120, 'activityId': 30, 'categoryId': 20},
              {'id': 131, 'activityId': 34, 'categoryId': 21},
            ],
          },
        ]);
      },
    );

    testWidgets(
      'a treasurer adds the activity the sales are for while validating them, which each article without one then goes into',
      (tester) async {
        var sales = [
          sale(13, [(calendar, 2)]),
          sale(12, [(waffles, 1)], cash: true),
        ];
        final server = FakeServer({
          'GET /api/me': (_) => (200, {'user': raksha}),
          'GET /api/sales/sections/1': (_) => (
            200,
            shop(
              canValidate: true,
              sales: sales,
              activities: [
                {'id': 31, 'yearId': 2, 'name': 'Camp', 'closed': false},
              ],
              categories: [
                {'id': 20, 'kind': 'income', 'name': 'Ventes'},
              ],
            ),
          ),
          'POST /api/compta/sections/1/activities': (body) => (
            201,
            {
              'id': 33,
              ...body,
              'common': false,
              'sectionIds': [1],
            },
          ),
          'POST /api/sales/sections/1/validate': (_) {
            sales = [
              sale(13, [(calendar, 2)], entryId: 50),
              sale(12, [(waffles, 1)], cash: true, entryId: 51),
            ];
            return (200, {'sales': []});
          },
        });
        await openShop(tester, server);
        await tester.tap(find.widgetWithText(Tab, 'Ventes'));
        await tester.pumpAndSettle();
        final validate = find.text('Valider 2 ventes · ${euros(2350)}');
        await tester.scrollUntilVisible(
          validate,
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(validate);
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Meute n’a encore aucune activité ouverte en ${scoutYearLabel(current)} : chaque recette est celle d’une activité.',
          ),
          findsOneWidget,
        );
        final save = find.widgetWithText(FilledButton, 'Valider');
        expect(tester.widget<FilledButton>(save).onPressed, isNull);

        await tester.ensureVisible(find.text('Nouvelle activité'));
        await tester.tap(find.text('Nouvelle activité'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Nom'),
          'Vente de calendriers',
        );
        await tester.pump();
        await tester.tap(find.text('Enregistrer'));
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/compta/sections/1/activities'), [
          {'yearId': 1, 'name': 'Vente de calendriers'},
        ]);
        expect(find.text('Vente de calendriers'), findsNWidgets(2));

        await tester.tap(find.text('Autre').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ventes').last);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(server.bodiesOf('POST /api/sales/sections/1/validate'), [
          {
            'lines': [
              {'id': 130, 'activityId': 33, 'categoryId': 20},
              {'id': 120, 'activityId': 33, 'categoryId': null},
            ],
          },
        ]);
        expect(find.text('À valider'), findsNothing);
      },
    );
  });
}
