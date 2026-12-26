import 'dart:convert';

import 'package:admin_scouts/core/pdf_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable, TextField;

import 'attestations_pdf_test.dart' show elodie, gris, handMadePdf, mowgli;
import 'support.dart';

final hathi = userJson(id: 5, name: 'Hathi', isAdmin: false);

Map<String, dynamic> module({
  bool unitStaff = true,
  bool linked = true,
  bool mail = true,
  bool driveLinked = true,
  List<int> years = const [2025],
}) => {
  'unitStaff': unitStaff,
  'linked': linked,
  'mail': mail,
  'driveLinked': driveLinked,
  'years': years,
};

Map<String, dynamic> attestation(
  int id,
  String name, {
  Map<String, dynamic>? person,
  bool chosen = false,
  List<String> emailTo = const [],
  bool emailsTyped = false,
  int? sentAt,
  List<String>? sentTo,
}) => {
  'id': id,
  'year': 2025,
  'number': '20250${id}A',
  'name': name,
  'birthDate': '2014-02-14',
  'person': person,
  'chosen': chosen,
  'emailTo': emailTo,
  'emailsTyped': emailsTyped,
  'sentAt': sentAt,
  'sentTo': sentTo,
};

Map<String, dynamic> member(int id, String first, String last) => {
  'id': id,
  'firstName': first,
  'lastName': last,
  'sections': ['Meute'],
};

/// Mowgli's, to send to his parents; Gris's, already sent; Chil's, whom no member is named after;
/// Élodie's, whom Desk gives no address.
List<Map<String, dynamic>> year2025() => [
  attestation(
    1,
    'Mowgli Jungle',
    person: member(1, 'Mowgli', 'Jungle'),
    emailTo: ['shere@example.be', 'maman@example.be'],
  ),
  attestation(
    2,
    'Gris Jungle',
    person: member(10, 'Gris', 'Jungle'),
    emailTo: ['gris@example.be'],
    sentAt: DateTime(2026, 4, 2).millisecondsSinceEpoch,
    sentTo: ['gris@example.be'],
  ),
  attestation(3, 'Chil Milan'),
  attestation(
    4,
    'Elodie Vandenbos',
    person: member(12, 'Élodie', 'Van den Bos'),
  ),
];

FakeServer server({
  Map<String, dynamic>? mod,
  List<Map<String, dynamic>> Function()? year,
  Map<String, Route> more = const {},
}) => FakeServer({
  'GET /api/me': (_) => (200, {'user': hathi}),
  'GET /api/attestations': (_) => (200, mod ?? module()),
  'GET /api/attestations/years/2025': (_) =>
      (200, {'year': 2025, 'attestations': (year ?? year2025)()}),
  ...more,
});

Future<void> open(
  WidgetTester tester,
  FakeServer server, {
  FakeFilePick? files,
}) => pumpApp(
  tester,
  server,
  user: hathi,
  files: files,
  location: '/attestations',
);

/// Scrolls the page, not the search field's own scrollable.
Future<void> scrollTo(WidgetTester tester, Finder finder, double delta) =>
    tester.scrollUntilVisible(
      finder,
      delta,
      scrollable: find.byType(Scrollable).first,
    );

