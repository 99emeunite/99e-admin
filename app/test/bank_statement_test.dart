import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_scouts/core/bank_statement.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

const heads = [
  'Compte',
  'Date comptable',
  'Date valeu',
  'Référence',
  'Description',
  'Montant',
  'Devise',
  'Date de la transaction',
  'Compte de la contrepartie',
  'Nom de la contrepartie',
  'Communication',
];

/// A movement of the meute's « Compte courant » as Argenta writes it, [day] counted from 30/12/1899.
List<Object?> movement(
  String reference,
  int day,
  num amount,
  String description, {
  String? iban,
  String? name,
  String? communication,
  String account = 'BE68 5390 0754 7034',
}) => [
  account,
  day,
  day,
  reference,
  description,
  amount,
  'EUR',
  day,
  iban,
  name,
  communication,
];

/// A workbook as Argenta exports it, each text in its cell; with [shared], as Excel saves it again.
Uint8List workbook(
  List<List<Object?>> rows, {
  List<String> heads = heads,
  bool shared = false,
}) {
  final texts = <String>[];
  String escaped(String s) =>
      const HtmlEscape(HtmlEscapeMode.element).convert(s);
  String cell(String at, Object? value) => switch (value) {
    null => '<c r="$at" t="inlineStr"/>',
    final num n => '<c r="$at" s="2"><v>$n</v></c>',
    final String s when shared =>
      '<c r="$at" t="s"><v>${(texts..add(s)).length - 1}</v></c>',
    _ => '<c r="$at" t="inlineStr"><is><t>${escaped('$value')}</t></is></c>',
  };
  final sheet = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>',
  );
  for (final (i, row) in [heads, ...rows].indexed) {
    sheet.write('<row r="${i + 1}">');
    for (final (j, value) in row.indexed) {
      sheet.write(cell('${String.fromCharCode(65 + j)}${i + 1}', value));
    }
    sheet.write('</row>');
  }
  sheet.write('</sheetData></worksheet>');
  final zip = Archive()
    ..addFile(ArchiveFile.string('xl/worksheets/sheet1.xml', '$sheet'));
  if (shared) {
    zip.addFile(
      ArchiveFile.string(
        'xl/sharedStrings.xml',
        '<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">${[for (final t in texts) '<si><t>${escaped(t)}</t></si>'].join()}</sst>',
      ),
    );
  }
  return ZipEncoder().encodeBytes(zip);
}

Matcher unreadable({List<String> missing = const [], int? row}) => throwsA(
  isA<UnreadableStatement>()
      .having((e) => e.missing, 'missing', missing)
      .having((e) => e.row, 'row', row),
);

void main() {
  final rows = [
    movement(
      'B6H13XX1',
      46247,
      -71.31999999999999,
      'Paiement Bancontact',
      communication:
          'LIDL 1199 NAMUR|.|06-08-2026|.|10:27|.|NAMUR|.| BE|.|5247********6362 |.|5411',
    ),
    movement(
      'B6H14XX2',
      46248,
      135,
      'Virement en votre faveur',
      iban: 'BE71 0961 2345 6769',
      name: 'Jungle N&D',
      communication: 'Cotisation  Mowgli',
    ),
  ];

  for (final (saved, file) in [
    ('Argenta exports it', workbook(rows)),
    ('Excel saves it again', workbook(rows, shared: true)),
  ]) {
    test('a statement is read as $saved', () {
      final read = readArgenta(file);
      expect(read.iban, 'BE68539007547034');
      expect(read.lines, [
        (
          reference: 'B6H13XX1',
          date: DateTime(2026, 8, 13),
          amount: -7132,
          label: 'Paiement Bancontact',
          counterpartyName: null,
          counterpartyIban: null,
          communication:
              'LIDL 1199 NAMUR · 06-08-2026 · 10:27 · NAMUR · BE · 5247********6362 · 5411',
        ),
        (
          reference: 'B6H14XX2',
          date: DateTime(2026, 8, 14),
          amount: 13500,
          label: 'Virement en votre faveur',
          counterpartyName: 'Jungle N&D',
          counterpartyIban: 'BE71096123456769',
          communication: 'Cotisation Mowgli',
        ),
      ]);
    });
  }

  test('a file that is no statement of one Argenta account says why', () {
    expect(() => readArgenta(utf8.encode('Compte;Montant')), unreadable());
    expect(
      () => readArgenta(workbook([], heads: ['Compte', 'Date comptable'])),
      unreadable(
        missing: [
          'Référence',
          'Description',
          'Montant',
          'Compte de la contrepartie',
          'Nom de la contrepartie',
          'Communication',
        ],
      ),
    );
    expect(
      () => readArgenta(
        workbook([
          rows.first,
          [...rows.last]..[5] = 'cent',
        ]),
      ),
      unreadable(row: 3),
    );
    expect(
      () => readArgenta(
        workbook([
          rows.first,
          movement('B6H15XX3', 46249, 1, 'X', account: 'BE62 5100 0754 7061'),
        ]),
      ),
      unreadable(),
    );
  });
}
