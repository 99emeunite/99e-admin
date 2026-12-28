import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Route;

import 'bank_statement_test.dart' show movement, workbook;
import 'books_test.dart' show accounts, baloo, books, entry, openTab, page;
import 'compta_test.dart' show hathi;
import 'support.dart';

const pageOf7 = '/compta/sections/1/years/1/bank-accounts/7';
const linesRoute = 'GET /api/compta/bank-accounts/7/years/1/lines';
const importRoute = 'POST /api/compta/bank-accounts/7/lines';
const matchesRoute = 'POST /api/compta/bank-accounts/7/matches';
const entriesRoute = 'POST /api/compta/sections/1/entries';
const transfersRoute = 'POST /api/compta/sections/1/transfers';

Map<String, dynamic> operation(
  int id,
  int amount,
  String date,
  String description, {
  String? counterpartyName,
  bool outstanding = false,
}) => {
  'entryId': id,
  'transferId': null,
  'amount': amount,
  'date': date,
  'outstanding': outstanding,
  'description': description,
  'counterpartyName': counterpartyName,
  'activity': 'Camp',
  'fromAccountId': null,
  'toAccountId': null,
};

Map<String, dynamic> line(
  int id,
  String date,
  int amount, {
  String label = 'Paiement Bancontact',
  String? name,
  String? iban,
  String? communication,
  bool ignored = false,
  List<Map<String, dynamic>> operations = const [],
  List<Map<String, dynamic>> suggested = const [],
}) => {
  'id': id,
  'date': date,
  'amount': amount,
  'label': label,
  'counterpartyName': name,
  'counterpartyIban': iban,
  'communication': communication,
  'ignored': ignored,
  'operations': operations,
  'suggested': suggested,
};

final food = operation(20, -7132, '2026-10-03', 'Courses');
final bus = operation(21, -4000, '2026-10-04', 'Bus');
final dues = operation(
  22,
  13500,
  '2026-09-20',
  'Cotisation',
  counterpartyName: 'Mowgli Jungle',
  outstanding: true,
);

