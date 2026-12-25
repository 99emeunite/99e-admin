import 'package:admin_scouts/core/invoice_reading.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 11, 13);

void main() {
  (DateTime?, DateTime?) dates(String text) {
    final read = readInvoice(text, today: today);
    return (read.fields.date, read.dueOn);
  }

  final cases = {
    'DECATHLON\nFacture du 05/10/2026\nÉchéance : 04/12/2026\nTOTAL TVAC 129,90':
        (DateTime(2026, 10, 5), DateTime(2026, 12, 4)),
    'Date facture   Date d’échéance\n05/10/2026   04/11/2026': (
      DateTime(2026, 10, 5),
      DateTime(2026, 11, 4),
    ),
    // « datum », that ends the label of the due date, is not the invoice's.
    'Vervaldatum: 04/11/2026\nFactuur 05/10/2026': (
      DateTime(2026, 10, 5),
      DateTime(2026, 11, 4),
    ),
    'A payer avant le 04/11/2026': (null, DateTime(2026, 11, 4)),
    'Facture du 05/10/2026\nÀ PAYER 129,90': (DateTime(2026, 10, 5), null),
  };
  cases.forEach((text, expected) {
    test(text.replaceAll('\n', ' / '), () => expect(dates(text), expected));
  });

  test('the supplier and the total are read as on a receipt', () {
    final read = readInvoice(
      'DECATHLON\nÉchéance : 04/12/2026\nTOTAL TVAC 129,90',
      today: today,
    );
    expect((read.fields.name, read.fields.amount), ('DECATHLON', 12990));
  });
}
