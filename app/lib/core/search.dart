/// Whether [text] holds every word of [query], in any order, whatever their case or their accents.
bool matches(String text, String query) =>
    _plain(query).split(RegExp(r'\s+')).every(_plain(text).contains);

String _plain(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[àâä]'), 'a')
    .replaceAll(RegExp('[éèêë]'), 'e')
    .replaceAll(RegExp('[îï]'), 'i')
    .replaceAll(RegExp('[ôö]'), 'o')
    .replaceAll(RegExp('[ùûü]'), 'u')
    .replaceAll('ç', 'c');
