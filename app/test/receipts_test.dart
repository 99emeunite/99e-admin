import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'books_test.dart' show baloo, entry, page, today;
import 'support.dart';

/// A photo as a phone takes it, wider than what is stored.
final camera = img.encodeJpg(img.Image(width: 2048, height: 1024));

Map<String, dynamic> receipt(
  int id, {
  String? name,
  String? date,
  int? amount,
  List<Map<String, dynamic>> entries = const [],
}) => {
  'id': id,
  'sectionId': 1,
  'name': name,
  'date': date,
  'amount': amount,
  'entries': entries,
};

const receiptsPath = '/api/compta/sections/1/years/1/receipts';

/// The meute's page of 2026-2027 on its « Tickets » tab.
Future<void> pumpReceipts(
  WidgetTester tester,
  FakeServer server, {
  FakeFilePick? files,
}) async {
  await pumpApp(
    tester,
    server,
    user: baloo,
    files: files,
    location: '/compta/sections/1/years/1',
  );
  await tester.tap(find.text('Tickets'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a treasurer adds photos as receipts: each is sent as it is stored, what is not a photo is told, and they wait to be completed',
    (tester) async {
      final receipts = <Map<String, dynamic>>[];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true)),
        'GET $receiptsPath': (_) => (
          200,
          {'canWrite': true, 'driveLinked': true, 'receipts': receipts},
        ),
        'POST /api/compta/sections/1/receipts': (body) {
          receipts.insert(0, receipt(receipts.length + 1));
          return (201, receipts.first);
        },
      });
      final files = FakeFilePick(
        [],
        photoPicks: [
          [],
          [camera, Uint8List.fromList('notes'.codeUnits), camera],
        ],
      );
      await pumpReceipts(tester, server, files: files);
      expect(find.text('Aucun ticket en 2026-2027.'), findsOneWidget);

      // The picker closed without a photo: nothing is sent.
      await tester.tap(find.text('Ajouter des tickets'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/receipts'), isEmpty);

      await tester.tap(find.text('Ajouter des tickets'));
      await tester.pumpAndSettle();
      final sent = server.bodiesOf('POST /api/compta/sections/1/receipts');
      expect(sent, hasLength(2));
      for (final body in sent) {
        expect(body, {
          'file': body['file'],
          'name': null,
          'date': null,
          'amount': null,
        });
        final stored = img.decodeJpg(base64Decode(body['file'] as String))!;
        expect((stored.width, stored.height), (1024, 512));
      }
      expect(
        find.text('Un fichier n’est pas une photo lisible.'),
        findsOneWidget,
      );
      expect(find.text('Ticket sans nom'), findsNWidgets(2));
      expect(find.text('Sans date · À compléter'), findsNWidgets(2));
    },
  );

  testWidgets(
    'a treasurer completes a receipt beside its photo, an amount mistyped keeping it from being saved, and deletes another',
    (tester) async {
      var receipts = [
        receipt(2),
        receipt(1, name: 'Colruyt', date: '2026-11-03', amount: 4250),
      ];
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true)),
        'GET $receiptsPath': (_) => (
          200,
          {'canWrite': true, 'driveLinked': true, 'receipts': receipts},
        ),
        'GET /api/compta/receipts/1/file': (_) => (200, camera),
        'GET /api/compta/receipts/2/file': (_) => (200, camera),
        'PATCH /api/compta/receipts/2': (body) {
          receipts = [
            {...receipts.first, ...body},
            receipts.last,
          ];
          return (200, receipts.first);
        },
        'DELETE /api/compta/receipts/1': (_) {
          receipts = [receipts.first];
          return (200, {'ok': true});
        },
      });
      await pumpReceipts(tester, server);
      expect(find.text('03/11/2026 · À lier'), findsOneWidget);
      expect(find.text('42,50 €'), findsOneWidget);

      await tester.tap(find.text('Ticket sans nom'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Photo du ticket'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Nom'), ' Brico ');
      await tester.tap(find.text('Sans date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Montant'), '12,');
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Enregistrer'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Montant'),
        '12,05',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('PATCH /api/compta/receipts/2'), [
        {'name': 'Brico', 'date': today, 'amount': 1205},
      ]);
      expect(find.text('Brico'), findsOneWidget);
      expect(find.text('12,05 €'), findsOneWidget);
      expect(find.textContaining('À compléter'), findsNothing);

      await tester.tap(find.text('Colruyt'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Supprimer le ticket'));
      await tester.tap(find.text('Supprimer le ticket'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(find.text('Colruyt'), findsNothing);
      expect(find.text('Brico'), findsOneWidget);
    },
  );

  testWidgets(
    'a treasurer links a receipt to expenses of the year, the one of its amount first, sees what remains to link, and unlinks one',
    (tester) async {
      final entries = [
        entry(11, 'expense', '2026-11-03', 3000, 'Courses du camp'),
        entry(12, 'expense', '2026-09-20', 1250, 'Collations du hike'),
        entry(13, 'income', '2026-11-03', 4250, 'Participation'),
        entry(14, 'expense', '2026-11-02', 800, 'Corde'),
      ];
      var linked = <int>[];
      Map<String, dynamic> colruyt() => receipt(
        1,
        name: 'Colruyt',
        date: '2026-11-03',
        amount: 4250,
        entries: [
          for (final e in entries)
            if (linked.contains(e['id']))
              {
                'id': e['id'],
                'date': e['date'],
                'amount': e['amount'],
                'description': e['description'],
              },
        ],
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) => (
          200,
          page(
            canWrite: true,
            entries: [
              for (final e in entries)
                {...e, 'receipts': linked.contains(e['id']) ? 1 : 0},
            ],
          ),
        ),
        'GET $receiptsPath': (_) => (
          200,
          {
            'canWrite': true,
            'driveLinked': true,
            'receipts': [colruyt()],
          },
        ),
        'GET /api/compta/receipts/1/file': (_) => (200, camera),
        'POST /api/compta/receipts/1/entries': (body) {
          linked = [...linked, body['entryId'] as int];
          return (200, colruyt());
        },
        'DELETE /api/compta/receipts/1/entries/12': (_) {
          linked = [11];
          return (200, colruyt());
        },
      });
      await pumpReceipts(tester, server);
      await tester.tap(find.text('Colruyt'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ce ticket n’est lié à aucune dépense.'),
        findsOneWidget,
      );

      Future<void> openPicker() async {
        await tester.ensureVisible(find.text('Lier à une dépense'));
        await tester.tap(find.text('Lier à une dépense'));
        await tester.pumpAndSettle();
      }

      double top(String expense) =>
          tester.getTopLeft(find.text(expense).last).dy;

      await openPicker();
      expect(find.text('Participation'), findsNothing);
      // No expense is of 42,50 €: the closest to the receipt's date come first.
      expect(top('Courses du camp'), lessThan(top('Corde')));
      expect(top('Corde'), lessThan(top('Collations du hike')));
      await tester.tap(find.text('Courses du camp'));
      await tester.pumpAndSettle();
      expect(find.text('03/11/2026 · 30,00 €'), findsOneWidget);
      expect(find.text('Reste à lier : 12,50 €'), findsOneWidget);

      await openPicker();
      expect(find.text('Courses du camp'), findsOneWidget);
      // What remains is the hike's amount: it is offered first, however far its date.
      expect(top('Collations du hike'), lessThan(top('Corde')));
      await tester.tap(find.text('Collations du hike'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/receipts/1/entries'), [
        {'entryId': 11},
        {'entryId': 12},
      ]);
      expect(find.textContaining('Reste à lier'), findsNothing);

      await tester.tap(find.byTooltip('Délier « Collations du hike »'));
      await tester.pumpAndSettle();
      expect(find.text('Collations du hike'), findsNothing);
      expect(find.text('Reste à lier : 12,50 €'), findsOneWidget);

      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('03/11/2026 · 1 dépense'), findsOneWidget);
      await tester.tap(find.text('Opérations'));
      await tester.pumpAndSettle();
      // The tile is read as one: its description, the icon's label, its amount.
      expect(find.bySemanticsLabel(RegExp('Avec ticket')), findsOneWidget);
    },
  );

  testWidgets(
    'a treasurer enters an expense from a receipt: its name, its date and what remains of its amount are there, and the expense is linked to it',
    (tester) async {
      var entries = [
        entry(11, 'expense', '2026-11-03', 3000, 'Courses du camp'),
      ];
      Map<String, dynamic> colruyt() => receipt(
        1,
        name: 'Colruyt',
        date: '2026-11-03',
        amount: 4250,
        entries: [
          for (final e in entries)
            {
              'id': e['id'],
              'date': e['date'],
              'amount': e['amount'],
              'description': e['description'],
            },
        ],
      );
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true, entries: entries)),
        'GET $receiptsPath': (_) => (
          200,
          {
            'canWrite': true,
            'driveLinked': true,
            'receipts': [colruyt()],
          },
        ),
        'GET /api/compta/receipts/1/file': (_) => (200, camera),
        'POST /api/compta/sections/1/entries': (body) {
          final made = {'id': 12, 'sectionId': 1, 'receipts': 1, ...body}
            ..remove('receiptId');
          entries = [...entries, made];
          return (201, made);
        },
      });
      await pumpReceipts(tester, server);
      expect(find.text('03/11/2026 · 1 dépense'), findsOneWidget);
      await tester.tap(find.text('Colruyt'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Créer une dépense'));
      await tester.tap(find.text('Créer une dépense'));
      await tester.pumpAndSettle();
      expect(find.text('Nouvelle dépense'), findsOneWidget);
      expect(find.widgetWithText(TextField, '12,50'), findsOneWidget);
      await tester.tap(find.text('Enregistrer').last);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/sections/1/entries'), [
        {
          'kind': 'expense',
          'date': '2026-11-03',
          'amount': 1250,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 1250},
          ],
          'description': 'Colruyt',
          'counterpartyId': null,
          'repaidOn': null,
          'bankAccountId': null,
          'receiptId': 1,
        },
      ]);
      expect(find.text('Nouvelle dépense'), findsNothing);
      expect(find.text('03/11/2026 · 12,50 €'), findsOneWidget);
      expect(find.textContaining('Reste à lier'), findsNothing);

      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('03/11/2026 · 2 dépenses'), findsOneWidget);
    },
  );

  testWidgets(
    'an animateur reads a receipt with its photo and changes nothing; a photo gone from the Drive is told',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) => (200, page()),
        'GET $receiptsPath': (_) => (
          200,
          {
            'canWrite': false,
            'driveLinked': true,
            'receipts': [
              receipt(
                1,
                name: 'Colruyt',
                date: '2026-11-03',
                amount: 4250,
                entries: [
                  {
                    'id': 11,
                    'date': '2026-11-03',
                    'amount': 3000,
                    'description': 'Courses du camp',
                  },
                ],
              ),
              receipt(2, name: 'Brico', date: '2026-10-12', amount: 1205),
            ],
          },
        ),
        'GET /api/compta/receipts/1/file': (_) => (200, camera),
        'GET /api/compta/receipts/2/file': (_) =>
            (404, {'error': 'receipt_file_gone'}),
      });
      await pumpReceipts(tester, server);
      expect(find.text('Ajouter des tickets'), findsNothing);

      await tester.tap(find.text('Colruyt'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Photo du ticket'), findsOneWidget);
      expect(find.text('03/11/2026 · 42,50 €'), findsOneWidget);
      expect(find.text('Courses du camp'), findsOneWidget);
      expect(find.text('03/11/2026 · 30,00 €'), findsOneWidget);
      expect(find.text('Enregistrer'), findsNothing);
      expect(find.text('Supprimer le ticket'), findsNothing);
      expect(find.text('Lier à une dépense'), findsNothing);
      expect(find.byTooltip('Délier « Courses du camp »'), findsNothing);
      await tester.tap(find.byTooltip('Annuler'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Brico'));
      await tester.pumpAndSettle();
      expect(
        find.text('La photo de ce ticket n’est plus dans le Google Drive.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'while no Drive is linked, the tab says who links one and no receipt is added',
    (tester) async {
      final server = FakeServer({
        'GET /api/me': (_) => (200, {'user': baloo}),
        'GET /api/compta/sections/1/years/1/entries': (_) =>
            (200, page(canWrite: true)),
        'GET $receiptsPath': (_) => (
          200,
          {'canWrite': true, 'driveLinked': false, 'receipts': <Object>[]},
        ),
      });
      await pumpReceipts(tester, server);
      expect(
        find.textContaining('un administrateur en relie un dans le mode admin'),
        findsOneWidget,
      );
      expect(find.text('Ajouter des tickets'), findsNothing);
    },
  );
}
