import 'dart:convert';
import 'dart:math';

/// What a member may enter without a connection.
enum WaitingKind {
  sale,
  salePaid,
  saleOnCredit,
  saleCancelled,
  counterparty,
  receipt,
  entry,
  repaid,
  solidarity,
}

/// Something a member entered while the server did not answer, kept on the device until it is sent.
class Waiting {
  Waiting({
    required this.n,
    required this.key,
    required this.kind,
    required this.method,
    required this.path,
    required this.body,
    required this.shown,
    this.refused,
  });

  factory Waiting.fromJson(Map<String, dynamic> j) => Waiting(
    n: j['n'] as int,
    key: j['key'] as String,
    kind: WaitingKind.values.byName(j['kind'] as String),
    method: j['method'] as String,
    path: j['path'] as String,
    body: j['body'] as Map<String, dynamic>?,
    shown: j['shown'] as Map<String, dynamic>,
    refused: j['refused'] as Map<String, dynamic>?,
  );

  /// Its rank among what this device kept. What it makes is called -[n], in the pages and in what
  /// is entered after it, until the server gives it an id.
  final int n;

  /// The server does once what it receives twice under the same key.
  final String key;
  final WaitingKind kind;
  final String method;
  final String path;
  Map<String, dynamic>? body;

  /// What the pages show of it ([showWaiting]).
  Map<String, dynamic> shown;

  /// Whether the server answers it with what it made, under an id of its own.
  bool get makes => const {
    WaitingKind.sale,
    WaitingKind.counterparty,
    WaitingKind.receipt,
    WaitingKind.entry,
  }.contains(kind);

  /// The server's answer when it refused it, as an ApiException reads it: `status`, `error` and the
  /// rest. Refused, it is no longer shown in the pages nor sent, until the member tries it again.
  Map<String, dynamic>? refused;

  Map<String, dynamic> toJson() => {
    'n': n,
    'key': key,
    'kind': kind.name,
    'method': method,
    'path': path,
    'body': body,
    'shown': shown,
    'refused': refused,
  };
}

const _hex = '0123456789abcdef';

String newWriteKey(Random random) =>
    [for (var i = 0; i < 32; i++) _hex[random.nextInt(16)]].join();

/// The letters and digits no one takes for another: no I, O, 0 nor 1 (server/sales.js).
const _unmistakable = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

/// What a sale made without a connection is called, on its payment QR code and in the books.
String newSaleReference(Random random) => [
  for (var i = 0; i < 6; i++)
    _unmistakable[random.nextInt(_unmistakable.length)],
].join();

/// A text of 200 characters at most, as the server cuts a sale's description.
String cutDescription(String text) =>
    text.length > 200 ? '${text.substring(0, 199)}…' : text;

