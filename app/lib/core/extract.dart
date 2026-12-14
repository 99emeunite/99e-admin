// Reads the date, the total and the merchant in the text of a receipt, as ticket-scanner does (its
// app/lib/core/extract.dart, copied with its tests): Belgian receipts, French and Dutch ("TOTAL
// TVAC", "TOTAAL", "A PAYER", "TE BETALEN", day/month/year dates…).

/// What was read on a ticket. Every field may be missing; "sure" tells whether it had to be
/// guessed.
class Reading {
  const Reading({
    this.date,
    this.dateSure = false,
    this.amountCents,
    this.amountSure = false,
    this.otherAmounts = const [],
    this.merchant = '',
  });

  /// YYYY-MM-DD.
  final String? date;
  final bool dateSure;
  final int? amountCents;
  final bool amountSure;

  /// Other amounts found on lines that may hold the total, most likely first: offered to the
  /// user when the reading is wrong.
  final List<int> otherAmounts;
  final String merchant;

  bool get isEmpty => date == null && amountCents == null && merchant.isEmpty;

  @override
  String toString() =>
      'Reading(date: $date${dateSure ? '' : '?'}, amount: $amountCents'
      '${amountSure ? '' : '?'}, others: $otherAmounts, merchant: $merchant)';
}

/// Everything at once, [today] bounding the dates (a receipt is not from the future).
Reading readTicket(String text, {DateTime? today}) {
  final day = _day(today ?? DateTime.now());
  var date = extractDate(text, today: day);
  final dateSure = date != null;
  date ??= fuzzyDate(text, today: day);
  final amount = extractAmount(text);
  return Reading(
    date: date == null ? null : _iso(date),
    dateSure: dateSure,
    amountCents: amount.cents,
    amountSure: amount.sure,
    otherAmounts: amount.others,
    merchant: extractMerchant(text),
  );
}

// ---------------------------------------------------------------- text

const _accents = {
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'œ': 'o',
  'æ': 'a',
};

/// Lowercase without accents, one character for one (positions stay the same).
String fold(String s) =>
    s.toLowerCase().split('').map((c) => _accents[c] ?? c).join();

const _lookalikes = {
  'O': '0',
  'o': '0',
  'D': '0',
  'l': '1',
  'I': '1',
  '|': '1',
  'S': '5',
  'B': '8',
};
final _nextToDigit = RegExp(r'(?<=\d)[OoDlI|SB]|[OoDlI|SB](?=\d)');

/// Fixes the usual OCR confusions next to digits (O→0, l→1, S→5…), twice for "2O2O".
String fixDigits(String s) {
  for (var i = 0; i < 2; i++) {
    s = s.replaceAllMapped(_nextToDigit, (m) => _lookalikes[m[0]]!);
  }
  return s;
}

// ---------------------------------------------------------------- dates

const _months = {
  // French
  'janv': 1,
  'jan': 1,
  'fevr': 2,
  'fev': 2,
  'mars': 3,
  'avr': 4,
  'mai': 5,
  'juin': 6,
  'juil': 7, 'aout': 8, 'sept': 9, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  // Dutch / English
  'januari': 1,
  'feb': 2,
  'maart': 3,
  'mrt': 3,
  'mar': 3,
  'apr': 4,
  'mei': 5,
  'may': 5,
  'jun': 6, 'juni': 6, 'jul': 7, 'juli': 7, 'aug': 8, 'okt': 10,
};

final _dateDmy = RegExp(
  r'(?<!\d)(\d{1,2})\s?[/.\-]\s?(\d{1,2})\s?[/.\-]\s?(\d{4}|\d{2})(?!\d)',
);
final _dateYmd = RegExp(
  r'(?<!\d)(20\d{2})[/.\-](\d{1,2})[/.\-](\d{1,2})(?!\d)',
);
final _dateTxt = RegExp(
  r'(?<!\d)(\d{1,2})\s*([a-z]{3,9})\.?\s*(\d{4}|\d{2})(?!\d)',
);

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime? _mkDate(int y, int m, int d, DateTime today) {
  if (y < 100) y += 2000;
  if (m < 1 || m > 12 || d < 1) return null;
  final dt = DateTime.utc(y, m, d);
  if (dt.month != m || dt.day != d) return null; // 31/02
  if (dt.isBefore(DateTime.utc(2000)) ||
      dt.isAfter(today.add(const Duration(days: 1)))) {
    return null;
  }
  return dt;
}

