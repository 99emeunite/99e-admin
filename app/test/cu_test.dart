import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' hide Route;

import 'attestations_pdf_test.dart' show handMadePdf;
import 'cu_pdf_test.dart' show drawn;
import 'support.dart';

final hathi = userJson(id: 5, name: 'Hathi', isAdmin: false, unitStaff: true);
final baloo = userJson(id: 2, name: 'Baloo', isAdmin: false);

List<Map<String, dynamic>> lines(String text) => [
  {'insert': '$text\n'},
];

Map<String, dynamic> document(
  int id,
  String day, {
  String title = 'Rapport',
  bool readable = true,
}) => {
  'id': id,
  'day': day,
  'title': title,
  'readable': readable,
  'importedAt': 0,
  'importedBy': 'Hathi',
};

Map<String, dynamic> cu(
  String day, {
  String? title,
  String? startsAt,
  String? endsAt,
  String? place,
  bool inCalendar = false,
  bool added = false,
  List<Map<String, dynamic>>? agenda,
  bool published = false,
  List<Map<String, dynamic>> documents = const [],
}) => {
  'day': day,
  'title': title,
  'startsAt': startsAt,
  'endsAt': endsAt,
  'place': place,
  'inCalendar': inCalendar,
  'added': added,
  'agenda': agenda,
  'agendaPublished': published,
  'documents': documents,
};

/// On 29 December 2026: the next council in January, from the calendar, another one in March, added
/// in the app; two over this year.
Map<String, dynamic> page({
  bool reads = true,
  bool writes = false,
  bool linked = true,
  bool driveLinked = true,
  bool calendarFailed = false,
  List<Map<String, dynamic>>? upcoming,
}) => {
  'reads': reads,
  'writes': writes,
  'linked': linked,
  'driveLinked': driveLinked,
  'meetingsLinked': true,
  'calendarFailed': calendarFailed,
  'today': '2026-12-29',
  'upcoming':
      upcoming ??
      [
        cu(
          '2027-01-20',
          title: 'CU de janvier',
          startsAt: '20:00',
          endsAt: '22:30',
          place: 'Local du SU',
          inCalendar: true,
          agenda: lines('Budget du camp'),
          published: true,
        ),
        cu('2027-03-10', added: true),
      ],
  'years': [2026, 2025],
};

FakeServer server({
  Map<String, dynamic>? user,
  Map<String, dynamic> Function()? cus,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': user ?? baloo}),
  'GET /api/cu': (_) => (200, (cus ?? page)()),
  'GET /api/cu/years/2026': (_) => (
    200,
    {
      'year': 2026,
      'cus': [
        cu(
          '2026-11-12',
          agenda: lines('Fête d’unité'),
          published: true,
          documents: [
            document(1, '2026-11-12'),
            document(2, '2026-11-12', title: 'Annexe', readable: false),
          ],
        ),
        cu('2026-09-16', title: 'CU', inCalendar: true),
      ],
    },
  ),
  'GET /api/cu/years/2025': (_) => (
    200,
    {
      'year': 2025,
      'cus': [
        cu('2025-10-08', documents: [document(3, '2025-10-08')]),
      ],
    },
  ),
  ...more,
});

Future<void> press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Scrolls the page until [finder] is built, then presses it.
Future<void> reach(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await press(tester, finder);
}

