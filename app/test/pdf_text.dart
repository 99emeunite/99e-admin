import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// The words of a PDF made by package:pdf, in the order they are drawn, a space between each: its
/// text is drawn as glyphs, which each font's ToUnicode table gives the characters of.
String pdfText(Uint8List pdf) {
  final file = latin1.decode(pdf);
  final objects = {
    for (final m in RegExp(
      r'(?<=[\r\n])(\d+) 0 obj(.*?)endobj',
      dotAll: true,
    ).allMatches(file))
      m[1]!: m[2]!,
  };
  String stream(String id) {
    final object = objects[id]!;
    final start = RegExp(r'stream\r?\n').firstMatch(object)!.end;
    final length = int.parse(RegExp(r'/Length (\d+)').firstMatch(object)![1]!);
    return latin1.decode(
      zlib.decode(latin1.encode(object.substring(start, start + length))),
    );
  }

  Map<String, String> charactersOf(String font) => {
    for (final m in RegExp(r'<(\w{4})> <(\w{4})>').allMatches(
      stream(
        RegExp(r'/ToUnicode (\d+) 0 R').firstMatch(objects[font]!)![1]!,
      ).split('beginbfchar').last,
    ))
      m[1]!.toLowerCase(): String.fromCharCode(int.parse(m[2]!, radix: 16)),
  };

  final words = <String>[];
  for (final page in objects.values.where((o) => o.contains('/Type/Page/'))) {
    final fonts = {
      for (final m in RegExp(r'/(F\d+) (\d+) 0 R').allMatches(page))
        m[1]!: charactersOf(m[2]!),
    };
    final content = stream(
      RegExp(r'/Contents (\d+) 0 R').firstMatch(page)![1]!,
    );
    for (final m in RegExp(
      r'/(F\d+) \S+ Tf[^\[]*\[<(\w+)>\]TJ',
    ).allMatches(content)) {
      words.add(
        [
          for (final g in RegExp(r'\w{4}').allMatches(m[2]!))
            fonts[m[1]!]![g[0]!.toLowerCase()]!,
        ].join(),
      );
    }
  }
  return words.join(' ');
}
