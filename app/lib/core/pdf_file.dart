// What the app reads in a PDF someone gives it, and how it takes some of its pages into a PDF of
// their own: package:pdf only writes them.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Why a file could not be read as a PDF.
enum PdfTrouble { notPdf, encrypted, broken }

class UnreadablePdf implements Exception {
  const UnreadablePdf(this.trouble);

  final PdfTrouble trouble;

  @override
  String toString() => 'UnreadablePdf($trouble)';
}

class _Name {
  const _Name(this.value);

  final String value;

  @override
  bool operator ==(Object other) => other is _Name && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

class _Str {
  const _Str(this.bytes);

  final Uint8List bytes;
}

class _Ref {
  const _Ref(this.number);

  final int number;
}

class _Stream {
  const _Stream(this.dict, this.data);

  final Map<String, Object?> dict;

  /// As in the file, still encoded by its /Filter.
  final Uint8List data;
}

/// A keyword: an operator of a page's content, or a word of the file's own syntax.
class _Op {
  const _Op(this.word);

  final String word;

  @override
  bool operator ==(Object other) => other is _Op && other.word == word;

  @override
  int get hashCode => word.hashCode;
}

const _eof = _Op('');

bool _white(int c) =>
    c == 0 || c == 9 || c == 10 || c == 12 || c == 13 || c == 32;

bool _delimiter(int c) =>
    c == 0x28 || // (
    c == 0x29 ||
    c == 0x3c || // <
    c == 0x3e ||
    c == 0x5b || // [
    c == 0x5d ||
    c == 0x7b || // {
    c == 0x7d ||
    c == 0x2f || // /
    c == 0x25; // %

int _hex(int c) => switch (c) {
  >= 0x30 && <= 0x39 => c - 0x30,
  >= 0x41 && <= 0x46 => c - 0x37,
  >= 0x61 && <= 0x66 => c - 0x57,
  _ => -1,
};

class _Lexer {
  _Lexer(this.b, [this.pos = 0]);

  final Uint8List b;
  int pos;

  void skip() {
    while (pos < b.length) {
      final c = b[pos];
      if (_white(c)) {
        pos++;
      } else if (c == 0x25) {
        while (pos < b.length && b[pos] != 10 && b[pos] != 13) {
          pos++;
        }
      } else {
        return;
      }
    }
  }

  Object token() {
    skip();
    if (pos >= b.length) return _eof;
    final c = b[pos];
    if (c == 0x2f) {
      pos++;
      final name = <int>[];
      while (pos < b.length && !_white(b[pos]) && !_delimiter(b[pos])) {
        if (b[pos] == 0x23 && pos + 2 < b.length) {
          final (h, l) = (_hex(b[pos + 1]), _hex(b[pos + 2]));
          if (h >= 0 && l >= 0) {
            name.add(h * 16 + l);
            pos += 3;
            continue;
          }
        }
        name.add(b[pos++]);
      }
      return _Name(latin1.decode(name));
    }
    if (c == 0x28) return _literal();
    if (c == 0x3c) {
      if (pos + 1 < b.length && b[pos + 1] == 0x3c) {
        pos += 2;
        return const _Op('<<');
      }
      return _hexString();
    }
    if (c == 0x3e && pos + 1 < b.length && b[pos + 1] == 0x3e) {
      pos += 2;
      return const _Op('>>');
    }
    if (_delimiter(c)) {
      pos++;
      return _Op(String.fromCharCode(c));
    }
    final start = pos;
    while (pos < b.length && !_white(b[pos]) && !_delimiter(b[pos])) {
      pos++;
    }
    final word = latin1.decode(Uint8List.sublistView(b, start, pos));
    if (RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)$').hasMatch(word)) {
      return word.contains('.')
          ? double.parse(word.startsWith('.') ? '0$word' : word)
          : int.parse(word);
    }
    return _Op(word);
  }

  _Str _literal() {
    pos++;
    final out = <int>[];
    var depth = 1;
    while (pos < b.length) {
      final c = b[pos++];
      if (c == 0x5c && pos < b.length) {
        final e = b[pos++];
        switch (e) {
          case 0x6e:
            out.add(10);
          case 0x72:
            out.add(13);
          case 0x74:
            out.add(9);
          case 0x62:
            out.add(8);
          case 0x66:
            out.add(12);
          case 13:
            if (pos < b.length && b[pos] == 10) pos++;
          case 10:
            break;
          case >= 0x30 && <= 0x37:
            var n = e - 0x30;
            for (var i = 0; i < 2 && pos < b.length; i++) {
              final d = b[pos];
              if (d < 0x30 || d > 0x37) break;
              n = n * 8 + d - 0x30;
              pos++;
            }
            out.add(n & 0xff);
          default:
            out.add(e);
        }
      } else if (c == 0x28) {
        depth++;
        out.add(c);
      } else if (c == 0x29) {
        if (--depth == 0) break;
        out.add(c);
      } else {
        out.add(c);
      }
    }
    return _Str(Uint8List.fromList(out));
  }

