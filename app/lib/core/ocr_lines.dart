/// A line of text found by the OCR, with its box in the image.
class OcrLine {
  const OcrLine(
    this.text, {
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left, top, right, bottom;

  double get height => bottom - top;
  double get centerY => (top + bottom) / 2;
}

/// The text of a receipt, one row per printed line. The OCR returns blocks: the labels on the
/// left ("TOTAL TVAC") and the amounts on the right ("33,80") often in separate ones, while the
/// rules of extract.dart need them on the same line. Lines whose vertical centers are close
/// (within half a line height) are put on one row, from left to right.
String receiptText(List<OcrLine> lines) {
  final sorted = [...lines.where((l) => l.text.trim().isNotEmpty)]
    ..sort((a, b) => a.centerY.compareTo(b.centerY));
  final rows = <List<OcrLine>>[];
  for (final line in sorted) {
    final row = rows.isEmpty ? null : rows.last;
    if (row != null) {
      final center =
          row.map((l) => l.centerY).reduce((a, b) => a + b) / row.length;
      final height =
          row.map((l) => l.height).reduce((a, b) => a + b) / row.length;
      final tolerance = (height < line.height ? height : line.height) / 2;
      if ((line.centerY - center).abs() <= tolerance) {
        row.add(line);
        continue;
      }
    }
    rows.add([line]);
  }
  return [
    for (final row in rows)
      ([...row]..sort((a, b) => a.left.compareTo(b.left)))
          .map((l) => l.text.trim())
          .join('  '),
  ].join('\n');
}
