import 'dart:typed_data';

import 'extract.dart';
import 'models.dart';

/// A PDF, by its first bytes; a receipt is otherwise a photo.
bool isPdf(Uint8List file) =>
    file.length > 4 &&
    file[0] == 0x25 &&
    file[1] == 0x50 &&
    file[2] == 0x44 &&
    file[3] == 0x46;

/// What [text], a receipt's photo as a device read it, says of the receipt; null when it says
/// nothing of it.
ReceiptReading? readReceipt(String text, {DateTime? today}) {
  final read = readTicket(text, today: today);
  if (read.isEmpty) return null;
  final date = read.date;
  return (
    fields: (
      name: read.merchant.isEmpty ? null : read.merchant,
      date: date == null ? null : DateTime.parse(date),
      amount: read.amountCents,
    ),
    otherAmounts: read.otherAmounts,
  );
}