  _Str _hexString() {
    pos++;
    final digits = <int>[];
    while (pos < b.length && b[pos] != 0x3e) {
      final d = _hex(b[pos++]);
      if (d >= 0) digits.add(d);
    }
    pos++;
    if (digits.length.isOdd) digits.add(0);
    return _Str(
      Uint8List.fromList([
        for (var i = 0; i < digits.length; i += 2)
          digits[i] * 16 + digits[i + 1],
      ]),
    );
  }

  /// One object, an array or a dictionary whole; with [refs], « 12 0 R » is a reference. A keyword
  /// other than those of arrays and dictionaries is given back as it is.
  Object? value({bool refs = true}) {
    final t = token();
    if (t case _Op(:final word)) {
      switch (word) {
        case '[':
          final list = <Object?>[];
          while (true) {
            final v = value(refs: refs);
            if (v == const _Op(']') || v == _eof) return list;
            list.add(v);
          }
        case '<<':
          final dict = <String, Object?>{};
          while (true) {
            final k = value(refs: refs);
            if (k is! _Name) return dict;
            dict[k.value] = value(refs: refs);
          }
        case 'true':
          return true;
        case 'false':
          return false;
        case 'null':
          return null;
      }
      return t;
    }
    if (refs && t is int) {
      final back = pos;
      final generation = token();
      if (generation is int && token() == const _Op('R')) return _Ref(t);
      pos = back;
    }
    return t;
  }
}

/// [a, b, c, d, e, f] of a PDF transformation matrix.
typedef _Matrix = List<double>;

const _Matrix _identity = [1, 0, 0, 1, 0, 0];

_Matrix _times(_Matrix m, _Matrix n) => [
  m[0] * n[0] + m[1] * n[2],
  m[0] * n[1] + m[1] * n[3],
  m[2] * n[0] + m[3] * n[2],
  m[2] * n[1] + m[3] * n[3],
  m[4] * n[0] + m[5] * n[2] + n[4],
  m[4] * n[1] + m[5] * n[3] + n[5],
];

double _num(Object? v) => v is num ? v.toDouble() : 0;

_Matrix? _matrix(Object? v) =>
    v is List && v.length == 6 && v.every((x) => x is num)
    ? [for (final x in v) _num(x)]
    : null;

// The bytes 0x80 to 0x9f of Windows-1252, which Latin-1 lacks: the « WinAnsiEncoding » of a PDF.
const _windows1252 =
    '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008dŽ\u008f\u0090‘’“”•–—˜™š›œ\u009džŸ';

String _ansi(Iterable<int> bytes) => String.fromCharCodes([
  for (final c in bytes)
    c >= 0x80 && c <= 0x9f ? _windows1252.codeUnitAt(c - 0x80) : c,
]);

class _Font {
  _Font({required this.twoBytes, required this.unicode, required this.width});

  final bool twoBytes;

  /// Of the character of a code, in thousandths of the font's size; null where the PDF does not say
  /// it.
  final double? Function(int code) width;

  /// The codes of [s], one or two bytes each.
  Iterable<int> codes(Uint8List s) => twoBytes
      ? [for (var i = 0; i + 1 < s.length; i += 2) s[i] << 8 | s[i + 1]]
      : s;

  /// From its ToUnicode table; null without one.
  final Map<int, String>? unicode;

  String text(Uint8List s) {
    if (!twoBytes) {
      return [
        for (final c in s) unicode?[c] ?? _ansi([c]),
      ].join();
    }
    return [
      for (var i = 0; i + 1 < s.length; i += 2)
        unicode?[s[i] << 8 | s[i + 1]] ?? '',
    ].join();
  }
}

String _utf16(Uint8List bytes) => String.fromCharCodes([
  for (var i = 0; i + 1 < bytes.length; i += 2) bytes[i] << 8 | bytes[i + 1],
]);

int _code(Uint8List bytes) => bytes.fold(0, (n, b) => n << 8 | b);

