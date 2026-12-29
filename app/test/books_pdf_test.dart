import 'dart:convert';

import 'package:admin_scouts/ui/messages.dart';
import 'package:flutter_test/flutter_test.dart';

import 'books_test.dart' show accounts, baloo, books, entry, raksha, today;
import 'compta_test.dart' show activity;
import 'pdf_text.dart';
import 'support.dart';

/// The name, the text and the pictures, by their size in pixels, of the PDF the meute's page saves
/// for 2026-2027, « Résumé » unless [detailed], [before] it is asked for.
Future<({String name, String text, int sheets, List<String> pictures})> export(
  WidgetTester tester,
  FakeServer server, {
  bool detailed = false,
  void Function()? before,
}) async {
  final files = FakeFilePick([]);
  await pumpApp(
    tester,
    server,
    user: baloo,
    files: files,
    location: '/compta/sections/1/years/1',
  );
  before?.call();
  await tester.tap(find.byTooltip('Exporter en PDF'));
  await tester.pumpAndSettle();
  // The fonts are read from the disk.
  await tester.runAsync(() async {
    await tester.tap(find.text(detailed ? 'Détaillé' : 'Résumé'));
    while (files.saved.isEmpty) {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  });
  await tester.pumpAndSettle();
  final (:name, :pdf) = files.saved.single;
  final file = latin1.decode(pdf);
  return (
    name: name,
    text: pdfText(pdf).replaceAll('\u00a0', ' '),
    // A4, laid flat.
    sheets: '/MediaBox[0 0 841.88976 595.27559]'.allMatches(file).length,
    pictures: [
      // Not the mask that says where a picture lets the page show through.
      for (final m in RegExp(
        r'/Image/Width (\d+)/Height (\d+)[^>]*/DeviceRGB',
      ).allMatches(file))
        '${m[1]} × ${m[2]}',
    ],
  );
}

void main() {
  testWidgets(
    'whoever reads a section’s books exports its year as a PDF: each activity’s figures and whether it is closed, the totals, the categories, then the operations of each activity, the earliest first',
    (tester) async {
      final (:name, :text, sheets: _, pictures: _) = await export(
        tester,
        books(
          canWrite: false,
          bankAccounts: accounts,
          activities: [
            activity(5, 1, 'Camp', [1], closedIn: [1]),
            // Closed in another section only.
            activity(6, 1, 'Fête d’unité', [1, 2], common: true, closedIn: [2]),
            activity(7, 1, 'Hike', [1]),
          ],
          entries: () => [
            entry(
              4,
              'expense',
              '2026-11-02',
              5000,
              'Location de la salle',
              activityId: 6,
            ),
            entry(
              3,
              'expense',
              '2026-10-10',
              1250,
              'Bricolage',
              creditor: raksha,
            ),
            entry(
              2,
              'expense',
              '2026-10-03',
              3000,
              'Courses du samedi',
              bankAccountId: 7,
              lines: [
                {'categoryId': 1, 'amount': 2000},
                {'categoryId': null, 'amount': 1000},
              ],
            ),
            entry(
              1,
              'income',
              '2026-09-20',
              120000,
              'Participation',
              lines: [
                {'categoryId': 3, 'amount': 120000},
              ],
            ),
          ],
        ),
      );
      expect(name, 'Compta Meute 2026-2027 - $today.pdf');
      final summary = text.substring(
        text.indexOf('Récapitulatif'),
        text.indexOf('Répartition'),
      );
      expect(
        summary,
        contains(
          'Activité État Dépenses Recettes Bénéfice '
          'Camp Clôturée 42,50 € 1 200,00 € 1 157,50 € '
          'Fête d’unité Ouverte 50,00 € 0,00 € −50,00 € '
          'Hike Ouverte 0,00 € 0,00 € 0,00 € '
          'Total 2026-2027 92,50 € 1 200,00 € 1 107,50 € '
          'Dont 12,50 € de dépenses pas encore payées ou remboursées.',
        ),
      );
      expect(
        text,
        contains(
          'Répartition par catégorie '
          'Dépenses Montant Part Autre 72,50 € 78 % Nourriture / boissons 20,00 € 22 % '
          'Recettes Montant Part Cotisations 1 200,00 € 100 %',
        ),
      );
      final details = text.substring(text.indexOf('Détail des activités'));
      expect(
        details,
        contains(
          'Date Opération Dépense Recette '
          '20/09/2026 Participation Cotisations · Reçue en espèces 1 200,00 € '
          '03/10/2026 Courses du samedi Nourriture / boissons 20,00 € · Autre 10,00 € · Payée sur Compte courant 30,00 € '
          '10/10/2026 Bricolage Autre · Avancée par Raksha · à rembourser 12,50 €',
        ),
      );
      expect(
        details,
        contains(
          'Fête d’unité Ouverte Activité commune '
          'Dépenses 50,00 € Recettes 0,00 € Bénéfice −50,00 €',
        ),
      );
      expect(details, contains('Bénéfice 0,00 € Aucune dépense ni recette.'));
    },
  );

  testWidgets(
    'the PDF opens on the section’s name beside the logo of its branch, then the year’s expenses, income and balance',
    (tester) async {
      final (name: _, :text, sheets: _, :pictures) = await export(
        tester,
        books(
          canWrite: false,
          entries: () => [
            entry(2, 'expense', '2026-10-03', 3000, 'Courses du samedi'),
            entry(1, 'income', '2026-09-20', 2000, 'Participation'),
          ],
        ),
      );
      expect(
        text,
        contains(
          'Comptabilité Meute Année scoute 2026-2027 · situation au ${frDate(DateTime.now())} '
          'Dépenses 30,00 € Recettes 20,00 € Bénéfice −10,00 € '
          'Récapitulatif des activités',
        ),
      );
      // assets/logos/louveteaux.png.
      expect(pictures, ['497 × 567']);
    },
  );

  testWidgets(
    'the PDF has on one line the incomes charged at once to members, as the activity’s page, with how many of them and how many are unpaid; the detailed one has a line for each',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [
          entry(4, 'expense', '2026-11-03', 1200, 'Farine'),
          for (final (id, name, repaidOn) in const [
            (2, 'Mowgli', null),
            (3, 'Rama', '2026-11-05'),
          ])
            {
              ...entry(
                id,
                'income',
                '2026-11-01',
                500,
                'Goûter - $name',
                repaidOn: repaidOn,
              ),
              'counterpartyId': id,
              'counterpartyName': name,
              'batchId': 12,
            },
          entry(1, 'income', '2026-10-20', 4000, 'Vente de gaufres'),
        ],
      );
      final summary = await export(tester, server);
      expect(summary.name, 'Compta Meute 2026-2027 - $today.pdf');
      expect(
        summary.text,
        contains(
          '20/10/2026 Vente de gaufres Autre · Reçue en espèces 40,00 € '
          '01/11/2026 Goûter Autre · 2 membres · 1 non payée 10,00 € '
          '03/11/2026 Farine Autre · Payée en espèces 12,00 €',
        ),
      );
      expect(summary.text, isNot(contains('Mowgli')));

      final detailed = await export(tester, server, detailed: true);
      expect(detailed.name, 'Compta Meute 2026-2027 détaillé - $today.pdf');
      expect(
        detailed.text,
        contains(
          '01/11/2026 Goûter - Rama Autre · Due par Rama · payée le 05/11/2026 en espèces 5,00 € '
          '01/11/2026 Goûter - Mowgli Autre · Due par Mowgli · non payée 5,00 € '
          '03/11/2026 Farine',
        ),
      );
      expect(detailed.text, isNot(contains('2 membres')));
    },
  );

  testWidgets(
    'a year of more operations than a page holds is exported whole, the columns named again on each page, two pages on each sheet',
    (tester) async {
      final (name: _, :text, :sheets, pictures: _) = await export(
        tester,
        books(
          canWrite: false,
          entries: () => [
            for (var i = 200; i > 0; i--)
              entry(i, 'expense', '2026-10-03', 100, 'Achat n°$i.'),
          ],
        ),
      );
      for (var i = 1; i <= 200; i++) {
        expect('Achat n°$i.'.allMatches(text), hasLength(1));
      }
      expect(
        'Date Opération Dépense Recette'.allMatches(text).length,
        greaterThan(5),
      );
      final pages = int.parse(RegExp(r'Page 1 / (\d+)').firstMatch(text)![1]!);
      expect(sheets, (pages / 2).ceil());
    },
  );

  testWidgets(
    'offline, the PDF is made of the books the device kept, dated of when the server gave them',
    (tester) async {
      final server = books(
        canWrite: false,
        entries: () => [entry(1, 'expense', '2026-10-03', 100, 'Timbres')],
      );
      final (name: _, :text, sheets: _, pictures: _) = await export(
        tester,
        server,
        before: () => server.offline = true,
      );
      expect(text, contains('situation au ${frDate(DateTime.now())}'));
      expect(text, contains('Timbres'));
    },
  );
}
