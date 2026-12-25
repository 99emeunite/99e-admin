import 'extract.dart';
import 'models.dart';
import 'receipt_reading.dart';

/// What a device read on an invoice: what it reads on a receipt, and the day it is to be paid by.
typedef InvoiceReading = ({ReceiptFields fields, DateTime? dueOn});

/// French and Dutch, as [fold] gives them.
final _dueLabel = RegExp(
  r'echeance|date limite|a payer (?:avant|pour|au plus tard)|payable (?:avant|le|au plus tard)|'
  r'vervaldat|uiterste (?:betaal)?datum|te betalen (?:voor|tegen|uiterlijk)',
);

/// What [text], the first pages of an invoice as a device read them, says of it.
InvoiceReading readInvoice(String text, {DateTime? today}) {
  final day = today ?? DateTime.now();
  final due = _dueDate(text, day);
  final read = readReceipt(text, today: day)?.fields;
  var date = read?.date;
  if (date != null && date == due) {
    // The label of the due date holds the word « date » that the invoice's is looked for by.
    date = [
      for (final (_, d) in findDates(text, today: day))
        if (_local(d) != due) _local(d),
    ].firstOrNull;
  }
  return (
    fields: (name: read?.name, date: date, amount: read?.amount),
    dueOn: due,
  );
}

DateTime _local(DateTime d) => DateTime(d.year, d.month, d.day);

/// After its label or, in a table, on the line below; the latest there, for the invoice's own date
/// may stand beside it.
DateTime? _dueDate(String text, DateTime today) {
  // An invoice is to be paid within the year.
  final until = today.add(const Duration(days: 365));
  final lines = text.split('\n');
  for (final (i, line) in lines.indexed) {
    final label = _dueLabel.firstMatch(fold(line));
    if (label == null) continue;
    for (final where in [
      line.substring(label.end),
      if (i + 1 < lines.length) lines[i + 1],
    ]) {
      final dates = findDates(where, today: until);
      if (dates.isEmpty) continue;
      return _local(
        dates.map((d) => d.$2).reduce((a, b) => a.isAfter(b) ? a : b),
      );
    }
  }
  return null;
}
