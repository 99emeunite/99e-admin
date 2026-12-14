import 'extract.dart';
import 'models.dart';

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