/// The bfchar and bfrange entries of a ToUnicode CMap.
Map<int, String> _cmap(Uint8List cmap) {
  final map = <int, String>{};
  final l = _Lexer(cmap);
  while (true) {
    final t = l.value(refs: false);
    if (t == _eof) return map;
    if (t == const _Op('beginbfchar')) {
      while (true) {
        final src = l.value(refs: false);
        if (src is! _Str) break;
        final dst = l.value(refs: false);
        if (dst is _Str) map[_code(src.bytes)] = _utf16(dst.bytes);
      }
    } else if (t == const _Op('beginbfrange')) {
      while (true) {
        final lo = l.value(refs: false);
        if (lo is! _Str) break;
        final hi = l.value(refs: false);
        final dst = l.value(refs: false);
        if (hi is! _Str) break;
        final (from, to) = (_code(lo.bytes), _code(hi.bytes));
        for (var c = from; c <= to && c - from < 0x10000; c++) {
          if (dst is _Str && dst.bytes.length >= 2) {
            final first = Uint8List.fromList(dst.bytes);
            first[first.length - 1] += c - from;
            map[c] = _utf16(first);
          } else if (dst is List && c - from < dst.length) {
            if (dst[c - from] case _Str(:final bytes)) map[c] = _utf16(bytes);
          }
        }
      }
    }
  }
}

/// A page and what it takes from the page tree above it.
class _Page {
  _Page(this.ref, this.dict, this.inherited);

  final int? ref;
  final Map<String, Object?> dict;
  final Map<String, Object?> inherited;

  Object? operator [](String key) => dict[key] ?? inherited[key];
}

const _inheritable = ['Resources', 'MediaBox', 'CropBox', 'Rotate'];

/// A piece of text drawn on a page, where it starts, how far it goes ([end], null where the PDF does
/// not say how wide its characters are) and the size of its font.
typedef _Text = ({double x, double y, double? end, double size, String text});

/// A PDF read from [bytes]: its pages, the lines of text on each, and a PDF of some of them.
class PdfFile {
  PdfFile(this._b) {
    final head = _b.length < 1024 ? _b : Uint8List.sublistView(_b, 0, 1024);
    if (!latin1.decode(head).contains('%PDF-')) {
      throw const UnreadablePdf(PdfTrouble.notPdf);
    }
    try {
      _readXref();
      if (_trailer['Encrypt'] != null) {
        throw const UnreadablePdf(PdfTrouble.encrypted);
      }
      _pages = _readPages();
    } on UnreadablePdf {
      rethrow;
    } catch (_) {
      throw const UnreadablePdf(PdfTrouble.broken);
    }
    if (_pages.isEmpty) throw const UnreadablePdf(PdfTrouble.broken);
  }

  final Uint8List _b;
  final _offsets = <int, int>{};
  final _inStreams = <int, int>{};
  final _objects = <int, Object?>{};
  final _decodedStreams = <int, Uint8List>{};
  var _trailer = <String, Object?>{};
  late final List<_Page> _pages;

  int get pageCount => _pages.length;

  Object? _resolve(Object? v) => v is _Ref ? _object(v.number) : v;

  Map<String, Object?> _dict(Object? v) => switch (_resolve(v)) {
    final Map<String, Object?> d => d,
    _Stream(:final dict) => dict,
    _ => const {},
  };

  void _readXref() {
    try {
      final text = latin1.decode(
        Uint8List.sublistView(_b, math.max(0, _b.length - 2048)),
      );
      final at = RegExp(r'startxref\s+(\d+)').allMatches(text).last;
      final seen = <int>{};
      int? next = int.parse(at[1]!);
      while (next != null && seen.add(next)) {
        next = _xrefSection(next);
      }
      if (_trailer['Root'] == null) throw const FormatException('no root');
    } on UnreadablePdf {
      rethrow;
    } catch (_) {
      _rebuildXref();
    }
  }

