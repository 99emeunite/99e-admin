import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_scouts/core/attestations_pdf.dart';
import 'package:admin_scouts/core/pdf_file.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

/// A child's attestation as Les Scouts draw it: each line in Helvetica, WinAnsi, at its own place,
/// a value a little higher than its label; the letter's « Aux parents de » twice, a point apart.
List<String> attestationPages({
  required String last,
  required String first,
  required String birth,
  required String number,
  bool twoPages = false,
}) {
  String at(double x, double y, String text, [String font = 'F1']) =>
      'BT\n1 0 0 1 $x $y Tm\n/$font 12 Tf\n(${text.replaceAllMapped(RegExp(r'[()\\]'), (m) => '\\${m[0]}')})Tj\nET\n';
  final letter = [
    'q 595 0 0 802 0 40 cm /img0 Do Q\n',
    at(290, 775.86, 'Aux parents de'),
    at(290, 735.86, 'Rue de la Jungle 1'),
    at(290, 755.86, '$last $first'),
    at(290, 776.86, 'Aux parents de'),
    at(20, 608.86, 'Madame, Monsieur,'),
    at(
      20,
      566.96,
      'Durant l\x92ann\xe9e 2025, votre enfant a \xe9t\xe9 accueilli par nos soins.',
    ),
  ].join();
  final form = at(
    150,
    800,
    'ATTESTATION n\xb0281.86 (ANNEE DES DEPENSES 2025)',
    'F2',
  );
  final child = [
    at(30, 780, 'Cadre II'),
    at(30, 760, '1. Num\xe9ro d\x92ordre de l\x92attestation :'),
    at(250, 761.9, number, 'F2'),
    at(
      30,
      740,
      '2. Coordonn\xe9es du d\xe9biteur des frais de garde d\x27enfant :',
    ),
    at(52, 715.74, 'Nom :'),
    at(52, 695.74, 'Pr\xe9nom :'),
    at(24, 601.74, '3.\xa0Coordonn\xe9es de l\x27enfant\xa0:'),
    at(52, 578.74, 'Nom :'),
    at(110, 580.64, last.toUpperCase(), 'F2'),
    at(52, 560.74, 'Pr\xe9nom :'),
    at(110, 562.64, first.toUpperCase(), 'F2'),
    at(170, 514.64, birth, 'F2'),
    at(52, 512.74, 'Date de naissance :'),
    at(
      24,
      450,
      '4. P\xe9riode pendant laquelle l\x27enfant a \xe9t\xe9 gard\xe9 (5) :',
    ),
  ].join();
  return twoPages ? [letter, '$form$child'] : [letter, form, child];
}

