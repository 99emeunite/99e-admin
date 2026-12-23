/// What a payment QR code says, as the server writes it (server/epc.js): the app writes the code of a
/// sale made without a connection.
library;

/// A payment QR code's communication holds 140 characters (EPC069-12).
const _communication = 140;

const _accented = 'àáâãäåçèéêëìíîïñòóôõöùúûüýÿÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖÙÚÛÜÝ';
const _plain = 'aaaaaaceeeeiiiinooooouuuuyyAAAAAACEEEEIIIINOOOOOUUUUY';
const _spelled = {'œ': 'oe', 'Œ': 'OE', 'æ': 'ae', 'Æ': 'AE', 'ß': 'ss'};

/// The SEPA character set, which every bank takes in a transfer's communication: Latin letters
/// without accents, digits and a few signs. The accents are those of French and its neighbours; the
/// server, which knows them all, writes the code once the sale has reached it.
String sepa(String text) {
  final plain = StringBuffer();
  for (final char in text.split('')) {
    final accent = _accented.indexOf(char);
    plain.write(
      accent >= 0
          ? _plain[accent]
          : _spelled[char] ??
                switch (char) {
                  '×' => 'x',
                  '’' => "'",
                  _ => char,
                },
    );
  }
  final cleaned = plain
      .toString()
      .replaceAll(RegExp(r"[^A-Za-z0-9/\-?:().,'+ ]"), ' ')
      .replaceAll(RegExp(' {2,}'), ' ')
      .trim();
  return cleaned.length > _communication
      ? cleaned.substring(0, _communication)
      : cleaned;
}

/// The text of a payment QR code (EPC069-12, version 002: a SEPA credit transfer) of [amount] cents
/// to the account [iban] of [holder].
String epc({
  required String holder,
  required String iban,
  required int amount,
  required String communication,
}) => [
  'BCD',
  '002',
  '1',
  'SCT',
  '',
  holder,
  iban,
  'EUR${amount ~/ 100}.${(amount % 100).toString().padLeft(2, '0')}',
  '',
  '',
  communication,
].join('\n');
