import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'books_test.dart' show baloo, page, today;
import 'support.dart';

/// A photo as a phone takes it, wider than what is stored.
final camera = img.encodeJpg(img.Image(width: 2048, height: 1024));

Map<String, dynamic> receipt(
  int id, {
  String? name,
  String? date,
  int? amount,
}) => {'id': id, 'sectionId': 1, 'name': name, 'date': date, 'amount': amount};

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
      expect(find.text('03/11/2026'), findsOneWidget);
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
              receipt(1, name: 'Colruyt', date: '2026-11-03', amount: 4250),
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
      expect(find.text('Enregistrer'), findsNothing);
      expect(find.text('Supprimer le ticket'), findsNothing);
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
