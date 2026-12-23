import 'package:admin_scouts/core/epc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // As the server writes it (test/sales.test.js).
  test(
    'a payment QR code’s communication keeps to the letters every bank takes, 140 of them at most',
    () {
      expect(
        sepa(
          'Vente K7Q2MX : 1 × Pâté de campagne & œufs, 2 × Crêpes « maison »',
        ),
        'Vente K7Q2MX : 1 x Pate de campagne oeufs, 2 x Crepes maison',
      );
      expect(sepa('L’Été à Ébly : ÇA, où ?'), "L'Ete a Ebly : CA, ou ?");
      expect(sepa('Vente K7Q2MX : ${'y' * 200}'), hasLength(140));
    },
  );

  test(
    'a payment QR code names the holder, the account, the amount in euros and the communication',
    () {
      expect(
        epc(
          holder: 'Unité scoute 99e',
          iban: 'BE68539007547034',
          amount: 3705,
          communication: 'Vente K7Q2MX : 3 x Calendrier',
        ).split('\n'),
        [
          'BCD',
          '002',
          '1',
          'SCT',
          '',
          'Unité scoute 99e',
          'BE68539007547034',
          'EUR37.05',
          '',
          '',
          'Vente K7Q2MX : 3 x Calendrier',
        ],
      );
    },
  );
}