  /// Reads the cross-reference section at [offset], an older one not overriding what is read;
  /// gives the offset of the one before.
  int? _xrefSection(int offset) {
    final l = _Lexer(_b, offset);
    final first = l.token();
    Map<String, Object?> trailer;
    if (first == const _Op('xref')) {
      while (true) {
        final start = l.token();
        if (start == const _Op('trailer')) break;
        final count = l.token();
        if (start is! int || count is! int) {
          throw const FormatException('xref');
        }
        for (var i = 0; i < count; i++) {
          final (at, _, kind) = (l.token(), l.token(), l.token());
          final n = start + i;
          if (kind == const _Op('n') && at is int && at > 0 && !_known(n)) {
            _offsets[n] = at;
          }
        }
      }
      trailer = l.value() as Map<String, Object?>;
      if (_trailer.isEmpty) _trailer = trailer;
      if (trailer['XRefStm'] case final int stream) _xrefSection(stream);
    } else {
      final stream = _parseAt(offset) as _Stream;
      trailer = stream.dict;
      final widths = [for (final w in stream.dict['W'] as List) w as int];
      final index = [
        for (final i
            in (stream.dict['Index'] as List?) ??
                [0, stream.dict['Size'] as int])
          i as int,
      ];
      final data = _decode(stream);
      var pos = 0;
      int field(int width) {
        var v = 0;
        for (var i = 0; i < width; i++) {
          v = v << 8 | data[pos++];
        }
        return v;
      }

      for (var s = 0; s + 1 < index.length; s += 2) {
        for (var i = 0; i < index[s + 1]; i++) {
          if (pos + widths.fold(0, (a, w) => a + w) > data.length) break;
          final type = widths[0] == 0 ? 1 : field(widths[0]);
          final (a, _) = (field(widths[1]), field(widths[2]));
          final n = index[s] + i;
          if (_known(n)) continue;
          if (type == 1) _offsets[n] = a;
          if (type == 2) _inStreams[n] = a;
        }
      }
    }
    if (_trailer.isEmpty) _trailer = trailer;
    return trailer['Prev'] as int?;
  }

  bool _known(int n) => _offsets.containsKey(n) || _inStreams.containsKey(n);

  /// Without a cross-reference table to trust, every « 12 0 obj » of the file, the last one of a
  /// number being the latest.
  void _rebuildXref() {
    _offsets.clear();
    _inStreams.clear();
    _objects.clear();
    final text = latin1.decode(_b);
    for (final m in RegExp(r'(?<![0-9])(\d+)\s+\d+\s+obj\b').allMatches(text)) {
      _offsets[int.parse(m[1]!)] = m.start;
    }
    for (final m in RegExp(r'trailer\s*<<').allMatches(text)) {
      final trailer = _Lexer(_b, m.end - 2).value() as Map<String, Object?>;
      if (trailer['Root'] != null) _trailer = trailer;
    }
    for (final n in [..._offsets.keys]) {
      final o = _object(n);
      if (o is _Stream && o.dict['Type'] == const _Name('ObjStm')) {
        for (final (member, _) in _streamMembers(n, o)) {
          if (!_offsets.containsKey(member)) _inStreams[member] = n;
        }
      }
      if (_trailer['Root'] == null &&
          _dict(o)['Type'] == const _Name('Catalog')) {
        _trailer = {'Root': _Ref(n)};
      }
    }
  }

  Object? _parseAt(int offset) {
    final l = _Lexer(_b, offset)
      ..token()
      ..token();
    if (l.token() != const _Op('obj')) throw const FormatException('obj');
    final v = l.value();
    if (v is! Map<String, Object?>) return v;
    final back = l.pos;
    if (l.token() != const _Op('stream')) {
      l.pos = back;
      return v;
    }
    var start = l.pos;
    if (start < _b.length && _b[start] == 13) start++;
    if (start < _b.length && _b[start] == 10) start++;
    final length = _resolve(v['Length']);
    if (length is int && start + length <= _b.length) {
      final after = latin1.decode(
        Uint8List.sublistView(
          _b,
          start + length,
          math.min(_b.length, start + length + 32),
        ),
      );
      if (after.trimLeft().startsWith('endstream')) {
        return _Stream(v, Uint8List.sublistView(_b, start, start + length));
      }
    }
    final end = _indexOf('endstream', start);
    var stop = end < 0 ? _b.length : end;
    if (stop > start && _b[stop - 1] == 10) stop--;
    if (stop > start && _b[stop - 1] == 13) stop--;
    return _Stream(v, Uint8List.sublistView(_b, start, stop));
  }

  int _indexOf(String word, int from) {
    final w = latin1.encode(word);
    outer:
    for (var i = from; i + w.length <= _b.length; i++) {
      for (var j = 0; j < w.length; j++) {
        if (_b[i + j] != w[j]) continue outer;
      }
      return i;
    }
    return -1;
  }

  final _reading = <int>{};

  Object? _object(int n) {
    if (_objects.containsKey(n)) return _objects[n];
    if (!_reading.add(n)) return null;
    try {
      Object? o;
      if (_offsets[n] case final offset?) {
        o = _parseAt(offset);
      } else if (_inStreams[n] case final stream?) {
        final s = _object(stream);
        if (s is _Stream) {
          for (final (member, at) in _streamMembers(stream, s)) {
            if (member == n) o = _Lexer(_decodedOf(stream, s), at).value();
          }
        }
      }
      return _objects[n] = o;
    } finally {
      _reading.remove(n);
    }
  }