/// Every plausible date, with its position in the text, in reading order.
List<(int, DateTime)> findDates(String text, {required DateTime today}) {
  final t = fixDigits(fold(text));
  final found = <(int, DateTime)>[];
  for (final m in _dateYmd.allMatches(t)) {
    final dt = _mkDate(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
      today,
    );
    if (dt != null) found.add((m.start, dt));
  }
  for (final m in _dateDmy.allMatches(t)) {
    final dt = _mkDate(
      int.parse(m[3]!),
      int.parse(m[2]!),
      int.parse(m[1]!),
      today,
    );
    if (dt != null) found.add((m.start, dt));
  }
  for (final m in _dateTxt.allMatches(t)) {
    final word = m[2]!;
    final month =
        _months[word] ??
        _months.entries
            .where((e) => e.key.length >= 3 && word.startsWith(e.key))
            .firstOrNull
            ?.value;
    if (month == null) continue;
    final dt = _mkDate(int.parse(m[3]!), month, int.parse(m[1]!), today);
    if (dt != null) found.add((m.start, dt));
  }
  found.sort(
    (a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2),
  );
  return found;
}

/// The date of the receipt: the one after "date"/"datum", else the first one.
DateTime? extractDate(String text, {required DateTime today}) {
  final dates = findDates(text, today: today);
  if (dates.isEmpty) return null;
  final folded = fold(text);
  final label = RegExp(r'dat(e|um)\W{0,3}$');
  for (final (pos, dt) in dates) {
    final start = pos - 10 < 0 ? 0 : pos - 10;
    if (label.hasMatch(folded.substring(start, pos))) return dt;
  }
  return dates.first.$2;
}

/// Variants of a field where 6, 8 or 9 (digits the OCR mistakes for 0) turn back into 0, with
/// their number of changes.
List<(int, String)> _variants(String field) {
  var out = <(int, String)>[(0, '')];
  for (final ch in field.split('')) {
    final next = [for (final (n, s) in out) (n, s + ch)];
    if ('689'.contains(ch)) {
      next.addAll([for (final (n, s) in out) (n + 1, '${s}0')]);
    }
    out = next;
  }
  return out;
}

/// Last resort when no valid date was read: "65/88/2826" → 05/08/2026, the correction that
/// changes the fewest digits. To be confirmed.
DateTime? fuzzyDate(String text, {required DateTime today}) {
  final t = fixDigits(fold(text));
  for (final m in _dateDmy.allMatches(t)) {
    (int, DateTime)? best;
    for (final (nd, d) in _variants(m[1]!)) {
      for (final (nm, mo) in _variants(m[2]!)) {
        for (final (ny, y) in _variants(m[3]!)) {
          final dt = _mkDate(int.parse(y), int.parse(mo), int.parse(d), today);
          if (dt != null && (best == null || nd + nm + ny < best.$1)) {
            best = (nd + nm + ny, dt);
          }
        }
      }
    }
    if (best != null) return best.$2;
  }
  return null;
}

// ---------------------------------------------------------------- amount

final _amount = RegExp(
  r'(?<![\d.,])(\d{1,4})\s?[,.]\s?(\d{2})(?![\d%])(?!\s?%)',
);

const _totalWords = [
  'total',
  'totaal',
  'totale',
  'a payer',
  'te betalen',
  'net a payer',
  'montant du',
  'a regler',
  'verschuldigd',
  'som ',
  'amount due',
];
const _strongWords = [
  'tvac',
  'ttc',
  'incl',
  'a payer',
  'te betalen',
  'net a payer',
];
const _paymentWords = [
  'bancontact',
  'maestro',
  'visa',
  'mastercard',
  'carte',
  'kaart',
  'payconiq',
  'paiement',
  'betaling',
  'cb ',
];
const _excludeWords = [
  'sous-total',
  'sous total',
  'subtotal',
  'subtotaal',
  'sub-total',
  'htva',
  'excl',
  'hors',
  'base',
  'rendu',
  'retour',
  'terug',
  'wisselgeld',
  'monnaie',
  'remise',
  'korting',
  'reduc',
  'especes',
  'contant',
  'cash',
  'recu ',
  'ontvangen',
];
const _vatWords = ['tva', 'btw', 'vat'];
const _subtotalWords = [
  'sous-total',
  'sous total',
  'subtotal',
  'subtotaal',
  'sub-total',
];
const _netWords = ['htva', 'excl', 'hors', 'base'];

