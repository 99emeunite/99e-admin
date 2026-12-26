import 'dart:typed_data';

import 'pdf_file.dart';

/// One child's fiscal attestation, cut from the PDF of all of them that Les Scouts send the unit:
/// its letter « Aux parents de », then the attestation itself.
class AttestationPdf {
  const AttestationPdf({
    required this.name,
    required this.lastName,
    required this.firstName,
    required this.birthDate,
    required this.number,
    required this.year,
    required this.pdf,
  });

  /// As the letter writes it below « Aux parents de », the last name first; empty when it has none.
  final String name;

  /// As the attestation writes them, under « Coordonnées de l’enfant ».
  final String? lastName;
  final String? firstName;

  /// YYYY-MM-DD.
  final String? birthDate;

  /// « Numéro d’ordre de l’attestation ».
  final String? number;

  /// The year of the expenses it certifies.
  final int? year;
  final Uint8List pdf;
}

/// The file has no page « Aux parents de »: it is no PDF of attestations.
class NoAttestation implements Exception {
  const NoAttestation();
}

final _letter = RegExp(r'^Aux parents de\b', caseSensitive: false);
final _year = RegExp(
  r'ANN[EÉ]E DES D[EÉ]PENSES\s*(\d{4})',
  caseSensitive: false,
);
final _yearInLetter = RegExp(
  r'Durant l\W{0,2}ann[ée]e (\d{4})',
  caseSensitive: false,
);
final _number = RegExp(
  r'ordre de l\W{0,2}attestation\s*:\s*(\S+)',
  caseSensitive: false,
);
final _child = RegExp(
  r'Coordonn[ée]es de l\W{0,2}enfant',
  caseSensitive: false,
);
final _lastName = RegExp(r'^Nom\s*:\s*(.*)$');
final _firstName = RegExp(r'^Pr[ée]nom\s*:\s*(.*)$');
final _birth = RegExp(r'naissance\s*:\s*(\d{1,2})/(\d{1,2})/(\d{4})');

/// Each attestation of [file], in the order of the file; an attestation starts at each page
/// « Aux parents de » and runs until the next.
List<AttestationPdf> splitAttestations(Uint8List file) {
  final pdf = PdfFile(file);
  final lines = [for (var i = 0; i < pdf.pageCount; i++) pdf.lines(i)];
  final starts = [
    for (var i = 0; i < lines.length; i++)
      if (lines[i].any(_letter.hasMatch)) i,
  ];
  if (starts.isEmpty) throw const NoAttestation();
  return [
    for (final (k, start) in starts.indexed)
      _read(
        [
          for (
            var i = start;
            i < (starts.elementAtOrNull(k + 1) ?? lines.length);
            i++
          )
            i,
        ],
        lines,
        pdf,
      ),
  ];
}

AttestationPdf _read(List<int> pages, List<List<String>> lines, PdfFile pdf) {
  final letter = lines[pages.first];
  // The line « Aux parents de » may be drawn twice, one a point below the other.
  final name = letter
      .skipWhile((l) => !_letter.hasMatch(l))
      .skipWhile(_letter.hasMatch)
      .firstOrNull;
  final all = [for (final p in pages) ...lines[p]];
  String? first(RegExp re, Iterable<String> lines) {
    for (final l in lines) {
      if (re.firstMatch(l)?[1]?.trim() case final found?) {
        return found.isEmpty ? null : found;
      }
    }
    return null;
  }

  final child = all.indexWhere(_child.hasMatch);
  // Its fields, before « 4. Période… »; the debtor's « Nom : » above it is left empty.
  final fields = child < 0
      ? const <String>[]
      : all.skip(child + 1).takeWhile((l) => !l.startsWith('4.')).toList();
  final birth = fields.map(_birth.firstMatch).nonNulls.firstOrNull;
  final year = first(_year, all) ?? first(_yearInLetter, all);
  return AttestationPdf(
    name: name ?? '',
    lastName: first(_lastName, fields),
    firstName: first(_firstName, fields),
    birthDate: birth == null
        ? null
        : '${birth[3]}-${birth[2]!.padLeft(2, '0')}-${birth[1]!.padLeft(2, '0')}',
    number: first(_number, all),
    year: year == null ? null : int.parse(year),
    pdf: pdf.pages(pages),
  );
}