  Uint8List _decodedOf(int number, _Stream s) =>
      _decodedStreams[number] ??= _decode(s);

  /// The objects of an object stream, each with where it starts in its decoded data.
  List<(int, int)> _streamMembers(int number, _Stream s) {
    final data = _decodedOf(number, s);
    final first = s.dict['First'] as int;
    final l = _Lexer(data);
    return [
      for (var i = 0; i < (s.dict['N'] as int); i++)
        (l.token() as int, first + (l.token() as int)),
    ];
  }

  Uint8List _decode(_Stream s) {
    final filters = switch (_resolve(s.dict['Filter'])) {
      null => const [],
      final List<Object?> list => list,
      final f => [f],
    };
    final parms = switch (_resolve(s.dict['DecodeParms'])) {
      final List<Object?> list => list,
      final p => [p],
    };
    var data = s.data;
    for (final (i, f) in filters.indexed) {
      final filter = (_resolve(f) as _Name).value;
      if (filter != 'FlateDecode' && filter != 'Fl') {
        throw FormatException('filter $filter');
      }
      data = _inflate(data);
      final p = _dict(i < parms.length ? parms[i] : null);
      if (_resolve(p['Predictor']) case final int predictor
          when predictor >= 10) {
        data = _png(
          data,
          columns: (_resolve(p['Columns']) as int?) ?? 1,
          colors: (_resolve(p['Colors']) as int?) ?? 1,
          bits: (_resolve(p['BitsPerComponent']) as int?) ?? 8,
        );
      }
    }
    return data;
  }

  static Uint8List _inflate(Uint8List data) {
    try {
      return const ZLibDecoder().decodeBytes(data);
    } catch (_) {
      // A stream without zlib's header, as some writers leave it.
      return const ZLibDecoder().decodeBytes(data, raw: true);
    }
  }

  /// Undoes the PNG predictors of a cross-reference stream.
  static Uint8List _png(
    Uint8List data, {
    required int columns,
    required int colors,
    required int bits,
  }) {
    final row = (columns * colors * bits + 7) ~/ 8;
    final step = math.max(1, colors * bits ~/ 8);
    final out = <int>[];
    var previous = Uint8List(row);
    var pos = 0;
    while (pos < data.length) {
      final type = data[pos++];
      final line = Uint8List(row);
      for (var i = 0; i < row && pos < data.length; i++, pos++) {
        final left = i >= step ? line[i - step] : 0;
        final up = previous[i];
        final upLeft = i >= step ? previous[i - step] : 0;
        line[i] =
            data[pos] +
            switch (type) {
              1 => left,
              2 => up,
              3 => (left + up) ~/ 2,
              4 => _paeth(left, up, upLeft),
              _ => 0,
            };
      }
      out.addAll(line);
      previous = line;
    }
    return Uint8List.fromList(out);
  }

  static int _paeth(int a, int b, int c) {
    final p = a + b - c;
    final (pa, pb, pc) = ((p - a).abs(), (p - b).abs(), (p - c).abs());
    return pa <= pb && pa <= pc
        ? a
        : pb <= pc
        ? b
        : c;
  }

  List<_Page> _readPages() {
    final pages = <_Page>[];
    final seen = <int>{};
    void walk(Object? node, Map<String, Object?> inherited) {
      if (node is _Ref && !seen.add(node.number)) return;
      final dict = _dict(node);
      final kids = _resolve(dict['Kids']);
      if (dict['Type'] == const _Name('Pages') || kids is List) {
        final passed = {
          ...inherited,
          for (final k in _inheritable)
            if (dict.containsKey(k)) k: dict[k],
        };
        for (final kid in kids as List? ?? const []) {
          walk(kid, passed);
        }
      } else {
        pages.add(_Page(node is _Ref ? node.number : null, dict, inherited));
      }
    }

    walk(_dict(_trailer['Root'])['Pages'], const {});
    return pages;
  }

