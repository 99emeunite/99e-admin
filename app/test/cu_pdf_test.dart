import 'dart:convert';

import 'package:admin_scouts/core/cu_pdf.dart';
import 'package:admin_scouts/core/pdf_file.dart';
import 'package:flutter_test/flutter_test.dart';

import 'attestations_pdf_test.dart' show handMadePdf;

final today = DateTime(2026, 12, 29);

String drawn(String line, int y) =>
    'BT /F1 12 Tf 1 0 0 1 50 $y Tm ($line) Tj ET\n';

void main() {
  test(
    'the date of a report’s council is the one its file’s name writes, with the year first or last, the month in words, or the year in short',
    () {
      for (final (name, day) in [
        ('2026-11-12 CU.pdf', DateTime(2026, 11, 12)),
        ('CU_20251112_v2.pdf', DateTime(2025, 11, 12)),
        ('PV CU 12-11-2025.pdf', DateTime(2025, 11, 12)),
        ('CU 3.9.25.pdf', DateTime(2025, 9, 3)),
        ('Rapport CU 1er février 2024.pdf', DateTime(2024, 2)),
        ('CU 2025-2026 du 14 Août 2025.pdf', DateTime(2025, 8, 14)),
        ('CU 31-02-2025.pdf', null),
        ('CU novembre.pdf', null),
        // Announced, not held yet.
        ('CU 2027-01-20.pdf', null),
      ]) {
        expect(reportDay(name, null, today), day, reason: name);
      }
    },
  );

  test(
    'without a date in the file’s name, it is the first one its text writes, not one to come nor a number that only looks like one',
    () {
      expect(
        reportDay(
          'Scan.pdf',
          'Points 10.11.12\nPrésents le 12 novembre 2025\nProchain CU le 20/01/2027, le dernier était le 03/09/2025',
          today,
        ),
        DateTime(2025, 11, 12),
      );
      expect(reportDay('Scan.pdf', 'Aucune date', today), null);
      expect(
        reportDay('CU 2025-09-03.pdf', 'Le 12/11/2025', today),
        DateTime(2025, 9, 3),
      );
    },
  );

  test(
    'the text of a PDF is that of all its pages; a scan has none, nor a protected PDF, and another file is refused',
    () {
      expect(
        pdfText(
          handMadePdf([
            drawn('Conseil', 700) + drawn('Budget du camp', 680),
            drawn('Divers', 700),
          ]),
        ),
        'Conseil\nBudget du camp\nDivers',
      );
      expect(pdfText(handMadePdf(['/img0 Do\n'])), null);
      expect(
        pdfText(handMadePdf([drawn('x', 700)], trailer: '/Encrypt 9 0 R')),
        null,
      );
      expect(
        () => pdfText(utf8.encode('PK, un document Word')),
        throwsA(isA<UnreadablePdf>()),
      );
    },
  );

  test(
    'a word drawn in several pieces is read as one, by how wide the PDF says its letters are; two words apart stay two',
    () {
      // Each letter half the size of the font: « Mer » goes from 50 to 65.
      final widths =
          '/FirstChar 0 /LastChar 255 /Widths [${List.filled(256, 500).join(' ')}]';
      const line =
          'BT /F1 10 Tf 1 0 0 1 50 700 Tm (Mer) Tj (cr) Tj ET\n'
          'BT /F1 10 Tf 1 0 0 1 74.5 700 Tm [(e) 20 (di)] TJ ET\n'
          'BT /F1 10 Tf 1 0 0 1 93 700 Tm (12) Tj ET\n';
      expect(pdfText(handMadePdf([line], widths: widths)), 'Mercredi 12');
      // Not said: a space between the pieces, rather than two words in one.
      expect(pdfText(handMadePdf([line])), 'Mer cr edi 12');
    },
  );
}
