import 'dart:typed_data';

import 'pdf_file.dart';

/// As much text as the server takes of a document (server/cu.js).
const _maxText = 2000000;

const _months = [
  'janvier',
  'fevrier',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'aout',
  'septembre',
  'octobre',
  'novembre',
  'decembre',
];

final _yearFirst = RegExp(
  r'(?<!\d)(20\d{2})[-_. ]?(\d{2})[-_. ]?(\d{2})(?!\d)',
);
final _dayFirst = RegExp(
  r'(?<!\d)(\d{1,2})\s?[-_./ ]\s?(\d{1,2})\s?[-_./ ]\s?(20\d{2}|\d{2})(?!\d)',
);
final _written = RegExp(
  '(?<!\\d)(\\d{1,2})(?:er)?[\\s_.-]+(${_months.join('|')})[\\s_.-]+(20\\d{2})(?!\\d)',
);

/// The text of [pdf], for the search; null when it has none (a scan), or when it cannot be read
/// (protected, or drawn in a way the app does not follow). Throws [UnreadablePdf] for a file that
/// is no PDF.
String? pdfText(Uint8List pdf) {
  final PdfFile file;
  try {
    file = PdfFile(pdf);
  } on UnreadablePdf catch (e) {
    if (e.trouble == PdfTrouble.notPdf) rethrow;
    return null;
  }
  final text = [
    for (var i = 0; i < file.pageCount; i++) ...file.lines(i, wholeWords: true),
  ].join('\n').trim();
  if (text.isEmpty) return null;
  return text.length > _maxText ? text.substring(0, _maxText) : text;
}

DateTime? _day(int year, int month, int day) {
  final d = DateTime(year, month, day);
  return d.month == month && d.day == day ? d : null;
}

/// The first day [text] writes, no later than [today]: « 2026-11-12 », « 12/11/2026 »,
/// « 12 novembre 2026 », and with [shortYears] « 12-11-26 ».
DateTime? _firstDay(String text, DateTime today, {required bool shortYears}) {
  final plain = text.toLowerCase().replaceAll('é', 'e').replaceAll('û', 'u');
  final found = <({int at, DateTime day})>[
    for (final m in _yearFirst.allMatches(plain))
      if (_day(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!))
          case final day?)
        (at: m.start, day: day),
    for (final m in _dayFirst.allMatches(plain))
      if (shortYears || m[3]!.length == 4)
        if (_day(
              int.parse(m[3]!.length == 2 ? '20${m[3]}' : m[3]!),
              int.parse(m[2]!),
              int.parse(m[1]!),
            )
            case final day?)
          (at: m.start, day: day),
    for (final m in _written.allMatches(plain))
      if (_day(int.parse(m[3]!), _months.indexOf(m[2]!) + 1, int.parse(m[1]!))
          case final day?)
        (at: m.start, day: day),
  ].where((f) => !f.day.isAfter(today)).toList();
  if (found.isEmpty) return null;
  return found.reduce((a, b) => b.at < a.at ? b : a).day;
}

/// The day of the council a report is of, as its file's [name] says it, else as its [text] does.
DateTime? reportDay(String name, String? text, DateTime today) =>
    _firstDay(name, today, shortYears: true) ??
    (text == null ? null : _firstDay(text, today, shortYears: false));