  /// The lines of text of page [index], from the top: the pieces drawn at about the same height,
  /// from left to right, a space between each. With [wholeWords], none between two that touch: a
  /// word processor may draw a word in several pieces, to bring its letters closer.
  List<String> lines(int index, {bool wholeWords = false}) {
    final page = _pages[index];
    final texts = <_Text>[];
    try {
      _run(
        _content(page['Contents']),
        _dict(page['Resources']),
        _identity,
        texts,
        0,
      );
    } catch (_) {
      // A page drawn in a way this reader does not follow has text it does not see.
    }
    int downwards(({int i, _Text t}) a, ({int i, _Text t}) b) {
      final higher = b.t.y.compareTo(a.t.y);
      return higher != 0 ? higher : a.i - b.i;
    }

    int rightwards(({int i, _Text t}) a, ({int i, _Text t}) b) {
      final further = a.t.x.compareTo(b.t.x);
      return further != 0 ? further : a.i - b.i;
    }

    final drawn = [
      for (final (i, t) in texts.indexed)
        if (t.text.trim().isNotEmpty) (i: i, t: t),
    ]..sort(downwards);
    final rows = <List<({int i, _Text t})>>[];
    for (final d in drawn) {
      // Text drawn up to 3 points higher or lower is on the same line: a value beside its label.
      if (rows.isNotEmpty && (rows.last.first.t.y - d.t.y).abs() <= 3) {
        rows.last.add(d);
      } else {
        rows.add([d]);
      }
    }
    // A space is a fifth of the font's size at least; letters brought closer or apart move by less.
    bool touch(_Text a, _Text b) => switch (a.end) {
      final end? => b.x - end < 0.15 * a.size,
      null => false,
    };
    String joined(List<({int i, _Text t})> row) {
      final line = StringBuffer();
      _Text? before;
      for (final (i: _, :t) in row) {
        if (before != null && !(wholeWords && touch(before, t))) {
          line.write(' ');
        }
        line.write(t.text);
        before = t;
      }
      return '$line'.replaceAll(RegExp(r'[\s\u00a0]+'), ' ').trim();
    }

    return [for (final row in rows) joined(row..sort(rightwards))];
  }

  Uint8List _content(Object? contents) {
    final parts = switch (_resolve(contents)) {
      final List<Object?> list => list,
      final c => [c],
    };
    final out = BytesBuilder(copy: false);
    for (final p in parts) {
      if (_resolve(p) case final _Stream s) {
        out
          ..add(_decode(s))
          ..addByte(10);
      }
    }
    return out.takeBytes();
  }

  final _fonts = <Object, _Font>{};

  _Font _font(Object? ref) {
    final key = ref is _Ref ? ref.number : ref ?? '';
    return _fonts[key] ??= () {
      final f = _dict(ref);
      final twoBytes = f['Subtype'] == const _Name('Type0');
      final toUnicode = _resolve(f['ToUnicode']);
      return _Font(
        twoBytes: twoBytes,
        unicode: toUnicode is _Stream ? _cmap(_decode(toUnicode)) : null,
        width: twoBytes ? _cidWidths(f) : _widths(f),
      );
    }();
  }

  double? Function(int) _widths(Map<String, Object?> font) {
    final widths = _resolve(font['Widths']);
    // The characters of a Type 3 font have a scale of their own.
    if (widths is! List || font['Subtype'] == const _Name('Type3')) {
      return (_) => null;
    }
    final first = _num(_resolve(font['FirstChar'])).toInt();
    return (code) => code >= first && code - first < widths.length
        ? _num(_resolve(widths[code - first]))
        : null;
  }

  /// Of a composite font whose codes are its characters' numbers, as all those writers embed are.
  double? Function(int) _cidWidths(Map<String, Object?> font) {
    if (_resolve(font['Encoding']) != const _Name('Identity-H')) {
      return (_) => null;
    }
    final inside = _dict((_resolve(font['DescendantFonts'])! as List).first);
    final widths = <int, double>{};
    final w = _resolve(inside['W']) as List? ?? const [];
    // « 12 [500 600] »: from 12 on; « 12 20 500 »: from 12 to 20.
    for (var i = 0; i + 1 < w.length;) {
      final from = _num(_resolve(w[i])).toInt();
      if (_resolve(w[i + 1]) case final List<Object?> each) {
        for (final (n, width) in each.indexed) {
          widths[from + n] = _num(_resolve(width));
        }
        i += 2;
      } else {
        if (i + 2 >= w.length) break;
        final to = math.min(_num(_resolve(w[i + 1])).toInt(), 0xffff);
        for (var c = from; c <= to; c++) {
          widths[c] = _num(_resolve(w[i + 2]));
        }
        i += 3;
      }
    }
    final other = inside['DW'] == null ? 1000.0 : _num(_resolve(inside['DW']));
    return (code) => widths[code] ?? other;
  }

