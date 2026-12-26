import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_scouts/data/device_store.dart';
import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'books_test.dart' show accounts, baloo, books, entry;
import 'offline_test.dart' show comeBack;
import 'receipts_test.dart' show camera, receipt;
import 'support.dart';

final decathlon = {
  'id': 9,
  'kind': 'expense',
  'personId': null,
  'name': 'Decathlon',
  'email': null,
  'iban': null,
};

Map<String, dynamic> invoice(
  int id,
  String description, {
  String dueOn = '2026-11-04',
  String? repaidOn,
  int? bankAccountId,
  List<int> receiptIds = const [],
}) => {
  ...entry(
    id,
    'expense',
    '2026-10-05',
    12990,
    description,
    creditor: decathlon,
    repaidOn: repaidOn,
    bankAccountId: bankAccountId,
    receipts: receiptIds.length,
  ),
  'dueOn': dueOn,
  'receiptIds': receiptIds,
};

const receiptsRoute = 'POST /api/compta/sections/1/receipts';
const entriesRoute = 'POST /api/compta/sections/1/entries';
final page1 = img.encodeJpg(img.Image(width: 30, height: 40));

void main() {
  testWidgets(
    'a treasurer scans an invoice’s pages: they make one PDF, the form starts from what is read on them, and once saved the invoice is among the activity’s expenses, to pay by its due date',
    (tester) async {
      var entries = <Map<String, dynamic>>[];
      final server = books(
        canWrite: true,
        entries: () => entries,
        bankAccounts: accounts,
        counterparties: [decathlon],
        more: {
          receiptsRoute: (body) => (201, receipt(1, pdf: true)),
          entriesRoute: (body) {
            entries = [
              {
                ...invoice(20, 'Tentes', dueOn: body['dueOn'] as String),
                'receipts': 1,
                'receiptIds': [1],
              },
            ];
            return (201, entries.single);
          },
        },
      );
      final asked = <bool>[];
      var read = 0;
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1/activities/5',
        takePhotos: ({required pages}) async {
          asked.add(pages);
          return [camera, camera];
        },
        pdfPages: (_) async => [page1, page1],
        readText: (_) async => read++ == 0
            ? 'DECATHLON\nFacture du 05/10/2026\nÉchéance 04/12/2099\nÉchéance 04/11/2026'
            : 'TOTAL TVAC 129,90',
      );
      await tester.tap(find.byTooltip('Facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photographier une facture'));
      await tester.pumpAndSettle();
      expect(asked, [true]);
      // Nothing leaves the device before the treasurer has checked it.
      expect(server.bodiesOf(receiptsRoute), isEmpty);
      expect(find.text('Page 1 sur 2'), findsOneWidget);
      expect(find.text('05/10/2026'), findsOneWidget);
      expect(find.text('04/11/2026'), findsOneWidget);
      expect(find.text('Decathlon'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'DECATHLON'),
        'Tentes',
      );
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();

      final sent = server.bodiesOf(receiptsRoute).single;
      final file = base64Decode(sent.remove('file') as String);
      expect(latin1.decode(file.sublist(0, 5)), '%PDF-');
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(file)),
        hasLength(2),
      );
      expect(sent, {
        'name': 'Decathlon',
        'date': '2026-10-05',
        'amount': 12990,
        'toReview': false,
        'otherAmounts': <int>[],
      });
      expect(server.bodiesOf(entriesRoute), [
        {
          'kind': 'expense',
          'date': '2026-10-05',
          'amount': 12990,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 12990},
          ],
          'description': 'Tentes',
          'counterpartyId': 9,
          'dueOn': '2026-11-04',
          'repaidOn': null,
          'bankAccountId': 8,
          'receiptId': 1,
        },
      ]);
      expect(find.text(euros(-12990)), findsWidgets);
      expect(
        find.textContaining(
          'Facture de Decathlon · non payée, en retard, échéance le 04/11/2026',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'an invoice is not saved without a supplier and a due date; a new supplier is from outside, under the name read; refused by the server, its file is not sent twice',
    (tester) async {
      var tries = 0;
      final server = books(
        canWrite: true,
        entries: () => [],
        more: {
          'POST /api/compta/counterparties': (body) =>
              (201, {...decathlon, 'name': body['name']}),
          receiptsRoute: (_) => (201, receipt(1, pdf: true)),
          entriesRoute: (_) => tries++ == 0
              ? (409, {'error': 'activity_closed'})
              : (201, invoice(20, 'Tentes')),
        },
      );
      final pdf = Uint8List.fromList('%PDF-1.7 facture'.codeUnits);
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta',
        files: FakeFilePick(
          [],
          receiptPicks: [
            [pdf],
          ],
        ),
        pdfPages: (_) async => [page1],
        readText: (_) async => 'DECATHLON\nTOTAL TVAC 129,90',
      );
      await tester.tap(find.byTooltip('Ticket ou facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importer une facture'));
      await tester.pumpAndSettle();
      bool mayBeSaved() =>
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Enregistrer'),
              )
              .onPressed !=
          null;
      expect(mayBeSaved(), isFalse);

      await tester.ensureVisible(find.text('Choisir le fournisseur'));
      await tester.tap(find.text('Choisir le fournisseur'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nouveau fournisseur'));
      await tester.pumpAndSettle();
      expect(find.text('Membre de l’unité'), findsNothing);
      await tester.tap(find.text('Enregistrer').last);
      await tester.pumpAndSettle();
      expect(server.bodiesOf('POST /api/compta/counterparties'), [
        {
          'kind': 'expense',
          'personId': null,
          'name': 'DECATHLON',
          'email': null,
          'iban': null,
        },
      ]);
      expect(mayBeSaved(), isFalse);

      await tester.ensureVisible(find.text('Choisir l’échéance'));
      await tester.tap(find.text('Choisir l’échéance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(mayBeSaved(), isTrue);

      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('est clôturée'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(server.bodiesOf(receiptsRoute), hasLength(1));
      expect(server.bodiesOf(receiptsRoute).single['file'], base64Encode(pdf));
      expect(server.bodiesOf(entriesRoute), hasLength(2));
      expect(find.text('Nouvelle facture'), findsNothing);
    },
  );

  testWidgets(
    'one invoice is entered at a time: several PDFs, or a page that is no photo, are refused',
    (tester) async {
      final pdf = Uint8List.fromList('%PDF-1.7 facture'.codeUnits);
      final server = books(canWrite: true, entries: () => []);
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
        files: FakeFilePick(
          [],
          receiptPicks: [
            [pdf, pdf],
            [camera, Uint8List.fromList('notes'.codeUnits)],
          ],
        ),
        pdfPages: (_) async => [page1],
      );
      await tester.tap(find.byTooltip('Ticket ou facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importer une facture'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Une facture à la fois : choisissez un seul PDF, ou les photos de ses pages.',
        ),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ticket ou facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importer une facture'));
      await tester.pumpAndSettle();
      expect(
        find.text('Une page n’est pas une photo lisible.'),
        findsOneWidget,
      );
      expect(find.text('Enregistrer'), findsNothing);
    },
  );

  testWidgets(
    'the section’s page lists its invoices still to pay, the first due first; a treasurer opens one, sees its pages and records its payment',
    (tester) async {
      final server = books(
        canWrite: true,
        bankAccounts: accounts,
        counterparties: [decathlon],
        entries: () => [
          invoice(20, 'Tentes', dueOn: '2099-01-15', receiptIds: [1]),
          invoice(21, 'Gourdes', dueOn: '2098-12-31'),
          invoice(22, 'Cordes', repaidOn: '2026-10-20', bankAccountId: 7),
        ],
        more: {
          'GET /api/compta/receipts/1/file': (_) => (200, page1),
          'PATCH /api/compta/entries/20': (_) => (200, invoice(20, 'Tentes')),
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
      );
      await tester.binding.setSurfaceSize(const Size(400, 1200));
      await tester.pumpAndSettle();
      expect(find.text('Factures non payées'), findsOneWidget);
      expect(find.text('Cordes'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Gourdes')).dy,
        lessThan(tester.getTopLeft(find.text('Tentes')).dy),
      );
      expect(
        find.textContaining(
          'Facture de Decathlon · non payée, échéance le 15/01/2099',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Tentes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Voir la facture'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Photo de la facture'), findsOneWidget);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Pas encore payée'));
      await tester.tap(find.text('Pas encore payée'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Payée le 05/10/2026'), findsOneWidget);
      expect(find.text('Payée depuis'), findsOneWidget);
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      final sent = server.bodiesOf('PATCH /api/compta/entries/20').single;
      expect([sent['dueOn'], sent['repaidOn']], ['2099-01-15', '2026-10-05']);
    },
  );

  testWidgets(
    'without a connection, an invoice waits on the device with its pages, listed among those to pay, and the server receives both once it answers',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        counterparties: [decathlon],
        more: {
          receiptsRoute: (_) => (201, receipt(31)),
          entriesRoute: (_) =>
              (201, invoice(20, 'DECATHLON', receiptIds: [31])),
        },
      );
      final state = await pumpApp(
        tester,
        server,
        user: baloo,
        store: MemoryStore(),
        location: '/compta/sections/1/years/1',
        takePhotos: ({required pages}) async => [camera],
        readText: (_) async =>
            'DECATHLON\nFacture du 05/10/2026\nÉchéance 04/11/2026\nTOTAL TVAC 129,90',
      );
      server.offline = true;
      await tester.tap(find.byTooltip('Ticket ou facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Photographier une facture'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.text('Factures non payées'), findsOneWidget);
      expect(find.textContaining('En attente d’envoi'), findsOneWidget);
      expect(state.waiting, hasLength(2));

      await comeBack(tester, server);
      expect(state.waiting, isEmpty);
      final sent = server.bodiesOf(entriesRoute).last;
      expect([sent['receiptId'], sent['dueOn']], [31, '2026-11-04']);
      // A single page stays a photo, large enough for its small print.
      final stored = img.decodeJpg(
        base64Decode(server.bodiesOf(receiptsRoute).last['file'] as String),
      )!;
      expect(stored.width, 1754);
    },
  );
}