FakeServer statements(
  List<Map<String, dynamic>> Function() lines, {
  List<Map<String, dynamic>> operations = const [],
  Map<String, Route> more = const {},
}) => books(
  canWrite: true,
  entries: () => [entry(21, 'expense', '2026-10-04', 4000, 'Bus')],
  bankAccounts: accounts,
  more: {
    linesRoute: (_) => (
      200,
      {'account': accounts.first, 'lines': lines(), 'operations': operations},
    ),
    matchesRoute: (_) => (200, {'ok': true}),
    ...more,
  },
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a treasurer opens an account’s statements from the bank tab and imports Argenta’s file: every movement is sent as the bank wrote it, and they are told how many are new',
    (tester) async {
      var lines = <Map<String, dynamic>>[];
      final server = statements(
        () => lines,
        more: {
          importRoute: (_) {
            lines = [line(1, '2026-10-05', -7132)];
            return (201, {'added': 1, 'known': 2});
          },
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: '/compta/sections/1/years/1',
        files: FakeFilePick([
          workbook([
            movement(
              'B6H13XX1',
              46300,
              -71.31999999999999,
              'Paiement Bancontact',
              communication: 'LIDL|.|NAMUR',
            ),
            movement(
              'B6H14XX2',
              46301,
              135,
              'Virement en votre faveur',
              iban: 'BE71 0961 2345 6769',
              name: 'Jungle',
            ),
            movement('B6H15XX3', 46247, -5, 'Frais'),
          ]),
        ]),
      );
      await tap(tester, find.text('Banque'));
      await tap(tester, find.text('Extraits de compte').first);
      expect(find.textContaining('Aucun extrait importé'), findsOneWidget);
      await tap(tester, find.text('Importer un extrait'));
      expect(server.bodiesOf(importRoute), [
        {
          'iban': 'BE68539007547034',
          'lines': [
            {
              'reference': 'B6H13XX1',
              'date': '2026-10-05',
              'amount': -7132,
              'label': 'Paiement Bancontact',
              'counterpartyName': null,
              'counterpartyIban': null,
              'communication': 'LIDL · NAMUR',
            },
            {
              'reference': 'B6H14XX2',
              'date': '2026-10-06',
              'amount': 13500,
              'label': 'Virement en votre faveur',
              'counterpartyName': 'Jungle',
              'counterpartyIban': 'BE71096123456769',
              'communication': null,
            },
            {
              'reference': 'B6H15XX3',
              'date': '2026-08-13',
              'amount': -500,
              'label': 'Frais',
              'counterpartyName': null,
              'counterpartyIban': null,
              'communication': null,
            },
          ],
        },
      ]);
      expect(
        find.text(
          '1 mouvement importé · 2 déjà connus · 1 d’une autre année scoute',
        ),
        findsOneWidget,
      );
      expect(find.text('À rapprocher'), findsOneWidget);
    },
  );

  testWidgets(
    'a file of another bank, or of another account, is refused in words a treasurer understands',
    (tester) async {
      final server = statements(
        () => [],
        more: {
          importRoute: (_) => (409, {'error': 'statement_other_account'}),
        },
      );
      await pumpApp(
        tester,
        server,
        user: baloo,
        location: pageOf7,
        files: FakeFilePick([
          workbook([], heads: ['Compte', 'Montant']),
          workbook([movement('B6H15XX3', 46300, -5, 'Frais')]),
        ]),
      );
      await tap(tester, find.text('Importer un extrait'));
      expect(
        find.textContaining('il y manque « Date comptable », « Référence »'),
        findsOneWidget,
      );
      expect(server.bodiesOf(importRoute), isEmpty);
      await tap(tester, find.text('Importer un extrait'));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('l’extrait d’un autre compte'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'what the app suggests for the movements is accepted all at once, and the operations no movement shows are listed apart',
    (tester) async {
      var accepted = false;
      final server = statements(
        () => [
          line(
            2,
            '2026-10-06',
            13500,
            name: 'Jungle',
            label: 'Virement en votre faveur',
            operations: accepted ? [dues] : const [],
            suggested: accepted ? const [] : [dues],
          ),
          line(
            1,
            '2026-10-03',
            -7132,
            operations: accepted ? [food] : const [],
            suggested: accepted ? const [] : [food],
          ),
        ],
        operations: [bus],
        more: {
          matchesRoute: (_) {
            accepted = true;
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, server, user: baloo, location: pageOf7);
      expect(
        find.text('2 mouvements du 03/10/2026 au 06/10/2026 · 2 à rapprocher'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Proposé : Cotisation\n20/09/2026 · Mowgli Jungle · Camp · non payée',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Dans la comptabilité, pas sur les extraits'),
        findsOneWidget,
      );
      expect(find.text('Bus'), findsOneWidget);
      await tap(tester, find.text('Accepter les 2 propositions'));
      expect(server.bodiesOf(matchesRoute), [
        {
          'matches': [
            {
              'lineId': 2,
              'entryIds': [22],
              'transferIds': <int>[],
              'ignored': false,
            },
            {
              'lineId': 1,
              'entryIds': [20],
              'transferIds': <int>[],
              'ignored': false,
            },
          ],
        },
      ]);
      expect(find.textContaining('tout est rapproché'), findsOneWidget);
      expect(find.text('À rapprocher'), findsNothing);
      expect(find.text('Rapprochés'), findsOneWidget);
    },
  );

  testWidgets(
    'a treasurer ticks the operations one movement pays, and enters as an expense what they leave of it, already filled in with its day, its amount and its account',
    (tester) async {
      final server = statements(
        () => [line(1, '2026-10-05', -12000, name: 'Intendance du camp')],
        operations: [food, bus],
        more: {
          entriesRoute: (_) =>
              (201, entry(30, 'expense', '2026-10-05', 868, 'Pain')),
        },
      );
      await pumpApp(tester, server, user: baloo, location: pageOf7);
      await tap(tester, find.text('Intendance du camp'));
      expect(
        find.text('Reste à rapprocher : ${euros(-12000)}'),
        findsOneWidget,
      );
      await tap(tester, find.text('Courses'));
      await tap(tester, find.text('Bus').last);
      expect(find.text('Reste à rapprocher : ${euros(-868)}'), findsOneWidget);
      await tap(tester, find.text('Nouvelle dépense'));
      expect(find.widgetWithText(TextField, '8,68'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Intendance du camp'),
        'Pain',
      );
      await tester.pump();
      await tap(tester, find.text('Enregistrer').last);
      expect(server.bodiesOf(matchesRoute), [
        {
          'matches': [
            {
              'lineId': 1,
              'entryIds': [20, 21],
              'transferIds': <int>[],
              'ignored': false,
            },
          ],
        },
      ]);
      expect(server.bodiesOf(entriesRoute), [
        {
          'kind': 'expense',
          'date': '2026-10-05',
          'amount': 868,
          'activityId': 5,
          'categories': [
            {'categoryId': null, 'amount': 868},
          ],
          'description': 'Pain',
          'counterpartyId': null,
          'repaidOn': null,
          'bankAccountId': 7,
          'bankLineId': 1,
        },
      ]);
      expect(find.text('Mouvement bancaire'), findsNothing);
    },
  );

  testWidgets(
    'an income entered from a movement for someone who owes it is paid the day the bank received it',
    (tester) async {
      final server = books(
        canWrite: true,
        entries: () => [],
        bankAccounts: accounts,
        counterparties: [
          {
            'id': 6,
            'kind': 'income',
            'personId': 1,
            'name': 'Mowgli',
            'email': null,
            'iban': null,
          },
        ],
        more: {
          linesRoute: (_) => (
            200,
            {
              'account': accounts.first,
              'lines': [line(1, '2026-10-05', 4000, name: 'Famille Jungle')],
              'operations': <Object>[],
            },
          ),
          entriesRoute: (_) =>
              (201, entry(30, 'income', '2026-10-05', 4000, 'Camp')),
        },
      );
      await pumpApp(tester, server, user: baloo, location: pageOf7);
      await tap(tester, find.text('Famille Jungle'));
      await tap(tester, find.text('Nouvelle recette'));
      await tap(tester, find.text('Aucun débiteur'));
      await tap(tester, find.text('Mowgli'));
      await tap(tester, find.text('Enregistrer').last);
      final sent = server.bodiesOf(entriesRoute).single;
      expect(
        [
          sent['kind'],
          sent['counterpartyId'],
          sent['repaidOn'],
          sent['bankAccountId'],
          sent['bankLineId'],
        ],
        ['income', 6, '2026-10-05', 7, 1],
      );
    },
  );

  testWidgets(
    'money that goes to another of the section’s accounts is entered as a transfer between the two',
    (tester) async {
      final server = statements(
        () => [
          line(
            1,
            '2026-10-05',
            -20000,
            name: 'Meute Fleur Rouge',
            iban: 'BE62510007547061',
            label: 'Virement',
          ),
        ],
        more: {transfersRoute: (_) => (201, <String, dynamic>{})},
      );
      await pumpApp(tester, server, user: baloo, location: pageOf7);
      await tap(tester, find.text('Meute Fleur Rouge'));
      await tap(tester, find.text('Retrait ou transfert'));
      await tap(tester, find.text('Enregistrer').last);
      expect(server.bodiesOf(transfersRoute), [
        {
          'date': '2026-10-05',
          'amount': 20000,
          'fromAccountId': 7,
          'toAccountId': 8,
          'description': null,
          'bankLineId': 1,
        },
      ]);
      expect(server.bodiesOf(matchesRoute), isEmpty);
    },
  );

  testWidgets(
    'a movement the books should not hold is left out of them, and put back',
    (tester) async {
      var ignored = false;
      final server = statements(
        () => [line(1, '2026-10-05', -500, name: 'Argenta', ignored: ignored)],
        more: {
          matchesRoute: (body) {
            final match = (body['matches'] as List).single as Map;
            ignored = match['ignored'] as bool;
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, server, user: baloo, location: pageOf7);
      await tap(tester, find.text('Argenta'));
      await tap(tester, find.text('Laisser hors de la comptabilité'));
      expect(find.text('Hors de la comptabilité'), findsOneWidget);
      await tap(tester, find.text('Argenta'));
      await tap(tester, find.text('Le remettre à rapprocher'));
      expect(find.text('À rapprocher'), findsOneWidget);
      expect(
        [
          for (final b in server.bodiesOf(matchesRoute))
            ((b['matches'] as List).single as Map)['ignored'],
        ],
        [true, false],
      );
    },
  );

  testWidgets(
    'a treasurer of the unit staff reads a section’s statements, and how far they are matched, without changing anything',
    (tester) async {
      var lines = <Map<String, dynamic>>[];
      final server = statements(
        () => lines,
        operations: [bus],
        more: {
          'GET /api/compta/sections/1/years/1/entries': (_) => (
            200,
            page(
              unitStaff: true,
              unitTreasurer: true,
              bankAccounts: accounts,
              entries: [entry(21, 'expense', '2026-10-04', 4000, 'Bus')],
            ),
          ),
        },
      );
      await openTab(tester, server, hathi, 'Banque');
      await tap(tester, find.text('Extraits de compte').first);
      expect(find.text('Aucun extrait importé en 2026-2027.'), findsOneWidget);
      lines = [
        line(3, '2026-10-06', -7132, name: 'LIDL', operations: [food]),
        line(2, '2026-10-05', 13500, name: 'Jungle', suggested: [dues]),
        line(1, '2026-10-03', -500, name: 'Argenta', suggested: [bus]),
      ];
      await tester.fling(
        find.text('Aucun extrait importé en 2026-2027.'),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('2 à rapprocher'), findsOneWidget);
      expect(find.textContaining('→ Courses'), findsOneWidget);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.textContaining('Proposé'), findsNothing);
      await tap(tester, find.text('Jungle'));
      expect(find.text('Mouvement bancaire'), findsNothing);
      await tap(tester, find.text('Bus'));
      expect(find.text('Enregistrer'), findsNothing);
    },
  );

  testWidgets(
    'whoever only reads a section’s books is not offered its statements',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [],
        bankAccounts: accounts,
      );
      await openTab(tester, server, baloo, 'Banque');
      expect(find.text('Compte courant'), findsOneWidget);
      expect(find.text('Extraits de compte'), findsNothing);
    },
  );
}