  void _run(
    Uint8List content,
    Map<String, Object?> resources,
    _Matrix start,
    List<_Text> out,
    int depth,
  ) {
    final fonts = _dict(resources['Font']);
    final saved = <(_Matrix, _Font?, double, double, double, double, double)>[];
    var ctm = start;
    _Font? font;
    var (size, leading, spacing, wordSpacing, stretch) = (
      0.0,
      0.0,
      0.0,
      0.0,
      1.0,
    );
    _Matrix tm = _identity;
    _Matrix tlm = _identity;
    final operands = <Object?>[];
    final l = _Lexer(content);

    void moveTo(double x, double y) {
      tlm = _times([1, 0, 0, 1, x, y], tlm);
      tm = tlm;
    }

    String shown(Object? s) =>
        s is _Str && font != null ? font.text(s.bytes) : '';

    /// How far [part] of a text moves what follows it, null where the PDF does not say it.
    double? advance(Object? part) {
      if (part is num) return -part / 1000 * size * stretch;
      if (part is! _Str || font == null) return 0;
      var far = 0.0;
      for (final code in font.codes(part.bytes)) {
        final width = font.width(code);
        if (width == null) return null;
        far += width / 1000 * size + spacing;
        if (!font.twoBytes && code == 32) far += wordSpacing;
      }
      return far * stretch;
    }

    void show(List<Object?> parts) {
      final at = _times(tm, ctm);
      double? far = 0;
      for (final part in parts) {
        final more = advance(part);
        far = far == null || more == null ? null : far + more;
      }
      if (far != null) tm = _times([1, 0, 0, 1, far, 0], tm);
      out.add((
        x: at[4],
        y: at[5],
        end: far == null ? null : _times(tm, ctm)[4],
        size: size * at[0].abs(),
        text: [
          for (final part in parts)
            // A gap of a quarter of the font's size or more stands for a space.
            part is num ? (part < -250 ? ' ' : '') : shown(part),
        ].join(),
      ));
    }

    while (true) {
      final v = l.value(refs: false);
      if (v == _eof) return;
      if (v is! _Op) {
        operands.add(v);
        continue;
      }
      final a = operands;
      switch (v.word) {
        case 'q':
          saved.add((ctm, font, size, leading, spacing, wordSpacing, stretch));
        case 'Q':
          if (saved.isNotEmpty) {
            (ctm, font, size, leading, spacing, wordSpacing, stretch) = saved
                .removeLast();
          }
        case 'cm':
          if (_matrix(a) case final m?) ctm = _times(m, ctm);
        case 'BT':
          tm = tlm = _identity;
        case 'Tf' when a.length == 2:
          font = _font(fonts[(a[0] as _Name).value]);
          size = _num(a[1]);
        case 'Tc' when a.length == 1:
          spacing = _num(a[0]);
        case 'Tw' when a.length == 1:
          wordSpacing = _num(a[0]);
        case 'Tz' when a.length == 1:
          stretch = _num(a[0]) / 100;
        case 'TL' when a.length == 1:
          leading = _num(a[0]);
        case 'Td' when a.length == 2:
          moveTo(_num(a[0]), _num(a[1]));
        case 'TD' when a.length == 2:
          leading = -_num(a[1]);
          moveTo(_num(a[0]), _num(a[1]));
        case 'Tm':
          if (_matrix(a) case final m?) tm = tlm = m;
        case 'T*':
          moveTo(0, -leading);
        case 'Tj' when a.length == 1:
          show([a[0]]);
        case "'" when a.length == 1:
          moveTo(0, -leading);
          show([a[0]]);
        case '"' when a.length == 3:
          (wordSpacing, spacing) = (_num(a[0]), _num(a[1]));
          moveTo(0, -leading);
          show([a[2]]);
        case 'TJ' when a.length == 1 && a[0] is List:
          show(a[0] as List);
        case 'Do' when a.length == 1 && depth < 5:
          final form = _resolve(
            _dict(resources['XObject'])[(a[0] as _Name).value],
          );
          if (form is _Stream && form.dict['Subtype'] == const _Name('Form')) {
            _run(
              _decode(form),
              form.dict['Resources'] == null
                  ? resources
                  : _dict(form.dict['Resources']),
              _times(_matrix(_resolve(form.dict['Matrix'])) ?? _identity, ctm),
              out,
              depth + 1,
            );
          }
        case 'BI':
          // An inline image: its bytes run from ID to EI, which may hold anything.
          for (
            var t = l.token();
            t != const _Op('ID') && t != _eof;
            t = l.token()
          ) {}
          final end = RegExp(
            r'\sEI(\s|$)',
          ).firstMatch(latin1.decode(Uint8List.sublistView(content, l.pos)));
          l.pos = end == null ? content.length : l.pos + end.end;
      }
      operands.clear();
    }
  }