/// A PDF whose pages draw [contents] (Windows-1252), each compressed; their size, fonts and picture
/// come from the page tree. With [compressed], its cross-references are a stream, with PNG
/// predictors, and its fonts are in an object stream. [widths]: how wide the first font says its
/// characters are.
Uint8List handMadePdf(
  List<String> contents, {
  bool compressed = false,
  String trailer = '',
  String widths = '',
}) {
  final objects = <int, List<int>>{};
  final kids = <String>[];
  var n = 6;
  List<int> stream(String dict, List<int> data) => [
    ...latin1.encode('<< $dict /Length ${data.length} >>\nstream\n'),
    ...data,
    ...latin1.encode('\nendstream'),
  ];
  for (final content in contents) {
    final (page, data) = (n++, n++);
    kids.add('$page 0 R');
    objects[page] = latin1.encode(
      '<< /Type /Page /Parent 2 0 R /Contents $data 0 R >>',
    );
    objects[data] = stream(
      '/Filter /FlateDecode',
      const ZLibEncoder().encodeBytes(latin1.encode(content)),
    );
  }
  objects[1] = latin1.encode('<< /Type /Catalog /Pages 2 0 R >>');
  objects[2] = latin1.encode(
    '<< /Type /Pages /Count ${kids.length} /Kids [${kids.join(' ')}] /MediaBox [0 0 595 842] '
    '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> /XObject << /img0 5 0 R >> >> >>',
  );
  final fonts = [
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding $widths >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>',
  ];
  objects[5] = stream(
    '/Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8',
    [0x80],
  );
  final packed = n;
  if (compressed) {
    final header = '3 0 4 ${fonts[0].length + 1} ';
    objects[n++] = stream(
      '/Type /ObjStm /N 2 /First ${header.length} /Filter /FlateDecode',
      const ZLibEncoder().encodeBytes(
        latin1.encode('$header${fonts.join(' ')}'),
      ),
    );
  } else {
    objects[3] = latin1.encode(fonts[0]);
    objects[4] = latin1.encode(fonts[1]);
  }
  final out = BytesBuilder()..add(latin1.encode('%PDF-1.5\n'));
  final offsets = <int, int>{};
  for (var i = 1; i < n; i++) {
    if (!objects.containsKey(i)) continue;
    offsets[i] = out.length;
    out
      ..add(latin1.encode('$i 0 obj\n'))
      ..add(objects[i]!)
      ..add(latin1.encode('\nendobj\n'));
  }
  final xref = out.length;
  if (compressed) {
    // Each row: its type, its offset or object stream on two bytes, its index; « Up » predicted.
    final rows = [
      for (var i = 0; i <= n; i++)
        switch (i) {
          0 => [0, 0, 0, 0],
          3 || 4 => [2, packed >> 8, packed & 0xff, i - 3],
          _ => [1, (offsets[i] ?? xref) >> 8, (offsets[i] ?? xref) & 0xff, 0],
        },
    ];
    final predicted = [
      for (final (r, row) in rows.indexed) ...[
        2,
        for (final (c, v) in row.indexed)
          (v - (r == 0 ? 0 : rows[r - 1][c])) & 0xff,
      ],
    ];
    out
      ..add(latin1.encode('$n 0 obj\n'))
      ..add(
        stream(
          '/Type /XRef /Size ${n + 1} /W [1 2 1] /Root 1 0 R $trailer /Filter /FlateDecode '
          '/DecodeParms << /Predictor 12 /Columns 4 >>',
          const ZLibEncoder().encodeBytes(predicted),
        ),
      )
      ..add(latin1.encode('\nendobj\nstartxref\n$xref\n%%EOF\n'));
    return out.toBytes();
  }
  out.add(
    latin1.encode(
      'xref\n0 $n\n0000000000 65535 f \n'
      '${[for (var i = 1; i < n; i++) '${offsets[i].toString().padLeft(10, '0')} 00000 n \n'].join()}'
      'trailer << /Size $n /Root 1 0 R $trailer >>\nstartxref\n$xref\n%%EOF\n',
    ),
  );
  return out.toBytes();
}

final mowgli = attestationPages(
  last: 'Jungle',
  first: 'Mowgli',
  birth: '14/02/2014',
  number: '2025086A',
);
final elodie = attestationPages(
  last: 'Van den Bos',
  first: '\xc9lodie',
  birth: '3/6/2016',
  number: '2025087A',
  twoPages: true,
);
final gris = attestationPages(
  last: 'Jungle',
  first: 'Gris',
  birth: '04/05/2015',
  number: '2025114A',
);

