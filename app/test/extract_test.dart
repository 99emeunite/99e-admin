// ticket-scanner's tests of its extract.dart (its app/test/extract_test.dart).
import 'package:admin_scouts/core/extract.dart';
import 'package:admin_scouts/core/ocr_lines.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime.utc(2026, 11, 13);

String? date(String text) {
  final d = extractDate(text, today: today);
  return d?.toIso8601String().substring(0, 10);
}

void main() {
  group('amount', () {
    final cases = {
      'Moules 26,50\nTOTAL HTVA 30,18\nTVA 21% 3,62\nTOTAL TVAC 33,80': 3380,
      'Stoofvlees 22,00\nOrval 6,50\nSubtotaal 28,50\nBTW 12% 3,05\nTOTAAL EUR 28,50':
          2850,
      'Plat 18,00\nT0TAL 18,00': 1800, // 0 read instead of O
      'Plat 42,50\nTOTAL 42,5O': 4250, // O read instead of 0
      'Plat 42,50\nTOTAL 42,50\nEspeces 50,00\nRendu 7,50': 4250,
      'Plat 12,00\nA PAYER\n12,00': 1200, // amount on the next line
      'Menu 24,00\nTe betalen 24,00\nTVA 21,00%': 2400,
      'Croque 9,50\nBancontact 9,50': 950, // no TOTAL: the payment
    };
    cases.forEach((text, cents) {
      test(
        text.replaceAll('\n', ' / '),
        () => expect(extractAmount(text).cents, cents),
      );
    });

    test('a VAT line is not the total', () {
      final a = extractAmount('TOTAL TVA 3,62\nTOTAL TVAC 33,80');
      expect((a.cents, a.sure), (3380, true));
    });

    test('the cross-check fixes a misread total', () {
      final a = extractAmount(
        'Sous-total 33,80\nTVA 12% 3,62\nTOTAL TVAC EUR 33,08\nBancontact 33,80',
      );
      expect((a.cents, a.sure), (3380, false));
      expect(a.others, contains(3308));
    });

    test('a conflict is flagged', () {
      final a = extractAmount('TOTAL 33,08\nBancontact 33,80');
      expect((a.cents, a.sure), (3308, false));
      expect(a.others, [3380]);
    });

    test('with a tip', () {
      final a = extractAmount(
        'Sous-total 40,00\nPourboire 4,00\nTOTAL 44,00\nBancontact 44,00',
      );
      expect((a.cents, a.sure), (4400, true));
    });

    test('a subtotal without VAT is not a check', () {
      final a = extractAmount(
        'Sous-total HTVA 30,18\nTVA 21% 3,62\nTOTAL TVAC 33,80',
      );
      expect((a.cents, a.sure), (3380, true));
    });

    test('a guess is flagged', () {
      final a = extractAmount('Pizza 14,00\nBiere 4,00');
      expect((a.cents, a.sure), (1400, false));
      expect(a.others, [400]);
    });

    test('nothing to read', () {
      final a = extractAmount('Merci de votre visite');
      expect(a.cents, isNull);
      expect(a.others, isEmpty);
    });
  });

  group('date', () {
    final cases = {
      'Date: 03/10/2026 12:41': '2026-10-03',
      'Datum 17-10-26 19:05': '2026-10-17',
      '13.11.26': '2026-11-13',
      '2026-11-03 20:15': '2026-11-03',
      'Le 8 nov. 2026': '2026-11-08',
      '12 maart 2026': '2026-03-12',
      'Date: O3/1O/2O26': '2026-10-03', // O instead of 0
      '31/02/2026\nDate 05/02/2026': '2026-02-05', // impossible date skipped
      '01/12/2026': null, // in the future
      'Le 3 août 2026': '2026-08-03',
    };
    cases.forEach((text, expected) {
      test(text.replaceAll('\n', ' / '), () => expect(date(text), expected));
    });

    test('a labelled date wins', () {
      expect(date('Ouvert depuis 01/01/2001\nDate : 04/11/2026'), '2026-11-04');
    });

    test('a fuzzy date is to confirm', () {
      final r = readTicket('Date: 65/88/2826 12:41\nTOTAL 12,00', today: today);
      expect(r.date, '2026-08-05');
      expect(r.dateSure, isFalse);
    });
  });

  test('merchant', () {
    expect(
      extractMerchant('*** \n== CHEZ LEON ==\nRue des Bouchers 18'),
      'CHEZ LEON',
    );
    expect(extractMerchant('12/11/2026\n1234 5678'), '');
  });

  test('a whole ticket', () {
    final r = readTicket(
      'CHEZ LEON\nDate 03/10/2026\nTOTAL TVAC 33,80',
      today: today,
    );
    expect(r.merchant, 'CHEZ LEON');
    expect((r.date, r.dateSure), ('2026-10-03', true));
    expect((r.amountCents, r.amountSure), (3380, true));
    expect(
      readTicket('rien de lisible ici', today: today).isEmpty,
      isFalse,
    ); // a "merchant"
    expect(readTicket('12 34', today: today).isEmpty, isTrue);
  });

  group('rows from the OCR boxes', () {
    OcrLine l(String t, double left, double top, [double h = 20]) =>
        OcrLine(t, left: left, top: top, right: left + 100, bottom: top + h);

    test('labels and amounts of separate blocks meet on their row', () {
      final text = receiptText([
        // Block 1: the labels, block 2: the amounts (as ML Kit often returns them).
        l('CHEZ LEON', 100, 10),
        l('Moules', 10, 100),
        l('TOTAL TVAC', 10, 140),
        l('Bancontact', 10, 180),
        l('26,50', 300, 102),
        l('33,80', 300, 138),
        l('33,80', 300, 183),
      ]);
      expect(
        text,
        'CHEZ LEON\nMoules  26,50\nTOTAL TVAC  33,80\nBancontact  33,80',
      );
      final a = extractAmount(text);
      expect((a.cents, a.sure), (3380, true));
      expect(a.others, [2650]);
    });

    test('close rows stay apart', () {
      expect(
        receiptText([l('a', 0, 0), l('b', 0, 21), l('c', 50, 4)]),
        'a  c\nb',
      );
      expect(receiptText([l('a', 0, 0), l('  ', 0, 30)]), 'a');
      expect(receiptText([]), '');
    });
  });
}