  /// A PDF of the pages at [indexes], in that order, with all they draw and nothing else.
  Uint8List pages(List<int> indexes) {
    final chosen = {for (final i in indexes) ?_pages[i].ref};
    final numbers = <int, int>{};
    final written = <int, Object?>{};
    final queue = <int>[];
    var next = 3;

    int numberOf(int old) => numbers[old] ??= () {
      queue.add(old);
      return next++;
    }();

    bool left(Object? target) {
      final type = _dict(target)['Type'];
      return type == const _Name('Pages') ||
          type == const _Name('Catalog') ||
          type == const _Name('Page');
    }

    Object? copy(Object? v) => switch (v) {
      _Ref(:final number)
          when !chosen.contains(number) && left(_object(number)) =>
        null,
      _Ref(:final number) => _Ref(numberOf(number)),
      final Map<String, Object?> d => {
        for (final MapEntry(:key, :value) in d.entries) key: copy(value),
      },
      final List<Object?> list => [for (final x in list) copy(x)],
      _Stream(:final dict, :final data) => _Stream({
        ...copy(dict) as Map<String, Object?>,
        'Length': data.length,
      }, data),
      _ => v,
    };

    final kids = <Object?>[];
    for (final i in indexes) {
      final page = _pages[i];
      final dict = {
        for (final MapEntry(:key, :value) in page.dict.entries)
          if (key != 'Parent') key: copy(value),
        for (final k in _inheritable)
          if (!page.dict.containsKey(k) && page.inherited.containsKey(k))
            k: copy(page.inherited[k]),
        'Parent': const _Ref(2),
      };
      if (page.ref case final ref?) {
        written[numberOf(ref)] = dict;
        queue.remove(ref);
        kids.add(_Ref(numbers[ref]!));
      } else {
        written[next] = dict;
        kids.add(_Ref(next++));
      }
    }
    while (queue.isNotEmpty) {
      final old = queue.removeAt(0);
      written[numbers[old]!] = copy(_object(old));
    }
    written[1] = {'Type': const _Name('Catalog'), 'Pages': const _Ref(2)};
    written[2] = {
      'Type': const _Name('Pages'),
      'Kids': kids,
      'Count': kids.length,
    };

    final out = BytesBuilder(copy: false)
      ..add(latin1.encode('%PDF-1.7\n%\xe2\xe3\xcf\xd3\n'));
    final offsets = <int>[];
    for (var n = 1; n < next; n++) {
      offsets.add(out.length);
      out.add(latin1.encode('$n 0 obj\n'));
      _put(out, written[n]);
      out.add(latin1.encode('\nendobj\n'));
    }
    final xref = out.length;
    out.add(
      latin1.encode(
        'xref\n0 $next\n0000000000 65535 f \n'
        '${offsets.map((o) => '${o.toString().padLeft(10, '0')} 00000 n \n').join()}'
        'trailer\n<< /Size $next /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n',
      ),
    );
    return out.takeBytes();
  }

  static void _put(BytesBuilder out, Object? v) {
    void text(String s) => out.add(latin1.encode(s));
    switch (v) {
      case null:
        text('null');
      case final bool b:
        text('$b');
      case final int i:
        text('$i');
      case final double d:
        text(
          d.isFinite
              ? d.toStringAsFixed(5).replaceFirst(RegExp(r'\.?0+$'), '')
              : '0',
        );
      case _Name(:final value):
        text('/');
        for (final c in latin1.encode(value)) {
          text(
            c > 0x20 && c < 0x7f && c != 0x23 && !_delimiter(c)
                ? String.fromCharCode(c)
                : '#${c.toRadixString(16).padLeft(2, '0')}',
          );
        }
      case _Str(:final bytes):
        text(
          '<${bytes.map((c) => c.toRadixString(16).padLeft(2, '0')).join()}>',
        );
      case _Ref(:final number):
        text('$number 0 R');
      case final List<Object?> list:
        text('[');
        for (final x in list) {
          _put(out, x);
          text(' ');
        }
        text(']');
      case final Map<String, Object?> d:
        text('<<');
        for (final MapEntry(:key, :value) in d.entries) {
          _put(out, _Name(key));
          text(' ');
          _put(out, value);
          text('\n');
        }
        text('>>');
      case _Stream(:final dict, :final data):
        _put(out, dict);
        text('\nstream\n');
        out.add(data);
        text('\nendstream');
      case _Op(:final word):
        text(word);
    }
  }
}