void main() {
  test(
    'the PDF of all attestations is cut at each letter « Aux parents de », whatever its number of pages, and each says whose it is: the name of the letter, then the child’s last and first names, birth date, number and year as the attestation writes them',
    () {
      final attestations = splitAttestations(
        handMadePdf([...mowgli, ...elodie, ...gris]),
      );
      expect(
        [
          for (final a in attestations)
            (a.name, a.lastName, a.firstName, a.birthDate, a.number, a.year),
        ],
        [
          ('Jungle Mowgli', 'JUNGLE', 'MOWGLI', '2014-02-14', '2025086A', 2025),
          (
            'Van den Bos Élodie',
            'VAN DEN BOS',
            'ÉLODIE',
            '2016-06-03',
            '2025087A',
            2025,
          ),
          ('Jungle Gris', 'JUNGLE', 'GRIS', '2015-05-04', '2025114A', 2025),
        ],
      );
    },
  );

  test(
    'each attestation is a PDF of its own pages alone, which draw what they drew, their page tree’s size and fonts included',
    () {
      final attestations = splitAttestations(
        handMadePdf([...mowgli, ...elodie, ...gris]),
      );
      final pages = [for (final a in attestations) PdfFile(a.pdf).pageCount];
      expect(pages, [3, 2, 3]);
      final second = PdfFile(attestations[1].pdf);
      expect(second.lines(0), contains('Van den Bos Élodie'));
      expect(second.lines(1), contains('Prénom : ÉLODIE'));
      final text = latin1.decode(attestations[1].pdf);
      expect(text, isNot(contains('Jungle')));
      expect(text, contains('/MediaBox [0 0 595 842 ]'));
      expect(text, contains('/BaseFont /Helvetica-Bold'));
      expect('/Subtype /Image'.allMatches(text).length, 1);
    },
  );

  test(
    'a PDF whose cross-references are a stream, with predictors, and whose objects are in streams, is read too',
    () {
      final attestations = splitAttestations(
        handMadePdf([...mowgli, ...elodie], compressed: true),
      );
      expect(
        [for (final a in attestations) (a.name, a.lastName, a.firstName)],
        [
          ('Jungle Mowgli', 'JUNGLE', 'MOWGLI'),
          ('Van den Bos Élodie', 'VAN DEN BOS', 'ÉLODIE'),
        ],
      );
      expect(
        latin1.decode(attestations[1].pdf),
        contains('/BaseFont /Helvetica-Bold'),
      );
    },
  );

  test(
    'text package:pdf writes, glyph by glyph through its fonts’ ToUnicode tables, is read too',
    () async {
      final doc = pw.Document();
      for (final (last, first, birth) in [
        ('Jungle', 'Mowgli', '14/02/2014'),
        ('Milan', 'Chil', '12/12/2013'),
      ]) {
        doc
          ..addPage(
            pw.Page(
              build: (_) => pw.Column(
                children: [pw.Text('Aux parents de'), pw.Text('$last $first')],
              ),
            ),
          )
          ..addPage(
            pw.Page(
              build: (_) => pw.Column(
                children: [
                  pw.Text('ATTESTATION (ANNEE DES DEPENSES 2025)'),
                  pw.Text('3. Coordonnées de l’enfant :'),
                  pw.Text('Nom : ${last.toUpperCase()}'),
                  pw.Text('Prénom : ${first.toUpperCase()}'),
                  pw.Text('Date de naissance : $birth'),
                ],
              ),
            ),
          );
      }
      final attestations = splitAttestations(await doc.save());
      expect(
        [
          for (final a in attestations)
            (a.name, a.lastName, a.firstName, a.birthDate, a.year),
        ],
        [
          ('Jungle Mowgli', 'JUNGLE', 'MOWGLI', '2014-02-14', 2025),
          ('Milan Chil', 'MILAN', 'CHIL', '2013-12-12', 2025),
        ],
      );
      expect(PdfFile(attestations[1].pdf).lines(0), [
        'Aux parents de',
        'Milan Chil',
      ]);
    },
  );

  test('a file that is no PDF, or an encrypted one, is refused', () {
    expect(
      () => splitAttestations(Uint8List.fromList(utf8.encode('Nom;Prénom'))),
      throwsA(
        isA<UnreadablePdf>().having(
          (e) => e.trouble,
          'trouble',
          PdfTrouble.notPdf,
        ),
      ),
    );
    expect(
      () => splitAttestations(handMadePdf(mowgli, trailer: '/Encrypt 9 0 R')),
      throwsA(
        isA<UnreadablePdf>().having(
          (e) => e.trouble,
          'trouble',
          PdfTrouble.encrypted,
        ),
      ),
    );
  });

  test('a PDF without any letter « Aux parents de » holds no attestation', () {
    expect(
      () => splitAttestations(handMadePdf([mowgli[1], mowgli[2]])),
      throwsA(isA<NoAttestation>()),
    );
  });

  test(
    'a PDF whose cross-reference table points beside its objects is read from the objects themselves',
    () {
      final file = handMadePdf([...mowgli, ...gris]);
      final text = latin1.decode(file);
      final broken = text.replaceFirstMapped(
        RegExp(r'startxref\n(\d+)'),
        (m) => 'startxref\n${int.parse(m[1]!) - 7}',
      );
      expect(
        [for (final a in splitAttestations(latin1.encode(broken))) a.firstName],
        ['MOWGLI', 'GRIS'],
      );
    },
  );
}