void main() {
  testWidgets(
    'the unit staff imports the PDF of all attestations: the app reads and cuts it, shows whose each is, then sends each to the server with what it read, and the page shows the year imported',
    (tester) async {
      var imported = <Map<String, dynamic>>[];
      final s = server(
        mod: module(years: []),
        more: {
          'POST /api/attestations': (body) {
            imported = [...imported, body];
            return (201, attestation(imported.length, 'x'));
          },
        },
      );
      final file = handMadePdf([...mowgli, ...elodie, ...gris]);
      final files = FakeFilePick([file]);
      await open(tester, s, files: files);
      expect(
        find.text('Aucune attestation importée pour l’instant.'),
        findsOneWidget,
      );

      s.routes['GET /api/attestations'] = (_) => (200, module());
      await tester.tap(find.text('Importer le PDF des attestations'));
      await tester.pumpAndSettle();
      expect(find.text('3 attestations des dépenses de 2025.'), findsOneWidget);
      expect(find.textContaining('Déjà importée'), findsNothing);
      expect(find.text('Van den Bos Élodie'), findsOneWidget);
      expect(
        find.text('Date de naissance : 03/06/2016 · n° 2025087A'),
        findsOneWidget,
      );

      await tester.tap(find.text('Importer (3)'));
      await tester.pumpAndSettle();
      expect(find.text('3 attestations importées.'), findsOneWidget);
      expect(
        [
          for (final b in imported)
            (
              b['year'],
              b['name'],
              b['lastName'],
              b['firstName'],
              b['birthDate'],
              b['number'],
            ),
        ],
        [
          (2025, 'Jungle Mowgli', 'JUNGLE', 'MOWGLI', '2014-02-14', '2025086A'),
          (
            2025,
            'Van den Bos Élodie',
            'VAN DEN BOS',
            'ÉLODIE',
            '2016-06-03',
            '2025087A',
          ),
          (2025, 'Jungle Gris', 'JUNGLE', 'GRIS', '2015-05-04', '2025114A'),
        ],
      );
      final second = PdfFile(base64Decode(imported[1]['pdf'] as String));
      expect(second.pageCount, 2);
      expect(second.lines(0), contains('Van den Bos Élodie'));
      // The year's attestations, now on the page.
      await scrollTo(tester, find.text('Mowgli Jungle'), 200);
    },
  );

  testWidgets(
    'without a Drive linked, nothing is imported and the page says why; the attestations already there stay',
    (tester) async {
      final files = FakeFilePick([handMadePdf(mowgli)]);
      await open(tester, server(mod: module(driveLinked: false)), files: files);
      expect(find.textContaining('aucun n’est relié'), findsOneWidget);
      await tester.tap(find.text('Importer le PDF des attestations'));
      await tester.pumpAndSettle();
      expect(find.text('Importer les attestations'), findsNothing);
      await scrollTo(tester, find.text('Mowgli Jungle'), 200);
    },
  );

  testWidgets(
    'importing the file again, the dialog says which attestations are already imported and replaced by the one of the same number, and those alone',
    (tester) async {
      final s = server(
        year: () => [
          attestation(86, 'Mowgli Jungle'),
          {...attestation(2, 'Gris Jungle'), 'number': '2025114A'},
          attestation(1, 'Chil Milan'),
        ],
      );
      final files = FakeFilePick([
        handMadePdf([...mowgli, ...elodie, ...gris]),
      ]);
      await open(tester, s, files: files);
      await tester.tap(find.text('Importer le PDF des attestations'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          '3 attestations des dépenses de 2025, dont 2 déjà importées : elles remplacent celles du même numéro.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Date de naissance : 14/02/2014 · n° 2025086A · Déjà importée : remplacée',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Date de naissance : 03/06/2016 · n° 2025087A'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'a file that is no PDF of attestations is not imported, and the dialog says why',
    (tester) async {
      final s = server();
      final files = FakeFilePick([
        utf8.encode('Nom;Prénom'),
        handMadePdf([mowgli[1], mowgli[2]]),
      ]);
      await open(tester, s, files: files);
      await tester.tap(find.text('Importer le PDF des attestations'));
      await tester.pumpAndSettle();
      expect(find.text('Ce fichier n’est pas un PDF.'), findsOneWidget);
      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Importer le PDF des attestations'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ce PDF n’a aucune page « Aux parents de » : ce ne sont pas les attestations fiscales des Scouts.',
        ),
        findsOneWidget,
      );
      expect(s.bodiesOf('POST /api/attestations'), isEmpty);
    },
  );

  testWidgets(
    'each attestation says whom it goes to and where it stands; those to send are chosen at first, and each is sent to the server one after the other',
    (tester) async {
      final s = server(
        more: {
          'POST /api/attestations/1/email': (_) => (
            201,
            {
              'to': ['shere@example.be', 'maman@example.be'],
              'sentAt': 1,
            },
          ),
          'GET /api/attestations/1/email': (_) => (
            200,
            {
              'to': ['shere@example.be', 'maman@example.be'],
              'subject': 'Attestation fiscale 2025 : Mowgli Jungle',
              'text':
                  'Bonjour,\n\nVoici l’attestation fiscale de votre enfant, Mowgli Jungle.\n',
              'attachment': 'Attestation fiscale 2025 Mowgli Jungle.pdf',
            },
          ),
        },
      );
      await open(tester, s);
      expect(
        find.text(
          '4 attestations des dépenses de 2025 · 1 envoyée · 1 à envoyer · 2 sans membre ou sans adresse',
        ),
        findsOneWidget,
      );
      await scrollTo(
        tester,
        find.textContaining('Envoyée le 02/04/2026 à gris@example.be'),
        200,
      );
      await scrollTo(
        tester,
        find.textContaining('Aucun membre de ce nom dans l’unité'),
        200,
      );
      await scrollTo(
        tester,
        find.textContaining('Aucune adresse e-mail dans Desk'),
        200,
      );
      expect(
        find.textContaining('Sur l’attestation : Elodie Vandenbos'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sur l’attestation : Chil Milan'),
        findsNothing,
      );

      await scrollTo(tester, find.text('Envoyer les attestations'), -200);
      await tester.tap(find.text('Envoyer les attestations'));
      await tester.pumpAndSettle();
      expect(
        find.text('shere@example.be, maman@example.be\nPas encore envoyée'),
        findsOneWidget,
      );
      expect(
        find.text('gris@example.be\nDéjà envoyée le 02/04/2026'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Aperçu de l’e-mail pour Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(
        find.text('Attestation fiscale 2025 Mowgli Jungle.pdf'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Fermer').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Envoyer (1)'));
      await tester.pumpAndSettle();
      expect(find.text('1 attestation envoyée.'), findsOneWidget);
      expect(
        [
          for (final r in s.requests)
            if (r.route.startsWith('POST')) r.route,
        ],
        ['POST /api/attestations/1/email'],
      );
      // As the server takes it: without a body.
      expect(s.bodiesOf('POST /api/attestations/1/email'), [
        <String, dynamic>{},
      ]);
    },
  );

  testWidgets(
    'the unit staff chooses the member of an attestation whose name finds none, and can download its PDF',
    (tester) async {
      final s = server(
        more: {
          'GET /api/attestations/people': (_) => (
            200,
            {
              'people': [
                {
                  'id': 7,
                  'firstName': 'Chil',
                  'lastName': 'Milan-Jungle',
                  'email': null,
                  'totem': null,
                  'cubTotem': null,
                  'sections': ['Troupe'],
                  'leader': false,
                  'invited': false,
                  'user': null,
                },
              ],
            },
          ),
          'PATCH /api/attestations/3': (_) =>
              (200, attestation(3, 'Chil Milan')),
          'GET /api/attestations/3/pdf': (_) => (200, utf8.encode('%PDF-1.7')),
        },
      );
      final files = FakeFilePick([]);
      await open(tester, s, files: files);
      await scrollTo(tester, find.byTooltip('Actions pour Chil Milan'), 200);
      await tester.tap(find.byTooltip('Actions pour Chil Milan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choisir le membre'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chil Milan-Jungle'));
      await tester.pumpAndSettle();
      expect(s.bodiesOf('PATCH /api/attestations/3'), [
        {'personId': 7},
      ]);

      await tester.tap(find.byTooltip('Actions pour Chil Milan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Télécharger le PDF'));
      await tester.pumpAndSettle();
      expect(
        files.saved.single.name,
        'Attestation fiscale 2025 Chil Milan.pdf',
      );
    },
  );

  testWidgets(
    'for an attestation without a member, the unit staff types several addresses at once, on lines or with commas; it can then be sent to them',
    (tester) async {
      var typed = false;
      final s = server(
        year: () => [
          year2025().first,
          attestation(
            3,
            'Chil Milan',
            emailTo: typed ? ['kaa@example.be', 'ikki@example.be'] : [],
            emailsTyped: typed,
          ),
        ],
        more: {
          'PATCH /api/attestations/3': (body) {
            if ((body['emails'] as List).contains('kaa')) {
              return (
                400,
                {'error': 'invalid', 'field': 'emails', 'email': 'kaa'},
              );
            }
            typed = true;
            return (200, attestation(3, 'Chil Milan'));
          },
          'POST /api/attestations/3/email': (_) => (
            201,
            {
              'to': ['kaa@example.be', 'ikki@example.be'],
              'sentAt': 1,
            },
          ),
        },
      );
      await open(tester, s);
      await scrollTo(tester, find.byTooltip('Actions pour Mowgli Jungle'), 200);
      await tester.tap(find.byTooltip('Actions pour Mowgli Jungle'));
      await tester.pumpAndSettle();
      expect(find.text('Choisir le membre'), findsOneWidget);
      expect(find.text('Encoder des adresses e-mail'), findsNothing);
      await tester.tapAt(const Offset(5, 400));
      await tester.pumpAndSettle();

      await scrollTo(tester, find.byTooltip('Actions pour Chil Milan'), 200);
      await tester.tap(find.byTooltip('Actions pour Chil Milan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Encoder des adresses e-mail'));
      await tester.pumpAndSettle();
      final field = find.widgetWithText(TextField, 'Une ou plusieurs adresses');
      await tester.enterText(field, 'kaa');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(
        find.text('« kaa » n’est pas une adresse e-mail valide.'),
        findsOneWidget,
      );
      await tester.enterText(field, ' kaa@example.be,\nikki@example.be\n');
      await tester.pump();
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      expect(s.bodiesOf('PATCH /api/attestations/3').last, {
        'emails': ['kaa@example.be', 'ikki@example.be'],
      });

      await scrollTo(
        tester,
        find.textContaining(
          'Encodé à la main : kaa@example.be, ikki@example.be',
        ),
        200,
      );
      await scrollTo(tester, find.text('Envoyer les attestations'), -200);
      await tester.tap(find.text('Envoyer les attestations'));
      await tester.pumpAndSettle();
      expect(
        find.text('kaa@example.be, ikki@example.be\nPas encore envoyée'),
        findsOneWidget,
      );
      await tester.tap(find.text('Mowgli Jungle').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Envoyer (1)'));
      await tester.pumpAndSettle();
      expect(s.bodiesOf('POST /api/attestations/3/email'), hasLength(1));
    },
  );

  testWidgets('the Attestations are the unit staff’s alone', (tester) async {
    await open(tester, server(mod: module(unitStaff: false)));
    expect(
      find.text(
        'Les Attestations, les attestations fiscales envoyées aux parents, sont ouvertes au staff d’unité.',
      ),
      findsOneWidget,
    );
    expect(find.text('Importer le PDF des attestations'), findsNothing);
  });
}