Map<String, dynamic> _copy(Map<String, dynamic> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, dynamic>;

Iterable<Map<String, dynamic>> _maps(Object? list) =>
    (list as List).cast<Map<String, dynamic>>();

Map<String, dynamic>? _withId(Object? list, Object? id) =>
    _maps(list).where((m) => m['id'] == id).firstOrNull;

final _books = RegExp(r'^/api/compta/sections/(\d+)/years/\d+/entries$');
final _receipts = RegExp(r'^/api/compta/sections/(\d+)/years/\d+/receipts$');
final _dues = RegExp(r'^/api/dues/years/(\d+)$');

/// A section's sales waiting to be paid, and to be validated, on the page of the Ventes.
bool _count(
  Map<String, dynamic> page,
  Object? sectionId, {
  int unpaid = 0,
  int toValidate = 0,
}) {
  final section = _withId(page['sections'], sectionId);
  if (section == null) return false;
  section['unpaid'] = (section['unpaid'] as int) + unpaid;
  section['toValidate'] = (section['toValidate'] as int) + toValidate;
  return true;
}

/// What the entry [e] has brought its account by the day the balances of a section's books are of:
/// one due by a debtor, or advanced by a creditor, moves its money once repaid.
int _moved(Map<String, dynamic> e, String balancesOn) {
  final day = e['counterpartyId'] == null ? e['date'] : e['repaidOn'];
  if (day == null || (day as String).compareTo(balancesOn) > 0) return 0;
  final amount = e['amount'] as int;
  return e['kind'] == 'income' ? amount : -amount;
}

void _move(Map<String, dynamic> page, Object? bankAccountId, int by) {
  final balance = _maps(
    page['balances'],
  ).where((b) => b['bankAccountId'] == bankAccountId).firstOrNull;
  if (balance != null) balance['amount'] = (balance['amount'] as int) + by;
}

/// Shows [w] in [page], what the server answered at [path], as the page will read once the server
/// has received it. Whether it changed the page.
bool showWaiting(Waiting w, String path, Map<String, dynamic> page) {
  final shown = w.shown;
  final books = _books.firstMatch(path)?.group(1);
  final receipts = _receipts.firstMatch(path)?.group(1);
  final dues = _dues.firstMatch(path)?.group(1);
  switch (w.kind) {
    case WaitingKind.sale:
      final over = shown['paid'] == true || shown['debtor'] != null;
      if (path == '/api/sales/sections/${shown['sectionId']}') {
        (page['sales'] as List).insert(0, _copy(shown));
        return true;
      }
      return path == '/api/sales' &&
          _count(
            page,
            shown['sectionId'],
            unpaid: over ? 0 : 1,
            toValidate: over ? 1 : 0,
          );

    case WaitingKind.salePaid:
      if (path == '/api/sales/sections/${shown['sectionId']}') {
        final sale = _withId(page['sales'], shown['saleId']);
        if (sale == null || sale['paid'] == true) return false;
        sale['paid'] = true;
        sale['qr'] = null;
        if (shown['cash'] == true) sale['bankAccountId'] = null;
        return true;
      }
      return path == '/api/sales' &&
          _count(page, shown['sectionId'], unpaid: -1, toValidate: 1);

    case WaitingKind.saleOnCredit:
      if (path == '/api/sales/sections/${shown['sectionId']}') {
        final sale = _withId(page['sales'], shown['saleId']);
        if (sale == null || sale['debtor'] != null) return false;
        sale['debtor'] = shown['debtor'];
        sale['qr'] = null;
        return true;
      }
      return path == '/api/sales' &&
          _count(page, shown['sectionId'], unpaid: -1, toValidate: 1);

    case WaitingKind.saleCancelled:
      if (path == '/api/sales/sections/${shown['sectionId']}') {
        final sales = page['sales'] as List;
        final before = sales.length;
        sales.removeWhere((s) => (s as Map)['id'] == shown['saleId']);
        return sales.length < before;
      }
      // 'paid': kept by the app as it was before the sales on credit.
      final over = shown['over'] == true || shown['paid'] == true;
      return path == '/api/sales' &&
          _count(
            page,
            shown['sectionId'],
            unpaid: over ? 0 : -1,
            toValidate: over ? -1 : 0,
          );

    case WaitingKind.counterparty:
      if (books == null) return false;
      final listed = page['counterparties'] as List;
      // One of the section's members, its debtor or creditor by default, is listed without an id
      // until chosen.
      final byDefault = shown['personId'] == null
          ? -1
          : listed.indexWhere(
              (c) =>
                  (c as Map)['id'] == null &&
                  c['kind'] == shown['kind'] &&
                  c['personId'] == shown['personId'],
            );
      byDefault < 0
          ? listed.add(_copy(shown))
          : listed[byDefault] = _copy(shown);
      return true;

    case WaitingKind.receipt:
      // Before it is sent, in every year of its section, as one without a date is.
      if (receipts != '${shown['sectionId']}') return false;
      (page['receipts'] as List).insert(0, _copy(shown));
      return true;

    case WaitingKind.entry:
      if (receipts == '${shown['sectionId']}') {
        final receipt = _withId(page['receipts'], w.body!['receiptId']);
        if (receipt == null) return false;
        (receipt['entries'] as List).add({
          for (final field in ['id', 'date', 'amount', 'description'])
            field: shown[field],
        });
        return true;
      }
      if (books != '${shown['sectionId']}') return false;
      _move(
        page,
        shown['bankAccountId'],
        _moved(shown, page['balancesOn'] as String),
      );
      final start = (page['year'] as Map)['startYear'] as int;
      final date = shown['date'] as String;
      if (date.compareTo('$start-09-01') < 0 ||
          date.compareTo('${start + 1}-09-01') >= 0) {
        return true;
      }
      // Its counterparty's name and, as the first counterparty of the same person, its party, are
      // the server's to tell: here they are read on the page.
      final party = _withId(page['counterparties'], shown['counterpartyId']);
      final same = party == null
          ? const <int>[]
          : [
              for (final c in _maps(page['counterparties']))
                if (c['id'] != null &&
                    (party['personId'] != null
                        ? c['personId'] == party['personId']
                        : c['personId'] == null &&
                              '${c['name']}'.toLowerCase() ==
                                  '${party['name']}'.toLowerCase()))
                  c['id'] as int,
            ];
      final named = same.where((id) => id > 0);
      final entries = page['entries'] as List;
      final after = entries.indexWhere(
        (e) => ((e as Map)['date'] as String).compareTo(date) <= 0,
      );
      entries.insert(after < 0 ? entries.length : after, {
        ..._copy(shown),
        'counterpartyName': party?['name'],
        'personId': party?['personId'],
        'partyId': named.isNotEmpty
            ? named.reduce(min)
            : shown['counterpartyId'],
      });
      return true;

    case WaitingKind.repaid:
      if (dues != null) {
        var changed = false;
        for (final family in _maps(page['families'])) {
          for (final member in _maps(family['members'])) {
            for (final due in _maps(member['dues'])) {
              if (due['entryId'] != shown['entryId']) continue;
              due['repaidOn'] = shown['repaidOn'];
              changed = true;
            }
          }
        }
        return changed;
      }
      if (books == null) return false;
      final entry = _withId(page['entries'], shown['entryId']);
      if (entry == null) return false;
      final on = page['balancesOn'] as String;
      final before = _moved(entry, on);
      entry['repaidOn'] = shown['repaidOn'];
      _move(page, entry['bankAccountId'], _moved(entry, on) - before);
      return true;

    case WaitingKind.solidarity:
      if (dues != '${shown['yearId']}') return false;
      for (final family in _maps(page['families'])) {
        final member = _withId(family['members'], shown['personId']);
        if (member == null) continue;
        (member['solidarity'] as List).add({
          for (final field in ['entryId', 'amount', 'paidOn'])
            field: shown[field],
        });
        page['solidarityPaid'] =
            (page['solidarityPaid'] as int) + (shown['amount'] as int);
        return true;
      }
      return false;
  }
}