const _subtotal = 50, _payment = 60, _total = 100;

bool _any(String s, List<String> words) => words.any(s.contains);

List<int> _amounts(String line) {
  final clean = line.replaceAll(_dateDmy, ' '); // "13.11.26" is not an amount
  return [
    for (final m in _amount.allMatches(clean))
      int.parse(m[1]!) * 100 + int.parse(m[2]!),
  ];
}

int _lineScore(String folded) {
  folded = folded.replaceAll(
    RegExp(r'(?<=[a-z])0(?=[a-z])'),
    'o',
  ); // "T0TAL" → "total"
  if (_any(folded, _subtotalWords) && !_any(folded, _netWords)) {
    return _subtotal; // VAT included: used to cross-check the total
  }
  if (_any(folded, _excludeWords)) return -1;
  final isTotal = _any(folded, _totalWords);
  final strong = _any(folded, _strongWords);
  if (_any(folded, _vatWords) && !strong) {
    return -1; // "TVA 21% 3,64": the VAT, not the total
  }
  if (isTotal) return strong ? _total + 20 : _total;
  if (_any(folded, _paymentWords)) return _payment;
  if (folded.contains('eur') || folded.contains('€')) return 20;
  return 0;
}

/// The total in cents (null if none), whether it is sure, and the other candidates.
({int? cents, bool sure, List<int> others}) extractAmount(String text) {
  final lines = text.split('\n').map(fixDigits).toList();
  final candidates = <(int, int)>[]; // (score, cents)
  for (var i = 0; i < lines.length; i++) {
    final score = _lineScore(fold(lines[i]));
    if (score < 0) continue;
    var amounts = _amounts(lines[i]);
    if (amounts.isEmpty && score >= _total && i + 1 < lines.length) {
      // "TOTAL" alone on its line, the amount on the next one.
      if (_lineScore(fold(lines[i + 1])) >= 0) amounts = _amounts(lines[i + 1]);
    }
    for (final a in amounts) {
      if (a >= 10 && a <= 500000) candidates.add((score, a));
    }
  }
  if (candidates.isEmpty) return (cents: null, sure: false, others: const []);

  final best = candidates.map((c) => c.$1).reduce((a, b) => a > b ? a : b);
  var amount = candidates
      .where((c) => c.$1 == best)
      .map((c) => c.$2)
      .reduce((a, b) => a > b ? a : b);
  bool sure;

  // Cross-check: TOTAL, subtotal incl. VAT and payment line must agree. "TOTAL 33,08 /
  // Sous-total 33,80 / Bancontact 33,80": the total was misread, the majority wins, unsure.
  final checks = [
    for (final (s, a) in candidates)
      if (s >= _subtotal) a,
  ];
  final votes = <int, int>{};
  for (final a in checks) {
    votes[a] = (votes[a] ?? 0) + 1;
  }
  final top = votes.entries.fold<MapEntry<int, int>?>(
    null,
    (m, e) => m == null || e.value > m.value ? e : m,
  );
  if ((votes[amount] ?? 0) >= 2) {
    sure = true;
  } else if (top != null && top.value >= 2) {
    amount = top.key;
    sure = false;
  } else if (checks.any((a) => a != amount)) {
    sure = false;
  } else {
    sure = best >= _payment;
  }

  // The others, by score then amount, once each.
  final ranked = [
    ...candidates,
  ]..sort((a, b) => a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
  final others = <int>[];
  for (final (_, a) in ranked) {
    if (a != amount && !others.contains(a)) others.add(a);
  }
  return (cents: amount, sure: sure, others: others.take(5).toList());
}

// ---------------------------------------------------------------- merchant

/// The first "readable" line of the receipt, often the name of the place.
String extractMerchant(String text) {
  for (final raw in text.split('\n').take(6)) {
    final line = raw.replaceAll(RegExp(r'^[ \-*=_.:|]+|[ \-*=_.:|]+$'), '');
    final letters = RegExp(r'\p{L}', unicode: true).allMatches(line).length;
    final chars = line.replaceAll(' ', '').length;
    if (letters >= 3 && letters / (chars == 0 ? 1 : chars) > 0.7) {
      final m = line.replaceAll(RegExp(r'\s{2,}'), ' ');
      return m.length > 60 ? m.substring(0, 60) : m;
    }
  }
  return '';
}
