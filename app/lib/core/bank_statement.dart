import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// A movement of a bank account as its bank lists it: [reference] is the bank's own number for it,
/// [amount] in cents, below zero when it leaves the account.
typedef StatementLine = ({
  String reference,
  DateTime date,
  int amount,
  String label,
  String? counterpartyName,
  String? counterpartyIban,
  String? communication,
});

/// [iban] without spaces.
typedef BankStatement = ({String iban, List<StatementLine> lines});

/// The file is no statement the app knows: it lacks [missing] columns, or its row [row] lacks what
/// every movement has, or it is no Excel workbook at all.
class UnreadableStatement implements Exception {
  const UnreadableStatement({this.missing = const [], this.row});

  final List<String> missing;
  final int? row;
}

/// Argenta heads its columns in the language of its client.
enum _Column {
  account('Compte', 'Rekening'),
  date('Date comptable', 'Boekdatum'),
  reference('Référence', 'Referentie'),
  label('Description', 'Beschrijving'),
  amount('Montant', 'Bedrag'),
  counterpartyIban('Compte de la contrepartie', 'Rekening tegenpartij'),
  counterpartyName('Nom de la contrepartie', 'Naam tegenpartij'),
  communication('Communication', 'Mededeling');

  const _Column(this.french, this.dutch);

  final String french;
  final String dutch;
}

/// The statement that Argenta's internet banking exports as an Excel workbook
/// (« Argenta_BE68539007547034_2026-12-14_080521.xlsx »).
BankStatement readArgenta(Uint8List file) {
  final rows = _rowsOf(file);
  if (rows.isEmpty) throw const UnreadableStatement();
  final heads = {
    for (final MapEntry(:key, :value) in rows.first.entries)
      '$value'.trim(): key,
  };
  final at = {
    for (final c in _Column.values) c: heads[c.french] ?? heads[c.dutch],
  };
  final missing = [
    for (final c in _Column.values)
      if (at[c] == null) c.french,
  ];
  if (missing.isNotEmpty) throw UnreadableStatement(missing: missing);

  final ibans = <String>{};
  final lines = <StatementLine>[];
  for (final (i, row) in rows.indexed.skip(1)) {
    if (row.isEmpty) continue;
    String? text(_Column c) {
      final said = '${row[at[c]] ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
      return said.isEmpty ? null : said;
    }

    final account = text(_Column.account)?.replaceAll(' ', '');
    final date = _day(row[at[_Column.date]]);
    final amount = row[at[_Column.amount]];
    final reference = text(_Column.reference);
    final label = text(_Column.label);
    if (account == null ||
        date == null ||
        amount is! num ||
        reference == null ||
        label == null) {
      throw UnreadableStatement(row: i + 1);
    }
    ibans.add(account);
    final cents = (amount * 100).round();
    // A notice of the bank, which moves nothing.
    if (cents == 0) continue;
    lines.add((
      reference: reference,
      date: date,
      amount: cents,
      label: label,
      counterpartyName: text(_Column.counterpartyName),
      counterpartyIban: text(_Column.counterpartyIban)?.replaceAll(' ', ''),
      // A card payment's: « LIDL|.|06-08-2026|.|10:27|.|NAMUR|.| BE|.|5247****6362 |.|5411 ».
      communication: text(
        _Column.communication,
      )?.split('|.|').map((part) => part.trim()).join(' · '),
    ));
  }
  if (ibans.length != 1) throw const UnreadableStatement();
  return (iban: ibans.single, lines: lines);
}

/// A day is a number in a workbook, counted from this one, or a text « 13/08/2026 » once typed again.
DateTime? _day(Object? cell) {
  if (cell is num) return DateTime(1899, 12, 30 + cell.floor());
  final typed = RegExp(r'^(\d{2})[-/](\d{2})[-/](\d{4})$').firstMatch('$cell');
  return typed == null
      ? null
      : DateTime(
          int.parse(typed[3]!),
          int.parse(typed[2]!),
          int.parse(typed[1]!),
        );
}

/// The rows of the first sheet of a workbook, each its cells that hold something, a number or a
/// text, by the letters of their column.
List<Map<String, Object>> _rowsOf(Uint8List file) {
  try {
    final files = ZipDecoder().decodeBytes(file);
    XmlDocument? part(String name) => switch (files.findFile(name)) {
      null => null,
      final f => XmlDocument.parse(utf8.decode(f.readBytes()!)),
    };
    String textOf(XmlElement e) =>
        e.findAllElements('t').map((t) => t.innerText).join();
    // Excel saves the texts apart, where Argenta leaves each in its cell.
    final shared = [
      for (final s
          in part('xl/sharedStrings.xml')?.findAllElements('si') ??
              const <XmlElement>[])
        textOf(s),
    ];
    Object? valueOf(XmlElement cell) {
      final value = cell.getElement('v')?.innerText;
      return switch (cell.getAttribute('t')) {
        'inlineStr' => textOf(cell),
        's' => shared[int.parse(value!)],
        'str' => value,
        _ => value == null ? null : num.parse(value),
      };
    }

    return [
      for (final row in part(
        'xl/worksheets/sheet1.xml',
      )!.findAllElements('row'))
        {
          for (final cell in row.findElements('c'))
            if (valueOf(cell) case final value? when value != '')
              cell.getAttribute('r')!.replaceAll(RegExp(r'\d'), ''): value,
        },
    ];
  } catch (_) {
    throw const UnreadableStatement();
  }
}