void main() {
  testWidgets(
    'an animateur reads the next council with its agenda, those after it, and those over by scout year, and may change nothing',
    (tester) async {
      await pumpApp(tester, server(), user: baloo, location: '/cu');
      await wholePage(tester);
      expect(find.text('Mercredi 20/01/2027'), findsOneWidget);
      expect(
        find.text('CU de janvier · de 20:00 à 22:30 · Local du SU'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Budget du camp', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Mercredi 10/03/2027'), findsOneWidget);
      expect(find.text('Jeudi 12/11/2026'), findsOneWidget);
      expect(find.text('Mercredi 16/09/2026'), findsOneWidget);
      expect(find.textContaining('Texte non lu'), findsNothing);
      for (final only in [
        'Ajouter un CU',
        'Importer des PDF',
        'Modifier l’ordre du jour',
      ]) {
        expect(find.text(only), findsNothing);
      }
      expect(find.byTooltip('Actions pour le CU du 20/01/2027'), findsNothing);

      await press(tester, find.byTooltip('Année précédente'));
      expect(find.text('2025-2026'), findsOneWidget);
      expect(find.text('Mercredi 08/10/2025'), findsOneWidget);
      expect(find.text('Jeudi 12/11/2026'), findsNothing);
    },
  );

  testWidgets(
    'a report opens on its pages, one at a time, and is saved under the date of its council',
    (tester) async {
      final pdf = handMadePdf([drawn('Budget', 700)]);
      final jpeg = img.encodeJpg(img.Image(width: 2, height: 3));
      final files = FakeFilePick([]);
      await pumpApp(
        tester,
        server(more: {'GET /api/cu/documents/1/pdf': (_) => (200, pdf)}),
        user: baloo,
        location: '/cu',
        files: files,
        pdfPages: (_) async => [jpeg, jpeg],
      );
      await reach(tester, find.text('Rapport'));
      expect(find.text('CU du 12/11/2026'), findsOneWidget);
      expect(find.text('Page 1 sur 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Page suivante'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Page 2 du document'), findsOneWidget);
      await tester.tap(find.byTooltip('Télécharger le PDF'));
      await tester.pumpAndSettle();
      expect(files.saved.single.name, '2026-11-12 CU Rapport.pdf');
      expect(files.saved.single.pdf, pdf);
    },
  );

  testWidgets(
    'the search shows the documents and the agendas found, with the words around, and opens them; cleared, the councils are back',
    (tester) async {
      final asked = server(
        more: {
          'GET /api/cu/search': (_) => (
            200,
            {
              'found': [
                {
                  'day': '2026-11-12',
                  'document': null,
                  'agenda': lines('Fête d’unité : le bar'),
                  'excerpt': [
                    {'text': 'Fête d’unité : le ', 'found': false},
                    {'text': 'bar', 'found': true},
                  ],
                },
                {
                  'day': '2025-10-08',
                  'document': {'id': 3, 'title': 'Rapport'},
                  'agenda': null,
                  'excerpt': [
                    {'text': 'Barbecue', 'found': true},
                    {'text': ' de rentrée', 'found': false},
                  ],
                },
              ],
            },
          ),
        },
      );
      await pumpApp(tester, asked, user: baloo, location: '/cu');
      await tester.enterText(find.byType(TextField), 'bar');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(asked.requests.last.query, {'q': 'bar'});
      expect(find.text('Prochain CU'), findsNothing);
      expect(find.text('CU du 08/10/2025 · Rapport'), findsOneWidget);
      expect(find.text('Barbecue de rentrée', findRichText: true), findsOne);

      await press(tester, find.text('CU du 12/11/2026 · Ordre du jour'));
      expect(find.text('CU du 12/11/2026'), findsOneWidget);
      expect(
        find.textContaining('Fête d’unité : le bar', findRichText: true),
        findsWidgets,
      );
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pumpAndSettle();
      expect(find.text('Prochain CU'), findsOneWidget);
    },
  );

  testWidgets(
    'the unit staff imports several PDFs at once, each on the date it says or else on the last council’s, with a title; a scan goes without a text, and what is no PDF stays out',
    (tester) async {
      final sent = server(
        user: hathi,
        cus: () => page(writes: true),
        more: {
          'POST /api/cu/documents': (b) =>
              (201, document(9, b['day'] as String)),
        },
      );
      final report = handMadePdf([drawn('Budget du 12/10/2025', 700)]);
      final scan = handMadePdf(['/img0 Do\n']);
      await pumpApp(
        tester,
        sent,
        user: hathi,
        location: '/cu',
        files: FakeFilePick(
          [],
          named: [
            (name: 'rapport.pdf', bytes: report),
            (name: 'scan.pdf', bytes: scan),
            (name: 'notes.pdf', bytes: utf8.encode('PK')),
          ],
        ),
      );
      await reach(tester, find.text('Importer des PDF'));
      expect(find.text('Dimanche 12/10/2025'), findsOneWidget);
      expect(find.text('Jeudi 12/11/2026'), findsWidgets);
      expect(find.textContaining('Texte non lu (un document'), findsOneWidget);
      expect(
        find.text('Ce fichier n’est pas un PDF. Il ne sera pas importé.'),
        findsOneWidget,
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Titre').last,
        'Annexe',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Importer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('POST /api/cu/documents'), [
        {
          'day': '2025-10-12',
          'title': 'Rapport',
          'text': 'Budget du 12/10/2025',
          'pdf': base64Encode(report),
        },
        {
          'day': '2026-11-12',
          'title': 'Annexe',
          'text': null,
          'pdf': base64Encode(scan),
        },
      ]);
      expect(find.text('2 documents importés.'), findsOneWidget);
    },
  );

  testWidgets(
    'when the server refuses a document, those sent before it are not sent again',
    (tester) async {
      var refuses = true;
      final sent = server(
        user: hathi,
        cus: () => page(writes: true),
        more: {
          'POST /api/cu/documents': (b) => b['day'] == '2025-01-02' && refuses
              ? (502, {'error': 'drive_unavailable'})
              : (201, document(9, b['day'] as String)),
        },
      );
      final pdf = handMadePdf([drawn('x', 700)]);
      await pumpApp(
        tester,
        sent,
        user: hathi,
        location: '/cu',
        files: FakeFilePick(
          [],
          named: [
            (name: 'CU 2025-01-01.pdf', bytes: pdf),
            (name: 'CU 2025-01-02.pdf', bytes: pdf),
          ],
        ),
      );
      await reach(tester, find.text('Importer des PDF'));
      await tester.tap(find.widgetWithText(FilledButton, 'Importer'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('CU 2025-01-02.pdf : Google Drive ne répond pas'),
        findsOneWidget,
      );
      refuses = false;
      await tester.tap(find.widgetWithText(FilledButton, 'Importer'));
      await tester.pumpAndSettle();
      expect(
        [for (final b in sent.bodiesOf('POST /api/cu/documents')) b['day']],
        ['2025-01-01', '2025-01-02', '2025-01-02'],
      );
    },
  );

  testWidgets(
    'the unit staff writes the next council’s agenda, a draft, then publishes it once confirmed',
    (tester) async {
      List<dynamic>? agenda;
      var published = false;
      final sent = server(
        user: hathi,
        cus: () => page(
          writes: true,
          upcoming: [
            cu(
              '2027-01-20',
              inCalendar: true,
              agenda: agenda?.cast<Map<String, dynamic>>(),
              published: published,
            ),
          ],
        ),
        more: {
          'PATCH /api/cu/meetings/2027-01-20/agenda': (b) {
            agenda = b['agenda'] as List;
            published = b['published'] as bool;
            return (200, {'ok': true});
          },
        },
      );
      await pumpApp(tester, sent, user: hathi, location: '/cu');
      expect(find.text('Pas encore d’ordre du jour.'), findsOneWidget);
      await press(tester, find.text('Écrire l’ordre du jour'));
      await typeRichText(tester, 'Budget');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Brouillon'), findsOneWidget);
      expect(find.textContaining('Budget', findRichText: true), findsOneWidget);

      await press(tester, find.text('Publier l’ordre du jour'));
      expect(find.textContaining('recevront une notification'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Publier'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('PATCH /api/cu/meetings/2027-01-20/agenda'), [
        {'agenda': lines('Budget'), 'published': false},
        {'agenda': lines('Budget'), 'published': true},
      ]);
      expect(find.textContaining('Brouillon'), findsNothing);
      expect(find.text('Publier l’ordre du jour'), findsNothing);
    },
  );

  testWidgets(
    'the unit staff adds a council with its hours and its place, changes one it added, and deletes it; a council of the calendar is changed there',
    (tester) async {
      final sent = server(
        user: hathi,
        cus: () => page(writes: true),
        more: {
          'POST /api/cu/meetings': (_) => (201, {'ok': true}),
          'PATCH /api/cu/meetings/2027-03-10': (_) => (200, {'ok': true}),
          'DELETE /api/cu/meetings/2027-03-10': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, sent, user: hathi, location: '/cu');
      await press(tester, find.byTooltip('Actions pour le CU du 20/01/2027'));
      expect(find.text('Modifier le CU'), findsNothing);
      expect(find.text('Supprimer le CU'), findsNothing);
      await tester.tapAt(const Offset(200, 790));
      await tester.pumpAndSettle();

      await reach(tester, find.text('Ajouter un CU'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Lieu (facultatif)'),
        ' Local du SU ',
      );
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('POST /api/cu/meetings').single, {
        'day': '2026-12-29',
        'startsAt': '20:00',
        'endsAt': '22:30',
        'place': 'Local du SU',
      });

      await reach(tester, find.byTooltip('Actions pour le CU du 10/03/2027'));
      await press(tester, find.text('Modifier le CU'));
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('PATCH /api/cu/meetings/2027-03-10').single, {
        'day': '2027-03-10',
        'startsAt': null,
        'endsAt': null,
        'place': '',
      });

      await reach(tester, find.byTooltip('Actions pour le CU du 10/03/2027'));
      await press(tester, find.text('Supprimer le CU'));
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('DELETE /api/cu/meetings/2027-03-10'), hasLength(1));
    },
  );

  testWidgets(
    'the unit staff changes a document’s title, and deletes it once confirmed',
    (tester) async {
      final sent = server(
        user: hathi,
        cus: () => page(writes: true),
        more: {
          'PATCH /api/cu/documents/1': (_) => (200, document(1, '2026-11-12')),
          'DELETE /api/cu/documents/1': (_) => (200, {'ok': true}),
        },
      );
      await pumpApp(tester, sent, user: hathi, location: '/cu');
      final actions = find.byTooltip('Actions pour Rapport du 12/11/2026');
      await reach(tester, actions);
      await press(tester, find.text('Modifier la date ou le titre'));
      await tester.enterText(find.widgetWithText(TextField, 'Titre'), 'PV');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('PATCH /api/cu/documents/1').single, {
        'day': '2026-11-12',
        'title': 'PV',
      });
      await reach(tester, actions);
      await press(tester, find.text('Supprimer'));
      expect(find.textContaining('corbeille du Google Drive'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Supprimer'));
      await tester.pumpAndSettle();
      expect(sent.bodiesOf('DELETE /api/cu/documents/1'), hasLength(1));
    },
  );

  testWidgets(
    'without a Drive nothing is imported, and without Google Agenda’s answer the page says so',
    (tester) async {
      await pumpApp(
        tester,
        server(
          user: hathi,
          cus: () => page(
            writes: true,
            driveLinked: false,
            calendarFailed: true,
            upcoming: [],
          ),
        ),
        user: hathi,
        location: '/cu',
      );
      expect(find.textContaining('Google Agenda ne répond pas'), findsOne);
      expect(find.text('Aucun CU n’est prévu pour l’instant.'), findsOne);
      expect(
        tester
            .widget<FilledButton>(
              find.ancestor(
                of: find.text('Importer des PDF'),
                matching: find.bySubtype<FilledButton>(),
              ),
            )
            .onPressed,
        null,
      );
    },
  );

  testWidgets('whoever leads no section reads why the page is closed to them', (
    tester,
  ) async {
    await pumpApp(
      tester,
      server(cus: () => page(reads: false, linked: false, upcoming: [])),
      user: baloo,
      location: '/cu',
    );
    expect(find.textContaining('n’est relié à aucun membre'), findsOne);
    expect(find.byType(TextField), findsNothing);
  });
}
